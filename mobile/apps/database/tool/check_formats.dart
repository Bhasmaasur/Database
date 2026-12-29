// Run with dart --enable-asserts tool/check_formats.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:database/services/workbench/office.dart';

Future<void> main() async {
  const title = 'Database';
  const text = 'Hello & <you> हिंदी';
  const pages = [text, 'Price  Quantity\n42  9'];
  for (final kind in ['docx', 'xlsx', 'epub']) {
    final bytes = exportText(pages, kind, title);
    final doc = await Isolate.run(() => OfficeFile(bytes, kind));
    final row = doc.rows.indexWhere((e) => e.text.contains(text));
    assert(row >= 0, kind);
    final edited = await Isolate.run(() => doc.save({row: 'Changed & <new>'}));
    final check = OfficeFile(edited, kind);
    assert(check.rows[row].text == 'Changed & <new>');
    assert(OfficeFile(bytes, kind).rows[row].text.contains(text));
    if (Platform.environment['FORMAT_CHECK'] case final path?) {
      File('$path/sample.$kind').writeAsBytesSync(edited);
    }
  }
  final slides = Archive()
    ..add(
      ArchiveFile.string(
        'ppt/slides/slide2.xml',
        '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:r><a:t>Hello</a:t></a:r><a:r><a:t> world</a:t></a:r></a:p></p:sld>',
      ),
    )
    ..add(ArchiveFile.bytes('ppt/media/test.png', [1, 2, 3]));
  final doc = OfficeFile(ZipEncoder().encodeBytes(slides), 'pptx');
  assert(doc.rows.single.text == 'Hello world');
  final saved = doc.save({0: 'Edited'});
  assert(OfficeFile(saved, 'pptx').rows.single.text == 'Edited');
  assert(
    ZipDecoder().decodeBytes(saved).find('ppt/media/test.png')!.content.last ==
        3,
  );
  final csv = asCsv(['=1+2\n"a",b']);
  assert(csv.contains("'=1+2") && csv.contains('""a""'));
  final html = utf8.decode(exportText(['<script>'], 'html', 'Book'));
  assert(html.contains('&lt;script&gt;'));
  final f = File('${Directory.systemTemp.createTempSync().path}/data');
  try {
    f.writeAsBytesSync([12, 34, 56]);
    final handle = await f.open(mode: FileMode.append);
    await handle.setPosition(1);
    await handle.writeByte(255);
    await handle.close();
    assert(f.readAsBytesSync().join(',') == '12,255,56');
  } finally {
    f.parent.deleteSync(recursive: true);
  }
  stdout.writeln('Passed document edits, exports and byte replacement.');
}
