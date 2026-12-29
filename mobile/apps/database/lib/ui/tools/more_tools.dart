import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:image/image.dart' as img;
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/workbench/office.dart';
import 'package:database/ui/tools/compare_text.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/file_studio.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/read_pdf.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

Future<void> toTextLayout(
  BuildContext context,
  ToolFile source,
  bool office,
) async {
  try {
    final target = await runJob(context, 'Preparing text…', (progress) async {
      final file = await source.content(onProgress: progress);
      if (await file.length() > 16 * 1024 * 1024) {
        throw const PdfProblem('Choose a smaller file.');
      }
      final text = await _read(
        file,
        p.extension(source.name).toLowerCase(),
        office,
      );
      return printText(source.title, text);
    });
    if (target != null && context.mounted) {
      await showResults(
        context,
        [ToolResult(target, '${source.title}.pdf')],
        original: source.stored,
        note: 'Text layout only',
      );
    }
  } finally {
    source.close();
  }
}

Future<String> _read(File file, String ext, bool office) => Isolate.run(() {
  final bytes = file.readAsBytesSync();
  if (!office) return utf8.decode(bytes);
  final doc = OfficeFile(bytes, ext.substring(1));
  return doc.rows
      .map(
        (e) => doc.kind == 'xlsx' || doc.kind == 'pptx'
            ? '${e.label}    ${e.text}'
            : e.text,
      )
      .join('\n');
});

