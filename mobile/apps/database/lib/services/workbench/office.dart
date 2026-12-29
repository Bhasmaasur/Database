import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Only change the selected XML nodes. Keep styles, media and relationships.
class OfficeFile {
  final Archive _archive;
  final _parts = <String, XmlDocument>{};
  final rows = <OfficeRow>[];
  final String kind;
  OfficeFile(Uint8List bytes, this.kind)
    : _archive = ZipDecoder().decodeBytes(bytes) {
    var total = 0;
    for (final file in _archive) {
      total += file.size;
      if (file.size < 0 ||
          total > 48 * 1024 * 1024 ||
          _archive.length > 4096 ||
          file.isSymbolicLink) {
        throw const FormatException('Document too large or contains links');
      }
    }
    switch (kind) {
      case 'docx':
        _runs('word/document.xml', 'Paragraph');
      case 'pptx':
        for (final file in _files(RegExp(r'^ppt/slides/slide[0-9]+\.xml$'))) {
          _runs(file, 'Slide ${_number(file)}');
        }
      case 'xlsx':
        final shared = _archive.find('xl/sharedStrings.xml') == null
            ? <String>[]
            : _xml(
                'xl/sharedStrings.xml',
              ).findAllElements('si').map(_cellText).toList();
        for (final file in _files(
          RegExp(r'^xl/worksheets/sheet[0-9]+\.xml$'),
        )) {
          for (final cell in _xml(file).findAllElements('c')) {
            final address = cell.getAttribute('r') ?? '';
            final type = cell.getAttribute('t');
            final value = cell.getElement('v')?.innerText ?? '';
            if (cell.getElement('f') != null) {
              rows.add(
                OfficeRow(
                  'Sheet ${_number(file)} · $address · formula',
                  value,
                  null,
                ),
              );
              continue;
            }
            final text = switch (type) {
              's' => shared[int.parse(value)],
              'inlineStr' => _cellText(cell),
              _ => value,
            };
            if (text.isEmpty) continue;
            rows.add(
              OfficeRow('Sheet ${_number(file)} · $address', text, (next) {
                // A shared string may be used in other cells. Make this one independent.
                final numeric =
                    (type == null || type == 'n') &&
                    double.tryParse(next)?.isFinite == true;
                cell.setAttribute('t', numeric ? 'n' : 'inlineStr');
                cell.children.removeWhere(
                  (e) => e is XmlElement && ['v', 'is'].contains(e.name.local),
                );
                cell.children.insert(
                  0,
                  numeric
                      ? XmlElement(XmlName('v'), [], [XmlText(next)])
                      : XmlElement(XmlName('is'), [], [
                          XmlElement(
                            XmlName('t'),
                            [XmlAttribute(XmlName('space', 'xml'), 'preserve')],
                            [XmlText(next)],
                          ),
                        ]),
                );
              }),
            );
          }
        }
      case 'odt' || 'ods' || 'odp':
        for (final e in _xml(
          'content.xml',
        ).descendantElements.where((e) => ['h', 'p'].contains(e.name.local))) {
          _plain(e, 'Text');
        }
      case 'epub':
        for (final file in _files(RegExp(r'\.x?html?$'))) {
          for (final e in _xml(file).descendantElements.where(
            (e) => ['p', 'li', 'h1', 'h2', 'h3'].contains(e.name.local),
          )) {
            _plain(e, file.split('/').last);
          }
        }
    }
    if (rows.isEmpty || rows.length > 50000) {
      throw const FormatException('No editable text or too many items');
    }
  }
  int _number(String file) =>
      int.tryParse(RegExp(r'\d+').firstMatch(file)?.group(0) ?? '') ?? 0;
  List<String> _files(RegExp pattern) =>
      _archive.map((e) => e.name).where(pattern.hasMatch).toList()
        ..sort((a, b) => _number(a).compareTo(_number(b)));
  XmlDocument _xml(String file) => _parts.putIfAbsent(file, () {
    final text = utf8.decode(_archive.find(file)!.content);
    if (text.contains('<!ENTITY')) {
      throw const FormatException('Unsupported entity');
    }
    return XmlDocument.parse(text);
  });
  String _cellText(XmlElement e) =>
      e.findAllElements('t').map((t) => t.innerText).join();
  void _plain(XmlElement e, String label) {
    for (final node in e.descendants.whereType<XmlText>()) {
      if (node.value.trim().isNotEmpty) {
        rows.add(OfficeRow(label, node.value, (next) => node.value = next));
      }
    }
  }

  void _runs(String file, String label) {
    var index = 0;
    for (final para in _xml(
      file,
    ).descendantElements.where((e) => e.name.local == 'p')) {
      index++;
      final nodes = para.descendantElements
          .where(
            (e) =>
                e.name.local == 't' &&
                e.ancestors.whereType<XmlElement>().firstWhere(
                      (p) => p.name.local == 'p',
                    ) ==
                    para,
          )
          .toList();
      final text = nodes.map((e) => e.innerText).join();
      if (text.trim().isEmpty) continue;
      rows.add(
        OfficeRow('$label $index', text, (next) {
          nodes.first.innerText = next;
          if (kind == 'docx') nodes.first.setAttribute('xml:space', 'preserve');
          for (final e in nodes.skip(1)) {
            e.innerText = '';
          }
        }),
      );
    }
  }

