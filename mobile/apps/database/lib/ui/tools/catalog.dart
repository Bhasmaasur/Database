import 'package:database/ui/tools/pdf_tool.dart';

class ToolCard {
  const ToolCard(this.title, this.commands, [this.hint = '']);
  final String title, hint;
  final List<PdfTool> commands;
  PdfTool get icon => commands.first;
  bool get hasOptions => commands.length > 1;
  static final _splitter = RegExp(r'[^a-z0-9]+');
  ToolCard? filter(String query, String group) {
    if (query.isEmpty) return this;
    final words = query.toLowerCase().split(_splitter);
    bool match(String text) {
      final tokens = text.toLowerCase().split(_splitter);
      return words.every((w) => tokens.any((t) => t.startsWith(w)));
    }

    if (words.every((w) => w.isEmpty)) return null;
    if (match('$group $title $hint')) return this;
    for (final t in commands) {
      if (match('$group $title ${t.title} ${aliases[t] ?? ""}')) return this;
    }
    return null;
  }
}

enum Shelf {
  quick('Quick access', [
    ToolCard('Open file', [PdfTool.editFile], 'Phone or vault'),
    ToolCard('Scan', [PdfTool.scan], 'Books & paper'),
    ToolCard('AI eraser', [PdfTool.erase], 'Marks & links'),
  ]),
  pages('Pages', [
    ToolCard('Organize', [PdfTool.organise]),
    ToolCard('Merge', [PdfTool.merge]),
    ToolCard('Split', [PdfTool.split]),
    ToolCard('Crop & resize', [PdfTool.crop, PdfTool.resize]),
    ToolCard('Cut', [PdfTool.cut]),
    ToolCard('Compress', [PdfTool.compress]),
  ]),
  edit('Edit & sign', [
    ToolCard('Annotate', [PdfTool.annotate]),
    ToolCard('eSign', [PdfTool.sign]),
    ToolCard('Watermark', [PdfTool.watermark]),
  ]),
  create('Create PDF', [
    ToolCard('Images to PDF', [PdfTool.imageToPdf, PdfTool.fromTiff]),
    ToolCard('From Office', [
      PdfTool.wordToPdf,
      PdfTool.excel,
      PdfTool.slides,
      PdfTool.officePdf,
    ]),
    ToolCard('Web page', [PdfTool.webToPdf, PdfTool.fromHtml]),
    ToolCard('Text files', [
      PdfTool.textFilePdf,
      PdfTool.markdown,
      PdfTool.fromCsv,
    ]),
  ]),
  export('Export PDF', [
    ToolCard('To Office', [
      PdfTool.docx,
      PdfTool.xlsx,
      PdfTool.pptx,
      PdfTool.csv,
    ]),
    ToolCard('PDF to images', [PdfTool.pdfToImage, PdfTool.tiff, PdfTool.zip]),
  ]),
  secure('Privacy', [
    ToolCard('Passwords', [PdfTool.protect, PdfTool.unprotect]),
  ]);

  const Shelf(this.title, this.cards);
  final String title;
  final List<ToolCard> cards;
  List<ToolCard> forViewer() => switch (this) {
    create => const [],
    quick => [cards.last],
    pages => cards.where((c) => c.icon != PdfTool.merge).toList(),
    _ => cards,
  };
}

const optionNames = {
  PdfTool.imageToPdf: 'JPG, PNG or other photos',
  PdfTool.fromTiff: 'TIFF file',
  PdfTool.officePdf: 'Text only · OpenDocument or Office',
  PdfTool.textFilePdf: 'Plain text · TXT, TSV or log',
  PdfTool.markdown: 'Formatted Markdown',
  PdfTool.fromCsv: 'CSV table',
  PdfTool.webToPdf: 'Website address',
  PdfTool.fromHtml: 'HTML file',
  PdfTool.zip: 'Page images in a ZIP',
  PdfTool.protect: 'Lock PDF',
  PdfTool.unprotect: 'Unlock PDF',
};
const aliases = <PdfTool, String>{
  PdfTool.editFile: 'view pdf viewer open document phone storage library vault',
  PdfTool.scan: 'scanner camera capture document pages',
  PdfTool.erase:
      'pdf remove watermarks links hyperlinks diagonal stamps cleanup clean',
  PdfTool.organise:
      'rotate rearrange delete remove duplicate reorder turn pages',
  PdfTool.merge: 'combine join append multiple documents together',
  PdfTool.split: 'extract separate ranges divide pages',
  PdfTool.compress: 'shrink reduce size smaller attachment mb kb',
  PdfTool.annotate: 'draw highlight pencil notes markup',
  PdfTool.sign: 'sign e-sign handwritten signature photo gallery transparent ink',
  PdfTool.wordToPdf: 'docx import',
  PdfTool.officePdf: 'odt ods odp',
  PdfTool.imageToPdf: 'photo jpg jpeg png import',
  PdfTool.excel: 'xlsx spreadsheet import',
  PdfTool.slides: 'pptx powerpoint import',
  PdfTool.textFilePdf: 'txt log tsv plain',
  PdfTool.markdown: 'md formatted',
  PdfTool.webToPdf: 'url website link',
  PdfTool.pdfToImage: 'pdf to jpg jpeg png pictures',
  PdfTool.docx: 'docx',
  PdfTool.xlsx: 'xlsx spreadsheet',
  PdfTool.pptx: 'pptx powerpoint',
  PdfTool.protect: 'add encrypt lock',
  PdfTool.unprotect: 'remove password decrypt unlock',
};