Future<void> moreTools(
  BuildContext context,
  PdfTool tool,
  ToolFile source,
  OpenPdf pdf,
) async {
  if (tool == PdfTool.compare) {
    final picked = await pickToolFiles(
      context,
      title: 'Second PDF',
      kinds: pdfKinds,
      kindName: 'PDF files',
    );
    if (picked.isEmpty || !context.mounted) return;
    final second = picked.single;
    OpenPdf? other;
    try {
      other = await openPdf(context, second);
      if (other == null || !context.mounted) return;
      final images = [PageImages(pdf), PageImages(other)];
      final count = pdf.pages.length > other.pages.length
          ? pdf.pages.length
          : other.pages.length;
      try {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (ctx) => Scaffold(
              appBar: const PlainBarComponent(title: 'Compare PDFs'),
              body: SafeArea(
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (final name in [source.name, second.name])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                    TextButton(
                      onPressed: () => compareText(
                        ctx,
                        images.first.document,
                        images.last.document,
                      ),
                      child: const Text('Find text changes with AI'),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: count,
                        itemBuilder: (ctx, index) => Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text('Page ${index + 1}'),
                            ),
                            InteractiveViewer(
                              maxScale: 5,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final image in images)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child:
                                            index >= image.document.pages.length
                                            ? const Text('No page')
                                            : AspectRatio(
                                                aspectRatio: image
                                                    .document
                                                    .pages[index]
                                                    .aspectRatio,
                                                child: PagePicture(
                                                  images: image,
                                                  page: index,
                                                  sharpness: 2,
                                                ),
                                              ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      } finally {
        for (final i in images) {
          i.close();
        }
      }
    } finally {
      await other?.close();
      second.close();
    }
    return;
  }
  if (tool == PdfTool.analyse) {
    final size = pdf.file.lengthSync();
    await showBottomSheetComponent<void>(
      context: context,
      builder: (_) => BottomSheetComponent(
        title: source.name,
        message:
            '${pdf.pages.length} pages  ·  ${formatBytes(size)}\nAverage ${formatBytes(size ~/ pdf.pages.length)} per page\n${pdf.isEncrypted ? 'Password protected' : 'No password'}\n\nPage sizes in points',
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .45,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: pdf.pages.length,
            itemBuilder: (_, i) => ListTile(
              title: Text('Page ${i + 1}'),
              trailing: Text(
                '${pdf.pages[i].width.round()} × ${pdf.pages[i].height.round()}',
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  if (tool == PdfTool.headers) {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _Margins(pdf, source)));
    return;
  }
  String? note;
  final result = await runJob(context, 'Preparing a copy…', (progress) async {
    final engine = PdfEngine.instance;
    if ([
      PdfTool.docx,
      PdfTool.xlsx,
      PdfTool.csv,
      PdfTool.epub,
      PdfTool.html,
    ].contains(tool)) {
      final reading = await readPdf(pdf, progress);
      final pages = reading.text;
      note = reading.skipped == 0
          ? 'Text only · check recognized words and layout'
          : 'Text only · ${reading.skipped} pages could not be scanned';
      final bytes = await _export(pages, tool.name, source.title);
      return ToolResult(
        await writtenCopy(bytes, tool.name),
        '${source.title}.${tool.name}',
      );
    }
    if (tool == PdfTool.repair) {
      final out = File(newPdfPath('recovered.pdf'));
      await out.parent.create(recursive: true);
      await engine.run<Object?>('assemble', {
        'sources': [pdf.source],
        'parts': [
          for (var i = 0; i < pdf.pages.length; i++) {'source': 0, 'page': i},
        ],
        'out': out.path,
      }, onProgress: progress);
      note = 'Rebuilt readable pages · forms, protection and links may be lost';
      return ToolResult(out, '${source.title} rebuilt.pdf');
    }
    final folder = Directory(p.dirname(newPdfPath('pages')));
    await folder.create(recursive: true);
    try {
      final images = (await engine.run<List<Object?>>('toImages', {
        ...pdf.source,
        'dpi': 144,
        'format': 'jpg',
        'out': folder.path,
        'name': 'Page',
      }, onProgress: progress)).cast<String>().toList();
      if (tool == PdfTool.zip) {
        final out = File(newPdfPath('pages.zip'));
        await out.parent.create(recursive: true);
        final zip = ZipFileEncoder()..create(out.path);
        try {
          for (final path in images) {
            await zip.addFile(File(path));
          }
        } finally {
          await zip.close();
        }
        note = 'JPG pages · 144 dpi';
        return ToolResult(out, '${source.title}.zip');
      }
      if (tool == PdfTool.invert || tool == PdfTool.mono) {
        for (final (i, path) in images.indexed) {
          await _filter(path, tool == PdfTool.invert);
          progress(i + 1, images.length);
        }
      }
      final out = File(newPdfPath('pages.pdf'));
      await out.parent.create(recursive: true);
      await engine.run<Object?>('assemble', {
        'sources': [
          for (final path in images) {'path': path, 'isImage': true},
        ],
        'parts': [
          for (var i = 0; i < images.length; i++) {'source': i},
        ],
        'out': out.path,
      }, onProgress: progress);
      note = 'Image pages · no selectable text, forms or password';
      return ToolResult(out, '${source.title} ${tool.title}.pdf');
    } finally {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  });
  if (result != null && context.mounted) {
    await showResults(context, [result], original: source.stored, note: note);
  }
}

Future<List<int>> _export(List<String> pages, String kind, String title) =>
    Isolate.run(() => exportText(pages, kind, title));
Future<void> _filter(String path, bool invert) => Isolate.run(() {
  final file = File(path);
  final pic = img.decodeJpg(file.readAsBytesSync())!;
  file.writeAsBytesSync(
    img.encodeJpg(invert ? img.invert(pic) : img.grayscale(pic), quality: 92),
  );
});

class _Margins extends StatefulWidget {
  const _Margins(this.pdf, this.source);
  final OpenPdf pdf;
  final ToolFile source;
  @override
  State<_Margins> createState() => _MarginsState();
}

class _MarginsState extends State<_Margins> {
  final header = TextEditingController(), footer = TextEditingController();
  @override
  void dispose() {
    header.dispose();
    footer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'Header & footer',
    actionLabel: 'Apply to all pages',
    onAction: header.text.trim().isEmpty && footer.text.trim().isEmpty
        ? null
        : _write,
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final field in [header, footer])
          TextField(
            controller: field,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: field == header ? 'Header' : 'Footer',
            ),
            onChanged: (_) => setState(() {}),
          ),
        const Text(
          'Text is centred near the page edge. Check the preview for overlaps.',
        ),
      ],
    ),
  );
  Future<void> _write() async {
    final result = await runJob(context, 'Adding text…', (progress) async {
      final stamps = <Map<String, Object?>>[];
      final files = <File>[];
      try {
        for (final field in [header, footer]) {
          if (field.text.trim().isEmpty) continue;
          final text = TextPainter(
            text: TextSpan(
              text: field.text.trim(),
              style: const TextStyle(color: Color(0xff151515), fontSize: 36),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 1550);
          final r = ui.PictureRecorder();
          text.paint(Canvas(r), Offset.zero);
          final picture = r.endRecording();
          final image = await picture.toImage(
            text.width.ceil() + 2,
            text.height.ceil() + 2,
          );
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = await writtenCopy(bytes!.buffer.asUint8List(), 'png');
          files.add(file);
          stamps.add({
            'image': file.path,
            'width': image.width / 1800,
            'height': image.height / 1800,
            'x': .5,
            'y': field == header ? 0.04 : 0.96,
          });
          image.dispose();
          picture.dispose();
          text.dispose();
        }
        final out = File(newPdfPath('stamped.pdf'));
        await out.parent.create(recursive: true);
        await PdfEngine.instance.run<Object?>('stamp', {
          ...widget.pdf.source,
          'stamps': stamps,
          'out': out.path,
        }, onProgress: progress);
        return ToolResult(out, '${widget.source.title} labelled.pdf');
      } finally {
        for (final f in files) {
          await deleteWorkingCopy(f);
        }
      }
    });
    if (result != null && mounted) {
      await showResults(
        context,
        [result],
        original: widget.source.stored,
        closesPage: true,
      );
    }
  }
}
