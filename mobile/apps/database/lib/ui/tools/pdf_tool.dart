import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/widgets.dart';

enum ToolGroup {
  cleanup('Clean up'),
  inspect('Review'),
  files('Files'),
  create('Create PDF'),
  edit('Edit'),
  annotate('Annotate'),
  export('Export'),
  secure('Secure'),
  business('Business');

  final String title;

  const ToolGroup(this.title);
}

/// Editor commands. See catalog.dart for the user-facing groups.
enum PdfTool {
  erase(ToolGroup.cleanup, 'AI eraser', HugeIcons.strokeRoundedEraser, _indigo),
  replace(
    ToolGroup.edit,
    'Edit PDF text',
    HugeIcons.strokeRoundedPencilEdit02,
    _blue,
  ),
  resize(
    ToolGroup.edit,
    'Resize PDF',
    HugeIcons.strokeRoundedGridView,
    _indigo,
  ),
  ocr(
    ToolGroup.inspect,
    'Searchable PDF',
    HugeIcons.strokeRoundedFileScan,
    _teal,
  ),
  summary(
    ToolGroup.inspect,
    'Summarize',
    HugeIcons.strokeRoundedIdea01,
    _indigo,
  ),
  ask(ToolGroup.inspect, 'Ask a PDF', HugeIcons.strokeRoundedQuoteDown, _blue),
  inspect(
    ToolGroup.inspect,
    'Size analysis',
    HugeIcons.strokeRoundedDashboardSquare01,
    _orange,
  ),
  scanPrivacy(
    ToolGroup.secure,
    'Privacy scan',
    HugeIcons.strokeRoundedViewOff,
    _indigo,
  ),
  privacy(
    ToolGroup.secure,
    'Clear metadata',
    HugeIcons.strokeRoundedEraser01,
    _teal,
  ),
  check(
    ToolGroup.secure,
    'Check redactions',
    HugeIcons.strokeRoundedSearch01,
    _red,
  ),
  label(
    ToolGroup.secure,
    'Fingerprint PDF',
    HugeIcons.strokeRoundedTags,
    _orange,
  ),
  pptx(
    ToolGroup.export,
    'PDF to slides',
    HugeIcons.strokeRoundedPresentation01,
    _orange,
  ),
  tiff(ToolGroup.export, 'PDF to TIFF', HugeIcons.strokeRoundedAlbum02, _blue),
  rich(
    ToolGroup.create,
    'Rich text PDF',
    HugeIcons.strokeRoundedTextBold,
    _blue,
  ),
  excel(
    ToolGroup.create,
    'Excel to PDF',
    HugeIcons.strokeRoundedGridTable,
    _green,
  ),
  slides(
    ToolGroup.create,
    'Slides to PDF',
    HugeIcons.strokeRoundedPresentation01,
    _orange,
  ),
  ebook(
    ToolGroup.create,
    'eBook to PDF',
    HugeIcons.strokeRoundedNotebook01,
    _indigo,
  ),
  fromTiff(
    ToolGroup.create,
    'TIFF to PDF',
    HugeIcons.strokeRoundedAlbum02,
    _purple,
  ),
  markdown(
    ToolGroup.create,
    'Markdown to PDF',
    HugeIcons.strokeRoundedHeading02,
    _graphite,
  ),
  fromHtml(
    ToolGroup.create,
    'HTML to PDF',
    HugeIcons.strokeRoundedSourceCode,
    _orange,
  ),
  fromCsv(
    ToolGroup.create,
    'CSV to PDF',
    HugeIcons.strokeRoundedLeftToRightListDash,
    _teal,
  ),
  transcribe(
    ToolGroup.create,
    'Audio to PDF',
    HugeIcons.strokeRoundedMusicNote01,
    _red,
  ),
  invoice(
    ToolGroup.business,
    'GST invoice',
    HugeIcons.strokeRoundedMoney01,
    _blue,
  ),
  pos(
    ToolGroup.business,
    'POS billing',
    HugeIcons.strokeRoundedCalculator,
    _green,
  ),
  share(
    ToolGroup.business,
    'Peer sharing',
    HugeIcons.strokeRoundedShare03,
    _indigo,
  ),
  board(
    ToolGroup.business,
    'Live whiteboard',
    HugeIcons.strokeRoundedPaintBrush01,
    _orange,
  ),
  editFile(
    ToolGroup.files,
    'Open & edit',
    HugeIcons.strokeRoundedFile01,
    _blue,
  ),
  office(
    ToolGroup.files,
    'Office & books',
    HugeIcons.strokeRoundedDoc01,
    _indigo,
  ),
  photo(ToolGroup.files, 'Edit image', HugeIcons.strokeRoundedImage01, _green),
  media(
    ToolGroup.files,
    'Audio & video',
    HugeIcons.strokeRoundedVideo01,
    _orange,
  ),
  textFile(
    ToolGroup.files,
    'Edit text',
    HugeIcons.strokeRoundedNoteEdit,
    _teal,
  ),
  raw(
    ToolGroup.files,
    'Byte editor',
    HugeIcons.strokeRoundedSourceCode,
    _graphite,
  ),
  officePdf(
    ToolGroup.create,
    'Office text to PDF',
    HugeIcons.strokeRoundedGridTable,
    _green,
  ),
  textFilePdf(
    ToolGroup.create,
    'Plain text file',
    HugeIcons.strokeRoundedNote01,
    _orange,
  ),
  docx(ToolGroup.export, 'PDF to Word', HugeIcons.strokeRoundedDoc01, _blue),
  xlsx(
    ToolGroup.export,
    'PDF to Excel',
    HugeIcons.strokeRoundedGridTable,
    _green,
  ),
  csv(
    ToolGroup.export,
    'PDF to CSV',
    HugeIcons.strokeRoundedLeftToRightListDash,
    _teal,
  ),
  html(
    ToolGroup.export,
    'PDF to HTML',
    HugeIcons.strokeRoundedSourceCode,
    _orange,
  ),
  epub(
    ToolGroup.export,
    'PDF to EPUB',
    HugeIcons.strokeRoundedNotebook01,
    _purple,
  ),
  zip(
    ToolGroup.export,
    'PDF to ZIP',
    HugeIcons.strokeRoundedFileArchive,
    _indigo,
  ),
  flatten(
    ToolGroup.secure,
    'Flatten PDF',
    HugeIcons.strokeRoundedFileSync,
    _teal,
  ),
  invert(
    ToolGroup.edit,
    'Invert colours',
    HugeIcons.strokeRoundedPaintBoard,
    _indigo,
  ),
  mono(ToolGroup.edit, 'Grayscale', HugeIcons.strokeRoundedImage02, _graphite),
  repair(
    ToolGroup.inspect,
    'Repair PDF',
    HugeIcons.strokeRoundedTools,
    _orange,
  ),
  compare(
    ToolGroup.inspect,
    'Compare PDFs',
    HugeIcons.strokeRoundedSplit,
    _purple,
  ),
  analyse(
    ToolGroup.inspect,
    'PDF details',
    HugeIcons.strokeRoundedInformationCircle,
    _blue,
  ),
  headers(
    ToolGroup.annotate,
    'Header & footer',
    HugeIcons.strokeRoundedHeading01,
    _indigo,
  ),
  view(ToolGroup.files, 'View PDF', HugeIcons.strokeRoundedEye, _blue),
  imageToPdf(
    ToolGroup.create,
    'Image to PDF',
    HugeIcons.strokeRoundedImage02,
    _green,
  ),
  textToPdf(ToolGroup.create, 'Text to PDF', HugeIcons.strokeRoundedText, _red),
  webToPdf(
    ToolGroup.create,
    'URL to PDF',
    HugeIcons.strokeRoundedBrowser,
    _blue,
  ),
  scan(ToolGroup.create, 'PDF Scanner', HugeIcons.strokeRoundedFileScan, _teal),
  wordToPdf(
    ToolGroup.create,
    'Word to PDF',
    HugeIcons.strokeRoundedDoc01,
    _indigo,
  ),
  merge(ToolGroup.edit, 'Merge files', HugeIcons.strokeRoundedGitMerge, _blue),
  split(ToolGroup.edit, 'Split', HugeIcons.strokeRoundedSplit, _orange),
  organise(
    ToolGroup.edit,
    'Organize pages',
    HugeIcons.strokeRoundedSorting05,
    _teal,
  ),
  cut(ToolGroup.edit, 'Cut Page', HugeIcons.strokeRoundedScissor01, _orange),
  compress(
    ToolGroup.edit,
    'Compress PDF',
    HugeIcons.strokeRoundedFileArchive,
    _purple,
  ),
  extractImages(
    ToolGroup.export,
    'Extract images',
    HugeIcons.strokeRoundedAlbum02,
    _purple,
  ),
  crop(ToolGroup.edit, 'Crop Page', HugeIcons.strokeRoundedCrop, _blue),
  pdfToText(
    ToolGroup.export,
    'Text & OCR',
    HugeIcons.strokeRoundedTextFont,
    _teal,
  ),
  watermark(
    ToolGroup.annotate,
    'Add Watermark',
    HugeIcons.strokeRoundedStamp,
    _purple,
  ),
  pageNumbers(
    ToolGroup.annotate,
    'Add Page Numbers',
    HugeIcons.strokeRoundedLeftToRightListNumber,
    _red,
  ),
  pdfToImage(
    ToolGroup.export,
    'JPG or PNG',
    HugeIcons.strokeRoundedImage01,
    _green,
  ),
  sign(
    ToolGroup.annotate,
    'E-Signature',
    HugeIcons.strokeRoundedSignature,
    _red,
  ),
  annotate(
    ToolGroup.annotate,
    'Annotate PDF',
    HugeIcons.strokeRoundedHighlighter,
    _purple,
  ),
  protect(
    ToolGroup.secure,
    'Password Protect',
    HugeIcons.strokeRoundedSquareLock01,
    _red,
  ),
  unprotect(
    ToolGroup.secure,
    'Remove Protection',
    HugeIcons.strokeRoundedSquareUnlock01,
    _green,
  ),
  redact(
    ToolGroup.secure,
    'Redact',
    HugeIcons.strokeRoundedEraser01,
    _graphite,
  );

  final ToolGroup group;
  final String title;
  final List<List<dynamic>> icon;
  final Color Function(ColorTokens colors) tint;

  const PdfTool(this.group, this.title, this.icon, this.tint);

  /// Added to the name of a document that was changed.
  String get mark => switch (this) {
    annotate => ' annotated',
    sign => ' signed',
    redact => ' redacted',
    compress => ' small',
    crop => ' cropped',
    cut => ' cut',
    organise => ' pages',
    watermark => ' watermark',
    pageNumbers => ' numbered',
    protect => ' protected',
    unprotect => ' open',
    _ => '',
  };
}

Color _blue(ColorTokens colors) => colors.blue;
Color _green(ColorTokens colors) => colors.green;
Color _red(ColorTokens colors) => colors.warning;
Color _orange(ColorTokens colors) => colors.accentOrange;
Color _purple(ColorTokens colors) => colors.purple;
Color _teal(ColorTokens colors) => colors.accentTeal;
Color _indigo(ColorTokens colors) => const Color(0xFF5856D6);
Color _graphite(ColorTokens colors) => const Color(0xFF48484F);
