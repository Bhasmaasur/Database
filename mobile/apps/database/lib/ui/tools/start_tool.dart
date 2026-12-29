import 'dart:async';
import 'dart:io';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:flutter/services.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/pages/pdf_viewer_page.dart';
import 'package:database/ui/pages/scanner/scanner_capture_page.dart';
import 'package:database/ui/tools/annotate_page.dart';
import 'package:database/ui/tools/assemble_page.dart';
import 'package:database/ui/tools/clip_page.dart';
import 'package:database/ui/tools/crop_page.dart';
import 'package:database/ui/tools/cut_page.dart';
import 'package:database/ui/tools/erase_page.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/file_studio.dart';
import 'package:database/ui/tools/more_tools.dart';
import 'package:database/ui/tools/organise_page.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/redact_page.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/sign_page.dart';
import 'package:database/ui/tools/simple_pages.dart';
import 'package:database/ui/tools/split_page.dart';
import 'package:database/ui/tools/text_to_pdf_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/ui/tools/tools_tab.dart';
import 'package:database/ui/tools/watermark_page.dart';
import 'package:database/ui/tools/web_to_pdf_page.dart';
import 'package:database/ui/tools/workshop.dart';
import 'package:database/ui/viewer/viewer_toolbar.dart';
import 'package:database/utils/file_util.dart';
import 'package:material_ui/material_ui.dart';

/// Starts a tool, with [file] if the user is looking at one already.
Future<void> startTool(
  BuildContext context,
  PdfTool tool, {
  DatabaseFile? file,
  Future<bool> Function(List<File> files)? onUploadFiles,
}) async {
  if (const {
    PdfTool.rich,
    PdfTool.excel,
    PdfTool.slides,
    PdfTool.ebook,
    PdfTool.fromTiff,
    PdfTool.markdown,
    PdfTool.fromHtml,
    PdfTool.fromCsv,
    PdfTool.transcribe,
    PdfTool.invoice,
    PdfTool.pos,
    PdfTool.share,
    PdfTool.board,
  }.contains(tool)) {
    return createLocal(context, tool);
  }
  switch (tool) {
    case PdfTool.editFile ||
        PdfTool.office ||
        PdfTool.photo ||
        PdfTool.media ||
        PdfTool.textFile ||
        PdfTool.raw ||
        PdfTool.officePdf ||
        PdfTool.textFilePdf:
      final office = tool == PdfTool.office || tool == PdfTool.officePdf;
      final files = await pickToolFiles(
        context,
        title: tool.title,
        kinds: tool == PdfTool.media
            ? mediaKinds
            : tool == PdfTool.textFile
            ? const {
                '.txt',
                '.md',
                '.csv',
                '.tsv',
                '.html',
                '.xml',
                '.json',
                '.log',
                '.yaml',
                '.yml',
                '.py',
                '.dart',
                '.js',
                '.kt',
                '.java',
                '.sql',
                '.srt',
                '.css',
                '.sh',
                '.ini',
                '.toml',
              }
            : office
            ? officeKinds
            : tool == PdfTool.photo
            ? imageKinds
            : tool == PdfTool.textFilePdf
            ? const {'.txt', '.tsv', '.log'}
            : const <String>{},
        kindName: tool == PdfTool.media
            ? 'audio or video files'
            : tool == PdfTool.textFile
            ? 'text files'
            : office
            ? 'Office documents or EPUB'
            : tool == PdfTool.photo
            ? 'images'
            : 'files',
      );
      if (files.isEmpty || !context.mounted) return;
      final picked = files.single;
      if (tool == PdfTool.officePdf || tool == PdfTool.textFilePdf) {
        return toTextLayout(context, picked, office);
      }
      if (tool == PdfTool.editFile) {
        if (picked.stored != null) {
          return FileUtil.openFile(context, picked.stored!);
        }
        if (picked.isPdf) return _view(context, picked);
      }
      return fileStudio(context, picked, raw: tool == PdfTool.raw);
    case PdfTool.textToPdf:
      return _push(context, const TextToPdfPage());
    case PdfTool.webToPdf:
      return _push(context, const WebToPdfPage());
    case PdfTool.scan:
      return _push(context, ScannerCapturePage(onUploadFiles: onUploadFiles!));
    case PdfTool.imageToPdf || PdfTool.merge:
      final onlyImages = tool == PdfTool.imageToPdf;
      final files = await pickToolFiles(
        context,
        title: tool.title,
        kinds: onlyImages ? imageKinds : {...pdfKinds, ...imageKinds},
        kindName: onlyImages ? 'images' : 'PDF files or images',
        many: true,
      );
      if (files.isEmpty || !context.mounted) return;
      return _push(context, AssemblePage(files: files, onlyImages: onlyImages));
    case PdfTool.wordToPdf:
      final files = await pickToolFiles(
        context,
        title: tool.title,
        kinds: const {'.docx'},
        kindName: 'Word files (.docx)',
      );
      if (files.isEmpty || !context.mounted) return;
      return _wordToPdf(context, files.single);
    default:
      break;
  }

  ToolFile? source = file == null ? null : ToolFile.stored(file);
  if (source == null) {
    final files = await pickToolFiles(
      context,
      title: tool.title,
      kinds: tool == PdfTool.erase
          ? const {'.pdf', '.docx', '.xlsx', '.pptx'}
          : pdfKinds,
      kindName: tool == PdfTool.erase
          ? 'PDF, DOCX, XLSX or PPTX files'
          : 'PDF files',
    );
    if (files.isEmpty || !context.mounted) return;
    source = files.single;
  }
  if (tool == PdfTool.erase && !source.isPdf) {
    return cleanOffice(context, source);
  }
  if (tool == PdfTool.ask) return _push(context, AskPage(source));
  if (tool == PdfTool.view) return _view(context, source);
  final document = await openPdf(context, source);
  if (document == null || !context.mounted) {
    source.close();
    await document?.close();
    return;
  }
  try {
    await _change(context, tool, source, document);
  } finally {
    try {
      await document.close();
    } finally {
      source.close();
    }
  }
}

