import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/page_export.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/workbench/office.dart';
import 'package:database/services/workbench/paper.dart';
import 'package:database/services/workbench/passage_index.dart';
import 'package:database/services/workbench/review.dart';
import 'package:database/services/workbench/speech.dart';
import 'package:database/ui/components/glass_windows.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/tools/clip_page.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/file_studio.dart';
import 'package:database/ui/tools/nearby.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/read_pdf.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'ask_page.dart';
part 'creator.dart';

Future<void> cleanOffice(BuildContext context, ToolFile source) async {
  try {
    final ext = p.extension(source.name).substring(1);
    final result = await runJob(context, 'Cleaning…', (progress) async {
      final input = await source.content(onProgress: progress);
      if (await input.length() > 32 * 1024 * 1024) {
        throw const PdfProblem('Choose a document under 32 MB.');
      }
      final (bytes, l, m) = await Isolate.run(
        () => stripOffice(input.readAsBytesSync(), links: true, marks: true),
      );
      return (
        l + m == 0 ? null : await writtenCopy(bytes, ext),
        '$l links · $m watermark elements removed',
      );
    });
    if (result == null || !context.mounted) return;
    if (result.$1 == null) {
      showToolMessage(context, 'No matching removable elements found');
      return;
    }
    await showResults(
      context,
      [ToolResult(result.$1!, '${source.title} clean.$ext')],
      original: source.stored,
      note: result.$2,
    );
  } finally {
    source.close();
  }
}

Future<File> _target(String name) async {
  final file = File(newPdfPath(name));
  await file.parent.create(recursive: true);
  return file;
}

Future<File> imagePages(List<File> images, {Size? paper}) async {
  final out = await _target('pages.pdf');
  await PdfEngine.instance.run<Object?>('assemble', {
    'out': out.path,
    'sources': [
      for (final f in images) {'path': f.path, 'isImage': true},
    ],
    'parts': [
      for (int i = 0; i < images.length; i++) {'source': i},
    ],
    if (paper != null) 'paper': [paper.width, paper.height],
  });
  return out;
}

Future<File> _page(OpenPdf pdf, int page, {int dpi = 144}) async {
  final paths = await PdfEngine.instance.run<List<Object?>>('toImages', {
    ...pdf.source,
    'out': p.dirname(newPdfPath('page')),
    'name': 'page',
    'dpi': dpi,
    'format': 'jpg',
    'pages': [page],
  });
  return File(paths.single! as String);
}

Future<String> _answer(List<String> pages, String question) =>
    Isolate.run(() => excerpts(pages, question));

Future<String?> _prompt(
  BuildContext ctx,
  String title,
  String hint, {
  String? initial,
}) async {
  String? input;
  await showTextInputSheet(
    ctx,
    title: title,
    hintText: hint,
    initialValue: initial,
    selectInitialValue: initial != null,
    submitButtonLabel: initial == null ? 'Continue' : 'Replace',
    textCapitalization: TextCapitalization.none,
    onSubmit: (v) async {
      input = v;
    },
  );
  return input;
}

Future<void> _display(BuildContext context, String title, String text) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (c) => Scaffold(
          appBar: PlainBarComponent(title: title),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: SelectableText(
                text,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.55,
                  color: c.componentColors.textBase,
                ),
              ),
            ),
          ),
        ),
      ),
    );

