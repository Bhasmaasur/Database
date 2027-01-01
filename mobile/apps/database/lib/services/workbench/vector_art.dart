import 'dart:io';
import 'dart:typed_data';

import 'package:vector_graphics_compiler/vector_graphics_compiler.dart' as vg;
import 'package:xml/xml.dart';

const vectorLimit = 4 * 1024 * 1024;

bool looksLikeVector(String text) => RegExp(
  r'<(?:svg|vector)(?:\s|>)',
).hasMatch(text.substring(0, text.length.clamp(0, 4096)));

/// Limit both the compressed input chunks and total SVGZ output.
Future<Uint8List> inflateSvg(Uint8List bytes) async {
  Stream<List<int>> chunks() async* {
    for (var i = 0; i < bytes.length; i += 1024) {
      yield Uint8List.sublistView(bytes, i, (i + 1024).clamp(0, bytes.length));
    }
  }

  final out = BytesBuilder(copy: false);
  await for (final part in gzip.decoder.bind(chunks())) {
    if (out.length + part.length > vectorLimit) {
      throw const FormatException('Drawing too large');
    }
    out.add(part);
  }
  return out.takeBytes();
}

/// Only compile static, self-contained drawings. Keep the original text for editing.
Uint8List compileDrawing(String source) {
  if (source.length > vectorLimit || source.contains('<!ENTITY')) {
    throw const FormatException('Unsupported drawing');
  }
  final root = XmlDocument.parse(source).rootElement;
  var count = 0;
  final references = RegExp(
    r'''url\s*\(\s*['"]?\s*([^'"\s)])''',
    caseSensitive: false,
  );
  void check(String value) {
    if (value.toLowerCase().contains('@import') ||
        references.allMatches(value).any((match) => match[1] != '#')) {
      throw const FormatException('External resource');
    }
  }

  void visit(XmlElement node, int depth) {
    if (depth > 64 || ++count > 30000) {
      throw const FormatException('Drawing too complex');
    }
    final tag = node.name.local.toLowerCase();
    if (const {'script', 'foreignobject', 'image', 'feimage'}.contains(tag)) {
      throw const FormatException('Embedded content');
    }
    if (tag == 'style') check(node.innerText);
    for (final attr in node.attributes) {
      final name = attr.name.local.toLowerCase();
      if (name.startsWith('on') ||
          (name == 'href' && !attr.value.trim().startsWith('#'))) {
        throw const FormatException('Active content');
      }
      check(attr.value);
    }
    for (final child in node.childElements) {
      visit(child, depth + 1);
    }
  }

  visit(root, 0);
  final svg = switch (root.name.local) {
    'svg' => root,
    'vector' => _androidSvg(root),
    _ => throw const FormatException('Expected SVG or Android vector'),
  };
  return vg.encodeSvg(
    xml: svg.toXmlString(),
    debugName: 'drawing',
    enableClippingOptimizer: false,
    enableMaskingOptimizer: false,
    enableOverdrawOptimizer: false,
  );
}

/// Standalone Android VectorDrawable paths, groups and literal colors.
XmlElement _androidSvg(XmlElement root) {
  String? attr(XmlElement node, String name) =>
      node.getAttribute('android:$name') ?? node.getAttribute(name);
  double number(XmlElement node, String name, [double fallback = 0]) {
    final raw = attr(node, name);
    if (raw == null) return fallback;
    final value = double.parse(raw);
    if (!value.isFinite) throw const FormatException('Invalid coordinate');
    return value;
  }

  final w = number(root, 'viewportWidth'), h = number(root, 'viewportHeight');
  if (w <= 0 || h <= 0) throw const FormatException('Missing viewport');
  final builder = XmlBuilder();
  void draw(XmlElement node) {
    if (node.name.local == 'group') {
      final x = number(node, 'pivotX'), y = number(node, 'pivotY');
      builder.element(
        'g',
        nest: () {
          builder.attribute(
            'transform',
            'translate(${x + number(node, "translateX")} ${y + number(node, "translateY")}) '
                'rotate(${number(node, "rotation")}) '
                'scale(${number(node, "scaleX", 1)} ${number(node, "scaleY", 1)}) '
                'translate(${-x} ${-y})',
          );
          node.childElements.forEach(draw);
        },
      );
      return;
    }
    final path = attr(node, 'pathData');
    if (node.name.local != 'path' ||
        path == null ||
        node.childElements.isNotEmpty) {
      throw const FormatException('Unsupported path');
    }
    builder.element(
      'path',
      nest: () {
        builder.attribute('d', path);
        for (final paint in ['fill', 'stroke']) {
          var color = attr(node, '${paint}Color');
          if (color == null) {
            builder.attribute(paint, 'none');
            continue;
          }
          if (!RegExp(
            r'^#(?:[a-fA-F0-9]{3,4}|[a-fA-F0-9]{6}|[a-fA-F0-9]{8})$',
          ).hasMatch(color)) {
            throw const FormatException('Needs Android color resources');
          }
          if (color.length <= 5) {
            color = '#${color.substring(1).split("").map((c) => c + c).join()}';
          }
          var alpha = number(node, '${paint}Alpha', 1);
          if (color.length == 9) {
            alpha *= int.parse(color.substring(1, 3), radix: 16) / 255;
            color = '#${color.substring(3)}';
          }
          builder.attribute(paint, color);
          builder.attribute('$paint-opacity', alpha.clamp(0, 1).toString());
        }
        builder.attribute(
          'stroke-width',
          number(node, 'strokeWidth').toString(),
        );
        builder.attribute(
          'stroke-linecap',
          attr(node, 'strokeLineCap') ?? 'butt',
        );
        builder.attribute(
          'stroke-linejoin',
          attr(node, 'strokeLineJoin') ?? 'miter',
        );
        if (attr(node, 'fillType') == 'evenOdd') {
          builder.attribute('fill-rule', 'evenodd');
        }
      },
    );
  }

  builder.element(
    'svg',
    nest: () {
      builder.attribute('viewBox', '0 0 $w $h');
      root.childElements.forEach(draw);
    },
  );
  return builder.buildDocument().rootElement;
}
