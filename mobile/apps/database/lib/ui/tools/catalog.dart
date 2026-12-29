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
    final found = [
      for (final t in commands)
        if (match('$group $title ${t.title} ${aliases[t] ?? ""}')) t,
    ];
    if (found.isEmpty) return null;
    if (found.length == commands.length) return this;
    return ToolCard(found.length == 1 ? found.first.title : title, found);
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
    ToolCard('Cut page', [PdfTool.cut]),
    ToolCard('Compress', [PdfTool.compress]),
  ]),
  edit('Edit & sign', [
    ToolCard('Edit PDF text', [PdfTool.replace]),
    ToolCard('Annotate', [PdfTool.annotate]),
    ToolCard('Sign', [PdfTool.sign]),
    ToolCard('Watermark', [PdfTool.watermark]),
    ToolCard('Page labels', [PdfTool.pageNumbers, PdfTool.headers]),
    ToolCard('Colours', [PdfTool.mono, PdfTool.invert]),
  ]),
  create('Create PDF', [
    ToolCard('Images', [PdfTool.imageToPdf, PdfTool.fromTiff]),
    ToolCard('From Office', [
      PdfTool.wordToPdf,
      PdfTool.excel,
      PdfTool.slides,
      PdfTool.officePdf,
    ]),
    ToolCard('Write a PDF', [PdfTool.rich, PdfTool.textToPdf]),
    ToolCard('Text files', [
      PdfTool.textFilePdf,
      PdfTool.markdown,
      PdfTool.fromCsv,
    ]),
    ToolCard('Web page', [PdfTool.webToPdf, PdfTool.fromHtml]),
    ToolCard('eBook', [PdfTool.ebook]),
  ]),
  export('Export PDF', [
    ToolCard('Text & OCR', [PdfTool.pdfToText]),
    ToolCard('To Office', [
      PdfTool.docx,
      PdfTool.xlsx,
      PdfTool.pptx,
      PdfTool.csv,
    ]),
    ToolCard('Page images', [PdfTool.pdfToImage, PdfTool.tiff, PdfTool.zip]),
    ToolCard('Extract images', [PdfTool.extractImages]),
    ToolCard('HTML & EPUB', [PdfTool.html, PdfTool.epub]),
  ]),
  secure('Privacy', [
    ToolCard('Redact', [PdfTool.redact]),
    ToolCard('Privacy scan', [PdfTool.scanPrivacy, PdfTool.check]),
    ToolCard('Passwords', [PdfTool.protect, PdfTool.unprotect]),
    ToolCard('Clear metadata', [PdfTool.privacy]),
    ToolCard('Fingerprint', [PdfTool.label]),
    ToolCard('Flatten', [PdfTool.flatten]),
  ]),
  review('Review', [
    ToolCard('Compare PDFs', [PdfTool.compare]),
    ToolCard('Repair PDF', [PdfTool.repair]),
  ]),
  other('More', [
    ToolCard('File editors', [PdfTool.textFile, PdfTool.raw]),
    ToolCard('Billing', [PdfTool.invoice, PdfTool.pos]),
  ]);

  const Shelf(this.title, this.cards);
  final String title;
  final List<ToolCard> cards;
  List<ToolCard> forViewer() => switch (this) {
    create || other => const [],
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
  PdfTool.textToPdf: 'Plain text',
  PdfTool.rich: 'Rich text',
  PdfTool.webToPdf: 'Website address',
  PdfTool.fromHtml: 'HTML file',
  PdfTool.zip: 'Page images in a ZIP',
  PdfTool.protect: 'Add a password',
  PdfTool.unprotect: 'Remove password',
  PdfTool.scanPrivacy: 'Scan for private information',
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
  PdfTool.mono: 'black white color grayscale greyscale',
  PdfTool.invert: 'colors negative dark',
  PdfTool.replace: 'modify replace content',
  PdfTool.annotate: 'draw highlight pencil notes markup',
  PdfTool.sign: 'handwritten signature',
  PdfTool.wordToPdf: 'docx import',
  PdfTool.officePdf: 'odt ods odp',
  PdfTool.imageToPdf: 'photo jpg jpeg png import',
  PdfTool.excel: 'xlsx spreadsheet import',
  PdfTool.slides: 'pptx powerpoint import',
  PdfTool.ebook: 'epub import',
  PdfTool.textFilePdf: 'txt log tsv plain',
  PdfTool.markdown: 'md formatted',
  PdfTool.webToPdf: 'url website link',
  PdfTool.pdfToImage: 'pdf to jpg jpeg png pictures',
  PdfTool.pdfToText: 'read copy extract scan recognize hindi english txt',
  PdfTool.docx: 'docx',
  PdfTool.xlsx: 'xlsx spreadsheet',
  PdfTool.pptx: 'pptx powerpoint',
  PdfTool.redact: 'black out hide phone email sensitive numbers ai',
  PdfTool.scanPrivacy: 'ai metadata email phone personal sensitive details',
  PdfTool.compare: 'changes differences ai revisions versions',
  PdfTool.repair: 'fix damaged broken corrupt',
  PdfTool.protect: 'add encrypt lock',
  PdfTool.unprotect: 'remove password decrypt unlock',
  PdfTool.textFile: 'txt md csv html code json',
  PdfTool.raw: 'hexadecimal binary bytes',
  PdfTool.pos: 'receipt point of sale',
};
