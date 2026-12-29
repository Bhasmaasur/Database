import 'dart:io';

import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/page_print.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';

enum PageFormat {
  pdf('PDF', 'pdf', 'Looks the same everywhere'),
  markdown('Markdown', 'md', 'For Notion, Obsidian and other apps'),
  csv('CSV', 'csv', 'For Excel and Google Sheets');

  const PageFormat(this.label, this.extension, this.about);

  final String label;
  final String extension;
  final String about;
}

/// Makes files out of pages for other apps.
class PageExport {
  const PageExport._();

  static String _titleOf(String id) =>
      PageStore.instance.page(id)?.name ?? 'Page';

  static String nameOf(PageContent page, PageFormat format) =>
      '${page.title.trim().isEmpty ? 'Untitled' : page.title.trim()}.${format.extension}';

  static Future<File> write(PageContent page, PageFormat format) async {
    switch (format) {
      case PageFormat.pdf:
        return _pdf(
          page.allBlocks,
          (print) => print.page(page),
          title: page.title,
          font: page.font,
          isSmall: page.isSmall,
          isWide: (page.table?.fields.length ?? 0) > 6,
        );
      case PageFormat.markdown:
        return _text(Markdown.write(page, pageTitle: _titleOf), 'page.md');
      case PageFormat.csv:
        // Excel needs the mark at the start to read all letters.
        return _text('\uFEFF${Csv.write(page.table!)}', 'page.csv');
    }
  }

  /// A page of the vault as a PDF.
  static Future<File> ofFile(DatabaseFile file) async => write(
    file.pageID == null || PageStore.instance.pageOf(file) == null
        ? await PageStore.openFile(file)
        : await PageStore.instance.open(file.pageID!),
    PageFormat.pdf,
  );

  static Future<File> writeEntry(SmartTable table, Entry entry) => _pdf(
    entry.blocks,
    (print) => print.entry(table, entry),
    title: entry.name,
  );

  static Future<File> _text(String text, String name) async {
    final file = File(newUploadPath(name));
    await file.parent.create(recursive: true);
    return file.writeAsString(text);
  }

  static Future<File> _pdf(
    Iterable<Block> blocks,
    List<Map<String, Object?>> Function(PagePrint print) lay, {
    required String title,
    PageFont font = PageFont.modern,
    bool isSmall = false,
    bool isWide = false,
  }) async {
    final pictures = <int, File>{};
    try {
      for (final block in blocks) {
        final id = block.count('file');
        if (block.type != BlockType.image || id == null) continue;
        if (pictures.containsKey(id)) continue;
        final bytes = await PagePictures.of(id).catchError((_) => null);
        if (bytes == null) continue;
        final copy = File(newUploadPath('$id'));
        await copy.parent.create(recursive: true);
        await copy.writeAsBytes(bytes);
        try {
          // The right way up, and in a form that a PDF can hold.
          pictures[id] = await PdfEngine.instance.prepareImage(
            copy,
            longest: 2400,
          );
        } catch (_) {
          // Its name is there instead.
        } finally {
          await deleteWorkingCopy(copy);
        }
      }
      final print = PagePrint(
        pageTitle: _titleOf,
        picture: (id) => pictures[id]?.path,
        isSmall: isSmall,
      );
      final items = lay(print);
      return await PdfEngine.instance.compose(
        items,
        icons: await PrintIcon.drawAll(print.icons),
        title: title,
        font: switch (font) {
          PageFont.modern => 'sans',
          PageFont.serif => 'serif',
          PageFont.mono => 'mono',
        },
        paper: isWide ? a4.flipped : a4,
        name: 'page.pdf',
      );
    } finally {
      for (final file in pictures.values) {
        await deleteWorkingCopy(file);
      }
    }
  }
}