  Uint8List save(Map<int, String> edits) {
    for (final change in edits.entries) {
      rows[change.key].write?.call(change.value);
    }
    for (final entry in _parts.entries) {
      _archive.add(ArchiveFile.string(entry.key, entry.value.toXmlString()));
    }
    return ZipEncoder().encodeBytes(_archive);
  }
}

class OfficeRow {
  final String label;
  final String text;
  final void Function(String)? write;
  OfficeRow(this.label, this.text, this.write);
}

String _escape(String s) => const HtmlEscape().convert(
  s.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''),
);
const _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _rels = 'http://schemas.openxmlformats.org/package/2006/relationships';

String asCsv(List<String> pages) {
  String quote(String text) {
    final safe = RegExp(r'^[\s]*[=+@-]').hasMatch(text) ? "'$text" : text;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return [
    'Page,Line,Text',
    for (final (p, page) in pages.indexed)
      for (final (i, line) in page.split('\n').indexed)
        '${p + 1},${i + 1},${quote(line)}',
  ].join('\r\n');
}

Uint8List exportText(List<String> pages, String kind, String title) {
  if (kind == 'csv') return utf8.encode(asCsv(pages));
  final html = pages
      .map(
        (s) =>
            '<section><pre style="white-space:pre-wrap">${_escape(s)}</pre></section>',
      )
      .join();
  if (kind == 'html') {
    return utf8.encode(
      '<!doctype html><meta charset="utf-8"><title>${_escape(title)}</title>$html',
    );
  }
  final zip = Archive();
  void add(String path, String body) => zip.add(ArchiveFile.string(path, body));
  if (kind == 'epub') {
    zip.add(
      ArchiveFile.string('mimetype', 'application/epub+zip')
        ..compression = CompressionType.none,
    );
    add(
      'META-INF/container.xml',
      '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    );
    add(
      'book.opf',
      '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">database-${DateTime.now().microsecondsSinceEpoch}</dc:identifier><dc:title>${_escape(title)}</dc:title><dc:language>und</dc:language><meta property="dcterms:modified">${DateTime.now().toUtc().toIso8601String().split('.').first}Z</meta></metadata><manifest><item id="body" href="text.xhtml" media-type="application/xhtml+xml"/><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine><itemref idref="body"/></spine></package>',
    );
    final top =
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>${_escape(title)}</title></head><body>';
    add(
      'nav.xhtml',
      '$top<nav epub:type="toc"><ol><li><a href="text.xhtml">${_escape(title)}</a></li></ol></nav></body></html>',
    );
    add(
      'text.xhtml',
      '$top${html.replaceAll('<pre ', '<p ').replaceAll('</pre>', '</p>')}</body></html>',
    );
  } else {
    final word = kind == 'docx';
    final path = word ? 'word/document.xml' : 'xl/workbook.xml';
    final mime = word ? 'wordprocessingml.document' : 'spreadsheetml.sheet';
    add(
      '[Content_Types].xml',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/$path" ContentType="application/vnd.openxmlformats-officedocument.$mime.main+xml"/>${word ? '' : '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'}</Types>',
    );
    add(
      '_rels/.rels',
      '<Relationships xmlns="$_rels"><Relationship Id="rId1" Type="$_rel/officeDocument" Target="$path"/></Relationships>',
    );
    if (word) {
      final body = pages
          .map(
            (s) => s
                .split('\n')
                .map(
                  (line) =>
                      '<w:p><w:r><w:t xml:space="preserve">${_escape(line)}</w:t></w:r></w:p>',
                )
                .join(),
          )
          .join('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      add(
        path,
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>$body</w:body></w:document>',
      );
    } else {
      const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
      add(
        path,
        '<workbook xmlns="$ns" xmlns:r="$_rel"><sheets><sheet name="Text" sheetId="1" r:id="rId1"/></sheets></workbook>',
      );
      add(
        'xl/_rels/workbook.xml.rels',
        '<Relationships xmlns="$_rels"><Relationship Id="rId1" Type="$_rel/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
      );
      final body = StringBuffer();
      var row = 0;
      for (final (p, page) in pages.indexed) {
        for (final line in page.split('\n')) {
          row++;
          body.write('<row r="$row"><c r="A$row"><v>${p + 1}</v></c>');
          for (final (i, col)
              in line.split(RegExp(r'\t| {2,}')).take(25).indexed) {
            body.write(
              '<c r="${String.fromCharCode(66 + i)}$row" t="inlineStr"><is><t xml:space="preserve">${_escape(col)}</t></is></c>',
            );
          }
          body.write('</row>');
        }
      }
      add(
        'xl/worksheets/sheet1.xml',
        '<worksheet xmlns="$ns"><sheetData>$body</sheetData></worksheet>',
      );
    }
  }
  return ZipEncoder().encodeBytes(zip);
}
