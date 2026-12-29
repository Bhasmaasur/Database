import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

(Uint8List, int, int) stripOffice(
  Uint8List data, {
  required bool links,
  required bool marks,
}) {
  final zip = ZipDecoder().decodeBytes(data);
  int total = 0, linkCount = 0, markCount = 0;
  for (final file in zip.toList()) {
    total += file.size;
    if (total > 48 * 1024 * 1024 ||
        file.size < 0 ||
        zip.length > 4096 ||
        file.isSymbolicLink) {
      throw const FormatException('Unsupported package');
    }
    if (!file.name.endsWith('.rels') && !file.name.endsWith('.xml')) continue;
    final xml = utf8.decode(file.content);
    if (xml.contains('<!ENTITY')) {
      throw const FormatException('Unsupported entity');
    }
    final doc = XmlDocument.parse(xml);
    bool changed = false;

    for (final e in doc.descendantElements.toList().reversed) {
      final tag = e.name.local;
      if (links &&
          tag == 'Relationship' &&
          (e.getAttribute('Type') ?? '').endsWith('/hyperlink')) {
        changed = true;
        e.parent!.children.remove(e);
      } else if (links &&
          const {
            'hyperlink',
            'hlinkClick',
            'hlinkHover',
            'hlinkMouseOver',
          }.contains(tag)) {
        final siblings = e.parent!.children;
        siblings.replaceRange(
          siblings.indexOf(e),
          siblings.indexOf(e) + 1,
          e.children.map((node) => node.copy()).toList(),
        );
        changed = true;
        linkCount++;
      } else if (marks && const {'shape', 'cNvPr', 'docPr'}.contains(tag)) {
        final id = (e.getAttribute('name') ?? e.getAttribute('id') ?? '')
            .toLowerCase();
        if (!RegExp(
          r'^(powerpluswatermarkobject|wordpicturewatermark|watermark)([\s_0-9-]*)$',
        ).hasMatch(id)) {
          continue;
        }
        XmlElement? target = tag == 'shape' ? e : null;
        for (final p in e.ancestors.whereType<XmlElement>()) {
          if (const {'sp', 'pic', 'drawing', 'pict'}.contains(p.name.local)) {
            target = p;
            break;
          }
        }
        if (target != null && target.parent != null) {
          target.parent!.children.remove(target);
          changed = true;
          markCount++;
        }
      }
    }
    zip.add(
      changed
          ? ArchiveFile.string(file.name, doc.toXmlString())
          : ArchiveFile.bytes(file.name, file.content),
    );
  }
  return (ZipEncoder().encodeBytes(zip), linkCount, markCount);
}

String esc(String text) => const HtmlEscape().convert(text);
String safeBody(String input) {
  const allowed = {
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'b',
    'i',
    'em',
    'u',
    'strong',
    'ul',
    'ol',
    'li',
    'table',
    'thead',
    'tbody',
    'tr',
    'td',
    'th',
    'pre',
    'code',
    'div',
    'blockquote',
    'sub',
    'sup',
    'hr',
    'br',
  };
  String clean(dom.Node node) {
    if (node is dom.Text) return esc(node.data);
    if (node is! dom.Element) return '';
    final tag = node.localName;
    if (const {
      'script',
      'style',
      'svg',
      'iframe',
      'object',
      'template',
      'noscript',
    }.contains(tag)) {
      return '';
    }
    final text = node.nodes.map(clean).join();
    if (tag == 'br' || tag == 'hr') return '<$tag>';
    return allowed.contains(tag) ? '<$tag>$text</$tag>' : text;
  }

  return html.parse(input).body!.nodes.map(clean).join();
}