Future<void> _push(BuildContext context, Widget page) => Navigator.of(
  context,
).push(MaterialPageRoute<Object?>(builder: (_) => page));

Future<void> _change(
  BuildContext context,
  PdfTool tool,
  ToolFile file,
  OpenPdf document,
) async {
  switch (tool) {
    case PdfTool.ask:
      return _push(context, AskPage(file, document: document));
    case PdfTool.replace ||
        PdfTool.resize ||
        PdfTool.ocr ||
        PdfTool.summary ||
        PdfTool.inspect ||
        PdfTool.scanPrivacy ||
        PdfTool.privacy ||
        PdfTool.check ||
        PdfTool.label ||
        PdfTool.pptx ||
        PdfTool.tiff:
      return processLocal(context, tool, file, document);
    case PdfTool.docx ||
        PdfTool.xlsx ||
        PdfTool.csv ||
        PdfTool.html ||
        PdfTool.epub ||
        PdfTool.zip ||
        PdfTool.flatten ||
        PdfTool.mono ||
        PdfTool.invert ||
        PdfTool.analyse ||
        PdfTool.repair ||
        PdfTool.compare ||
        PdfTool.headers:
      return moreTools(context, tool, file, document);
    case PdfTool.extractImages:
      final results = await runImages(
        context,
        document,
        'extractImages',
        const {},
        file.title,
      );
      if (results == null || !context.mounted) return;
      if (results.isEmpty) {
        showToast(context, 'There are no images in this PDF');
        return;
      }
      await showResults(context, results, original: file.stored);
    case PdfTool.unprotect:
      if (!document.isEncrypted) {
        showToast(context, 'This PDF is not protected');
        return;
      }
      final target = File(newPdfPath(file.name));
      await target.parent.create(recursive: true);
      if (!context.mounted) return;
      final done = await runJob(context, 'Working…', (_) async {
        await PdfEngine.instance.run<Object?>('unprotect', {
          ...document.source,
          'out': target.path,
        });
        return true;
      });
      if (done == null || !context.mounted) return;
      await showResults(
        context,
        [ToolResult(target, '${file.title}${tool.mark}.pdf')],
        original: file.stored,
        canReplace: true,
        note: 'Opens without a password',
      );
    default:
      await _push(context, switch (tool) {
        PdfTool.split => SplitPage(file: file, document: document),
        PdfTool.organise => OrganisePage(file: file, document: document),
        PdfTool.cut => CutPage(file: file, document: document),
        PdfTool.compress => CompressPage(file: file, document: document),
        PdfTool.crop => CropPage(file: file, document: document),
        PdfTool.pdfToText => ToTextPage(file: file, document: document),
        PdfTool.watermark => WatermarkPage(file: file, document: document),
        PdfTool.pageNumbers => NumbersPage(file: file, document: document),
        PdfTool.pdfToImage => ToImagesPage(file: file, document: document),
        PdfTool.sign => SignPage(file: file, document: document),
        PdfTool.annotate => AnnotatePage(file: file, document: document),
        PdfTool.protect => ProtectPage(file: file, document: document),
        PdfTool.erase => ErasePage(file: file, document: document),
        PdfTool.redact => RedactPage(file: file, document: document),
        _ => throw ArgumentError(tool),
      });
  }
}

/// Files in the app are shown as from its lists. Others only for now, and can be saved.
Future<void> _view(BuildContext context, ToolFile file) async {
  if (file.stored case final stored?) return FileUtil.openFile(context, stored);
  final content = await runJob(context, 'Opening…', (_) => file.content());
  if (content == null || !context.mounted) return file.close();
  final document = PhoneDocument(content);
  Future<void> save(BuildContext context) =>
      showResults(context, [ToolResult(content, file.name)], closesPage: true);
  try {
    await _push(
      context,
      PdfViewerPage(
        document: document,
        actions: ViewerActions(
          edit: (viewer) async {
            final tool = await choosePdfTool(viewer);
            if (tool == null || !viewer.mounted) return;
            final pdf = await openPdf(viewer, file);
            if (pdf == null) return;
            try {
              if (viewer.mounted) await _change(viewer, tool, file, pdf);
            } finally {
              await pdf.close();
            }
          },
          openExternally: save,
          openExternallyLabel: 'Save in Database',
        ),
      ),
    );
  } finally {
    document.close();
    file.close();
  }
}

Future<void> _wordToPdf(BuildContext context, ToolFile file) async {
  final page = await rootBundle.loadString('assets/web/word.html');
  if (!context.mounted) return file.close();
  var isSimple = false;
  final result = await runJob(context, 'Converting…', (progress) async {
    final document = await file.content(onProgress: progress);
    try {
      return await PdfEngine.instance.write(
        page,
        files: {'document': document},
        waits: true,
        name: 'word.pdf',
      );
    } on PdfBrowserSilent {
      isSimple = true;
      final target = File(newPdfPath('word.pdf'));
      await target.parent.create(recursive: true);
      await PdfEngine.instance.run<Object?>('fromWord', {
        'path': document.path,
        'out': target.path,
      });
      return target;
    }
  });
  if (isSimple && result != null && context.mounted) {
    showToolMessage(context, 'Text only: this phone could not keep the layout');
  }
  if (result != null && context.mounted) {
    await showResults(context, [
      ToolResult(result, '${file.title}.pdf'),
    ], original: file.stored);
  }
  file.close();
}
