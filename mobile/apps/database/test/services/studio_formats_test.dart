import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/workbench/studio_formats.dart';
import 'package:database/services/workbench/vector_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const drawing =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<defs><linearGradient id="blue"><stop stop-color="#0000ff" offset="0"/></linearGradient></defs>'
    '<path d="M1 1 L22 22 L22 1 Z" fill="url(#blue)"/></svg>';

void main() {
  test(
    'preserves UTF-16 endianness across edits and rejects partial characters',
    () async {
      for (final order in [Endian.big, Endian.little]) {
        final data = ByteData(4)
          ..setUint16(0, 0xfeff, order)
          ..setUint16(2, 0x0915, order);
        final bytes = data.buffer.asUint8List();
        final file = await studioData(bytes, '.txt') as StudioText;
        expect(file.text, 'क');
        expect(await file.encodeAsync(file.text), bytes);
        final edited = await file.encodeAsync('क🍎');
        final reopened =
            await studioData(Uint8List.fromList(edited), '.txt') as StudioText;
        expect(reopened.text, 'क🍎');
        expect(
          await studioData(Uint8List.sublistView(bytes, 0, 3), '.txt'),
          'bytes',
        );
      }
    },
  );

  test(
    'SVG and SVGZ previews and edits preserve compression and UTF-8 BOM',
    () async {
      final bytes = utf8.encode('\ufeff$drawing');
      for (final ext in ['.svg', '.svgz']) {
        final compressed = ext == '.svgz';
        final input = compressed
            ? Uint8List.fromList(gzip.encode(bytes))
            : bytes;
        final data = await studioData(input, ext) as StudioText;
        expect(data.drawing, isTrue);
        expect(data.text, drawing);
        expect(compileDrawing(data.text), isNotEmpty);
        final edited = drawing.replaceAll('0000ff', 'ff5500');
        final output = data.encode(edited);
        expect(
          compressed ? gzip.decode(output) : output,
          utf8.encode('\ufeff$edited'),
        );
      }
    },
  );

  test('Android vector groups, dimensions, colors and paths', () async {
    const xml =
        '<vector xmlns:android="http://schemas.android.com/apk/res/android" '
        'android:viewportWidth="48" android:viewportHeight="24">'
        '<group android:rotation="30"><path android:fillColor="#80abcdef" '
        'android:pathData="M0,0 L24,0 L24,24 Z"/></group></vector>';
    final data = await studioData(utf8.encode(xml), '.xml') as StudioText;
    expect(data.drawing, isTrue);
    expect(compileDrawing(data.text), isNotEmpty);
    expect(looksLikeVector('<config key="foo"/>'), isFalse);
  });

  test(
    'malformed, active and external drawings remain editable source',
    () async {
      for (final tag in [
        '<script/>',
        '<image href="https://example.org/image"/>',
        '<use href="file:///tmp/test"/>',
        '<path onload="call()"/>',
        '<style>@import "https://example.org";</style>',
        '<path fill="url(https://example.org/a)"/>',
        '<oops>',
      ]) {
        final xml = '<svg>$tag</svg>';
        final data = await studioData(utf8.encode(xml), '.svg') as StudioText;
        expect(data.text, xml);
        expect(() => compileDrawing(data.text), throwsA(anything));
      }
    },
  );

  test(
    'oversize SVGZ, invalid archives and unknown binary keep byte access',
    () async {
      final large = Uint8List.fromList(gzip.encode(Uint8List(vectorLimit + 1)));
      await expectLater(inflateSvg(large), throwsFormatException);
      expect(await studioData(large, '.svgz'), 'bytes');
      expect(await studioData(Uint8List(10), '.svgz'), 'bytes');
      expect(await studioData(Uint8List(10), '.other'), 'bytes');
    },
  );

  test('TIFF, TGA and portable pixmaps normalize to editable PNG', () async {
    final picture = img.Image(width: 4, height: 2)
      ..setPixelRgb(0, 0, 255, 0, 0);
    final images = {
      '.tif': img.encodeTiff(picture),
      '.tga': img.encodeTga(picture),
      '.ppm': utf8.encode(
        'P3\n4 2\n255\n${List.filled(8, "255 0 0").join(" ")}\n',
      ),
    };
    for (final entry in images.entries) {
      final doc = await studioData(entry.value, entry.key);
      expect(doc, isA<StudioPicture>(), reason: entry.key);
      final png = img.decodePng((doc as StudioPicture).png)!;
      expect((png.width, png.height), (4, 2));
    }
    expect(
      await studioData(utf8.encode('P3\n90000 90000\n255\n'), '.ppm'),
      'bytes',
    );
  });

  test('text formats use paged reader and media retain their viewers', () {
    for (final name in [
      'book.MARKDOWN',
      'file.tsx',
      'notes.jsonl',
      'a.toml',
      'b.dart',
      'contact.vcf',
      'track.gpx',
    ]) {
      expect(DocumentKind.of(name), DocumentKind.text);
    }
    expect(DocumentKind.of('movie.ts'), DocumentKind.video);
    expect(DocumentKind.of('icon.SVG'), DocumentKind.other);
  });
}