String excerpts(List<String> pages, String question) {
  final words = RegExp(r'[\p{L}\p{N}\p{M}]+', unicode: true);
  const stop = {
    'the',
    'and',
    'was',
    'for',
    'can',
    'have',
    'this',
    'that',
    'with',
    'from',
    'what',
    'when',
    'how',
    'does',
    'who',
    'why',
    'where',
    'are',
    'about',
    'is',
    'of',
    'do',
    'in',
    'to',
    'my',
    'a',
    'an',
    'on',
    'which',
    'there',
    'your',
    'please',
    'find',
    'show',
    'me',
    'document',
    'pdf',
    'much',
    'tell',
    'file',
    'it',
    'give',
    'any',
    'myself',
    'you',
  };
  Set<String> terms(String s) => words
      .allMatches(s.toLowerCase())
      .map((m) => m[0]!)
      .where((e) => !stop.contains(e))
      .toSet();
  final request = question.trim().toLowerCase();
  final summary =
      request.isEmpty ||
      RegExp(
        r'\b(summary|summarise|summarize|overview|highlights|main points|key points)\b',
      ).hasMatch(request) ||
      RegExp(r'what (is|does).*(about|say|contain)').hasMatch(request) &&
          terms(question).isEmpty;
  final query = summary ? <String>{} : terms(question);
  if (!summary &&
      RegExp(
        r'\b(how much|amount|price|cost|total|payable)\b',
      ).hasMatch(request)) {
    query.addAll(['amount', 'total', 'payable', 'price', 'cost']);
  }
  if (!summary && request.startsWith('when')) {
    query.addAll(['date', 'due', 'deadline']);
  }
  if (!summary && request.startsWith('who')) {
    query.addAll(['name', 'author', 'signed', 'by']);
  }
  if (!summary && request.startsWith('where')) {
    query.addAll(['location', 'address']);
  }
  if (!summary && query.isEmpty) {
    return 'Please include a name, phrase or topic to look for.';
  }
  final freq = <String, int>{};
  final parts = <(int, String, Set<String>)>[];
  final seen = <String>{};
  for (final (i, page) in pages.indexed) {
    for (final line in page.split(RegExp(r'(?<=[.!?।])\s+|\n+'))) {
      final text = line.trim();
      if (text.isEmpty || (summary && !seen.add(text))) continue;
      final keys = terms(text);
      if (keys.isEmpty) continue;
      for (final k in keys) {
        freq[k] = (freq[k] ?? 0) + 1;
      }
      parts.add((i + 1, text, keys));
    }
  }
  final ranked = <(double, int)>[];
  for (final (i, part) in parts.indexed) {
    final score = query.isEmpty
        ? part.$3.fold<double>(0, (s, k) => s + freq[k]!) / (4 + part.$3.length)
        : part.$3
                  .intersection(query)
                  .fold<double>(0, (v, k) => v + 1 + 1 / freq[k]!) +
              (part.$2.toLowerCase().contains(request) ? 3 : 0);
    if (score > 0) ranked.add((score, i));
  }
  ranked.sort(
    (a, b) =>
        b.$1.compareTo(a.$1) != 0 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2),
  );
  final keep = ranked.take(summary ? 8 : 5).map((r) => r.$2).toList();
  if (summary) keep.sort();
  if (keep.isEmpty) {
    return 'No matching passage found. Try a phrase from the document.';
  }
  final answers = <String>[];
  final used = <int>{};
  for (final i in keep) {
    if (!used.add(i)) continue;
    final part = parts[i];
    final text = StringBuffer(part.$2);
    // A field label and its value often land on adjacent OCR lines.
    if (!summary &&
        part.$2.length < 90 &&
        i + 1 < parts.length &&
        parts[i + 1].$1 == part.$1 &&
        !used.contains(i + 1)) {
      text.write('\n${parts[i + 1].$2}');
      used.add(i + 1);
    }
    answers.add('Page ${part.$1}\n$text');
  }
  return answers.join('\n\n');
}

Uint8List slideDeck(Uint8List template, List<(Uint8List, double)> pages) {
  final zip = ZipDecoder().decodeBytes(template);
  String read(String k) => utf8.decode(zip.find(k)!.content as List<int>);
  void put(String k, String v) => zip.add(ArchiveFile.string(k, v));
  const ppt = 'ppt/presentation.xml',
      rels = 'ppt/_rels/presentation.xml.rels',
      types = '[Content_Types].xml';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  final ids = StringBuffer(), refs = StringBuffer(), mime = StringBuffer();
  final baseSlide = read('ppt/slides/slide1.xml');
  final baseRel = read('ppt/slides/_rels/slide1.xml.rels');
  for (final (i, item) in pages.indexed) {
    final n = i + 1;
    final w = (6858000 * item.$2).round().clamp(1, 12192000),
        h = (12192000 / item.$2).round().clamp(1, 6858000);
    ids.write('<p:sldId id="${256 + i}" r:id="rId${7 + i}"/>');
    if (i > 0) {
      refs.write(
        '<Relationship Id="rId${7 + i}" Type="$rel/slide" Target="slides/slide$n.xml"/>',
      );
      mime.write(
        '<Override PartName="/ppt/slides/slide$n.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
      );
    }
    zip.add(ArchiveFile.bytes('ppt/media/page$n.jpg', item.$1));
    put(
      'ppt/slides/_rels/slide$n.xml.rels',
      baseRel.replaceFirst(
        '</Relationships>',
        '<Relationship Id="rId2" Type="$rel/image" Target="../media/page$n.jpg"/></Relationships>',
      ),
    );
    put(
      'ppt/slides/slide$n.xml',
      baseSlide.replaceFirst(
        '</p:spTree>',
        '<p:pic><p:nvPicPr><p:cNvPr id="2" name="Page $n"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="${(12192000 - w) ~/ 2}" y="${(6858000 - h) ~/ 2}"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree>',
      ),
    );
  }
  put(
    ppt,
    read(ppt)
        .replaceFirst(
          RegExp(r'<p:sldIdLst>.*?</p:sldIdLst>'),
          '<p:sldIdLst>$ids</p:sldIdLst>',
        )
        .replaceFirst('screen4x3', 'screen16x9'),
  );
  put(
    rels,
    read(rels).replaceFirst('</Relationships>', '$refs</Relationships>'),
  );
  if (!read(types).contains('Extension="jpg"')) {
    mime.write('<Default Extension="jpg" ContentType="image/jpeg"/>');
  }
  put(types, read(types).replaceFirst('</Types>', '$mime</Types>'));
  // Keep every decompressed template part as uncompressed input to the encoder.
  final clean = Archive();
  for (final f in zip) {
    if (f.isFile) {
      clean.add(ArchiveFile.bytes(f.name, f.content));
    }
  }
  return ZipEncoder().encodeBytes(clean);
}