Future<void> processLocal(
  BuildContext context,
  PdfTool tool,
  ToolFile source,
  OpenPdf pdf,
) async {
  if (tool == PdfTool.replace) return _replace(context, source, pdf);
  final title = source.title;
  if (tool == PdfTool.summary) {
    final reading = await runJob(
      context,
      'Reading pages…',
      (progress) => readPdf(pdf, progress),
    );
    if (reading == null || !context.mounted) return;
    final pages = reading.text;
    if (reading.skipped > 0) {
      showToolMessage(context, 'Some pages could not be recognized.');
    }
    final text = await runJob(
      context,
      'Choosing passages…',
      (_) => _answer(pages, ''),
    );
    if (text != null && context.mounted) {
      await _display(context, 'Key passages', text);
    }
    return;
  }
  final query = await (switch (tool) {
    PdfTool.label => _prompt(
      context,
      'Fingerprint PDF',
      'Enter a copy ID or recipient',
    ),
    PdfTool.check => _prompt(
      context,
      'Check redactions',
      'Text that should have been removed',
    ),
    PdfTool.resize => showGlassOptions<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in ['A4', 'Letter'])
              ListTile(
                title: Text(s),
                subtitle: const Text('Fit each page as a picture'),
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    ),
    _ => Future<String?>.value(''),
  });
  if (query == null || !context.mounted) return;
  String? note, detail;
  final result = await runJob(context, 'Working…', (progress) async {
    if ({PdfTool.resize, PdfTool.pptx, PdfTool.tiff}.contains(tool)) {
      final temp = <File>[], results = <ToolResult>[];
      try {
        for (int i = 0; i < pdf.pages.length; i++) {
          final input = await _page(pdf, i);
          if (tool == PdfTool.tiff) {
            try {
              results.add(
                ToolResult(
                  await writtenCopy(await _asTiff(input), 'tiff'),
                  '$title ${i + 1}.tiff',
                ),
              );
            } finally {
              deleteLater([input]);
            }
          } else {
            temp.add(input);
          }
          progress(i + 1, pdf.pages.length);
        }
        if (tool == PdfTool.resize) {
          results.add(
            ToolResult(
              await imagePages(temp, paper: query == 'A4' ? a4 : letter),
              '$title $query.pdf',
            ),
          );
          note = 'Pages saved as images';
        } else if (tool == PdfTool.pptx) {
          final bytes = (await rootBundle.load(
            'assets/web/slides.pptx',
          )).buffer.asUint8List();
          final sizes = pdf.pages.map((e) => e.aspectRatio).toList();
          final deck = await _deck(bytes, temp, sizes);
          results.add(
            ToolResult(await writtenCopy(deck, 'pptx'), '$title.pptx'),
          );
          note = 'One page image per slide';
        }
        return results;
      } finally {
        deleteLater(temp);
      }
    }
    final out = await _target('result.pdf');
    final report = await _target('report.txt');
    final preview = {
      PdfTool.scanPrivacy,
      PdfTool.inspect,
      PdfTool.check,
    }.contains(tool);
    final op = preview ? 'inspect' : tool.name;
    try {
      final reading = tool == PdfTool.ocr
          ? await readPdf(pdf, progress, forSearch: true)
          : null;
      final layers = reading?.layers;
      if (reading != null && reading.layers.isEmpty) {
        final pages = reading.text.where((s) => s.isNotEmpty).length;
        detail =
            'Selectable text already exists on $pages of ${pdf.pages.length} pages. No additional text was recognized. Your original is unchanged.';
        return <ToolResult>[];
      }
      await PdfEngine.instance.run<Object?>('local.$op', {
        ...pdf.source,
        'out': out.path,
        'report': report.path,
        'label': query,
        'pages': ?layers,
      });
      final lines = await report.readAsLines();
      if (preview) {
        final hits = tool == PdfTool.check ? await pdf.search(query) : null;
        String? reportText;
        if (tool == PdfTool.scanPrivacy || tool == PdfTool.check) {
          try {
            final reading = await readPdf(pdf, progress, allowEmpty: true);
            final pages = reading.text;
            if (tool == PdfTool.scanPrivacy) {
              reportText = privacyReport(pages);
            } else {
              String clean(String s) =>
                  s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
              final key = clean(query);
              final seen = [
                for (final (i, text) in pages.indexed)
                  if (key.isNotEmpty &&
                      clean(text).contains(key) &&
                      !hits!.containsKey(i))
                    i + 1,
              ];
              reportText = seen.isEmpty
                  ? 'No additional OCR matches.'
                  : 'Also detected on pages ${seen.join(", ")}.';
            }
            if (reading.skipped > 0) {
              reportText += '\nOCR inconclusive on ${reading.skipped} pages.';
            }
          } on Object {
            reportText =
                'Text recognition failed. Check the page images manually.';
          }
        }
        detail = [
          ?reportText,
          if (hits != null)
            hits.isEmpty
                ? 'No matching text layer found.'
                : 'Matches remain on pages ${hits.keys.map((i) => i + 1).join(', ')}.',
          if (hits != null)
            'Review the page images too. A text search cannot verify that all sensitive information was removed.\n',
          '$title\n${pdf.pages.length} pages  ·  ${(await pdf.file.length() / 1024).ceil()} KiB',
          ...lines,
          if (tool == PdfTool.scanPrivacy)
            '\nThis scan flags common contact and ID patterns, metadata and annotations. It can miss information or flag ordinary numbers. Review the document before sharing.',
        ].join('\n');
        return <ToolResult>[];
      }
      if (tool == PdfTool.label) {
        note = 'Copy ID stored in metadata. It can be removed.';
      }
      if (tool == PdfTool.privacy) {
        note = 'Common metadata cleared. Check visible content separately.';
      }
      if (layers != null) {
        note = 'Recognized text on ${layers.length} pages';
        if (reading!.skipped > 0) {
          note = '$note · ${reading.skipped} pages could not be scanned';
        }
      }
      return [ToolResult(out, '$title ${tool.title}.pdf')];
    } finally {
      await deleteWorkingCopy(report);
    }
  });
  if (result == null || !context.mounted) return;
  if (detail != null) return _display(context, tool.title, detail!);
  await showResults(context, result, original: source.stored, note: note);
}

