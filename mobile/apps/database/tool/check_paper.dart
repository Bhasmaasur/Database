import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:database/services/workbench/paper.dart';
import 'package:xml/xml.dart';

void main() {
  const word =
      '<w:document xmlns:w="word" xmlns:v="shape"><w:p><w:hyperlink><w:r><w:t>Visible label</w:t></w:r></w:hyperlink><w:pict><v:shape id="PowerPlusWaterMarkObject357"/></w:pict><w:pict><v:shape id="Logo"/></w:pict></w:p></w:document>';
  final source = ZipEncoder().encodeBytes(
    Archive()
      ..add(ArchiveFile.string('word/header1.xml', word))
      ..add(
        ArchiveFile.string(
          'word/_rels/header1.xml.rels',
          '<Relationships><Relationship Type="office/hyperlink" Target="https://example.org"/><Relationship Type="office/image" Target="logo.png"/></Relationships>',
        ),
      )
      ..add(ArchiveFile.bytes('logo.png', [1, 2, 3])),
  );
  for (final links in [false, true]) {
    for (final marks in [false, true]) {
      final (bytes, l, m) = stripOffice(source, links: links, marks: marks);
      assert(l == (links ? 1 : 0) && m == (marks ? 1 : 0));
      final zip = ZipDecoder().decodeBytes(bytes);
      String read(String path) =>
          utf8.decode(zip.find(path)!.content as List<int>);
      final text = read('word/header1.xml');
      assert(XmlDocument.parse(text).rootElement.innerText == 'Visible label');
      assert(
        text.contains('Logo') &&
            text.contains('hyperlink') != links &&
            text.contains('WaterMark') != marks,
      );
      assert(
        read('word/_rels/header1.xml.rels').contains('example.org') != links,
      );
      assert(zip.find('logo.png')!.content.last == 3);
    }
  }
  for (final tag in ['hyperlink', 'hlinkClick', 'hlinkHover']) {
    final doc = ZipEncoder().encodeBytes(
      Archive()..add(
        ArchiveFile.string(
          'sheet.xml',
          '<root><$tag ref="A1"/><value>Untouched</value></root>',
        ),
      ),
    );
    final (bytes, l, m) = stripOffice(doc, links: true, marks: true);
    assert(l == 1 && m == 0);
    assert(
      utf8.decode(
            ZipDecoder().decodeBytes(bytes).find('sheet.xml')!.content
                as List<int>,
          ) ==
          '<root><value>Untouched</value></root>',
    );
  }
  assert(
    safeBody(
          '<div onclick="go()"><b>OK &amp; fine</b><img src="x"><script>bad</script></div>',
        ) ==
        '<div><b>OK &amp; fine</b></div>',
  );
  assert(excerpts(['One.', 'A red apple.'], 'which apple?').contains('Page 2'));
  assert(
    excerpts([
      'Invoice\nTotal payable\n4500',
    ], 'How much do I owe?').contains('4500'),
  );
  assert(
    excerpts([
      'A flight to Mumbai.',
    ], 'Summarize this document').contains('Mumbai'),
  );
  assert(
    excerpts(['Intro', 'चालान की राशि 4500 है।'], 'राशि').contains('Page 2'),
  );
  final pic = img.Image(width: 90, height: 120);
  final tiff = img.encodeTiff(pic);
  assert(img.decodeTiff(tiff)!.height == 120);
  final jpeg = img.encodeJpg(pic);
  final deck = slideDeck(
    File('assets/web/slides.pptx').readAsBytesSync(),
    <(Uint8List, double)>[(jpeg, .75), (jpeg, .75)],
  );
  for (final f in ZipDecoder().decodeBytes(deck)) {
    if (f.name.endsWith('.xml') || f.name.endsWith('.rels')) {
      XmlDocument.parse(utf8.decode(f.content as List<int>));
    }
  }
  if (Platform.environment['FORMAT_CHECK'] case final dir?) {
    File('$dir/slides-test.pptx').writeAsBytesSync(deck);
  }
  stdout.writeln(
    'Office cleanup, markup filtering, excerpts, TIFF and slide package checks passed',
  );
}