Future<Uint8List> _asTiff(File file) =>
    Isolate.run(() => img.encodeTiff(img.decodeJpg(file.readAsBytesSync())!));
Future<Uint8List> _deck(
  Uint8List template,
  List<File> inputs,
  List<double> aspect,
) => Isolate.run(() {
  int total = 0;
  final pages = <(Uint8List, double)>[];
  for (final (i, f) in inputs.indexed) {
    total += f.lengthSync();
    if (total > 64 * 1024 * 1024) {
      throw const PdfProblem('Split this PDF into smaller sections first.');
    }
    pages.add((f.readAsBytesSync(), aspect[i]));
  }
  return slideDeck(template, pages);
});

Future<void> _replace(
  BuildContext context,
  ToolFile source,
  OpenPdf pdf,
) async {
  final term = await _prompt(
    context,
    'Edit PDF text',
    'Find a line by word or phrase',
  );
  if (term == null || !context.mounted) return;
  final hits = await runJob(context, 'Finding text…', (progress) async {
    final all = <(int, String, Rect)>[];
    for (int i = 0; i < pdf.pages.length; i++) {
      final page = await pdf.letters(i);
      for (final line in RegExp(r'[^\n]+').allMatches(page.text)) {
        if (line[0]!.toLowerCase().contains(term.toLowerCase())) {
          final area = page.between(line.start, line.end - 1).single;
          if (!area.isEmpty) all.add((i, line[0]!, area));
        }
      }
      progress(i + 1, pdf.pages.length);
    }
    if (all.isEmpty) throw const PdfProblem('No matching selectable lines.');
    return all;
  });
  if (hits == null || !context.mounted) return;
  final which = await showGlassOptions<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView.builder(
        itemCount: hits.length,
        itemBuilder: (ctx, i) => ListTile(
          title: Text(hits[i].$2),
          subtitle: Text('Page ${hits[i].$1 + 1}  ·  Replace whole line'),
          onTap: () => Navigator.pop(ctx, i),
        ),
      ),
    ),
  );
  if (which == null || !context.mounted) return;
  final (index, line, r) = hits[which];
  final next = await _prompt(
    context,
    'Replace line',
    'New text',
    initial: line,
  );
  if (next == null || next == line || !context.mounted) return;
  final out = await runJob(context, 'Replacing…', (_) async {
    final painter = TextPainter(
      text: TextSpan(
        text: next,
        style: const TextStyle(fontSize: 48, color: Color(0xff111111)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final png = await savePicture(
      painter.size,
      (painter.width * 2).round().clamp(64, 4096),
      (c, _) => painter.paint(c, Offset.zero),
    );
    painter.dispose();
    try {
      final out = await _target('edit.pdf');
      await PdfEngine.instance.run<Object?>('local.replace', {
        ...pdf.source,
        'out': out.path,
        'pages': [
          {
            'page': index,
            'lines': [
              [r.left, r.top, r.right, r.bottom, next, png.path],
            ],
          },
        ],
      });
      return out;
    } finally {
      deleteLater([png]);
    }
  });
  if (out != null && context.mounted) {
    await showResults(
      context,
      [ToolResult(out, '${source.title} edited.pdf')],
      original: source.stored,
      note: 'Line fitted in black type. Check nearby text before saving.',
    );
  }
}
