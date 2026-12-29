import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/settings/components/color_card.dart';
import 'package:database/ui/tools/page_canvas.dart';
import 'package:database/ui/tools/page_grid.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final _logger = Logger('Tools');

/// Shows [message] while [job] runs. Null if it failed, which the user was told then.
Future<T?> runJob<T>(
  BuildContext context,
  String message,
  Future<T> Function(PdfProgress progress) job,
) async {
  final dialog = await showDatabaseProgressDialog(context, message);
  try {
    final result = await job((done, total) {
      if (total > 1 && context.mounted) {
        dialog.update(message: '$message ${(done * 100 / total).round()}%');
      }
    });
    await dialog.hide();
    return result;
  } catch (e, s) {
    await dialog.hide();
    if (e is PdfPasswordException) rethrow;
    _logger.warning('A job failed: $message', e, s);
    if (context.mounted) await showDatabaseErrorSheet(context, e);
    return null;
  }
}

/// Opens a PDF, and asks for its password if it has one. Null if that did not work.
Future<OpenPdf?> openPdf(BuildContext context, ToolFile file) async {
  String? password;
  while (true) {
    try {
      return await runJob(
        context,
        'Opening…',
        (progress) async => PdfEngine.instance.open(
          await file.content(onProgress: progress),
          password: password,
        ),
      );
    } on PdfPasswordException catch (e) {
      if (!context.mounted) return null;
      password = null;
      await showTextInputSheet(
        context,
        title: e.isWrong ? 'Wrong password' : 'Password needed',
        hintText: 'Password of ${file.name}',
        submitButtonLabel: 'Open',
        isPasswordInput: true,
        textCapitalization: TextCapitalization.none,
        onSubmit: (value) async => password = value,
      );
      if (password == null || !context.mounted) return null;
    }
  }
}

/// A page that changes one PDF.
abstract class PdfToolPage extends StatefulWidget {
  const PdfToolPage({super.key, required this.file, required this.document});

  final ToolFile file;
  final OpenPdf document;

  PdfTool get tool;
}

abstract class PdfToolState<T extends PdfToolPage> extends State<T> {
  late final images = PageImages(widget.document);

  ToolFile get file => widget.file;

  OpenPdf get document => widget.document;

  int get pageCount => document.pages.length;

  @override
  void dispose() {
    images.close();
    super.dispose();
  }

  String get resultName => '${file.title}${widget.tool.mark}.pdf';

  /// Runs a tool that writes one PDF, and shows it.
  Future<void> make(
    String name,
    Map<String, Object?> arguments, {
    String message = 'Working…',
    String? resultName,
    bool canReplace = true,
    String? Function(File before, File after)? note,
  }) async {
    final target = File(newPdfPath(resultName ?? this.resultName));
    await target.parent.create(recursive: true);
    if (!mounted) return;
    final done = await runJob(context, message, (progress) async {
      await PdfEngine.instance.run<Object?>(name, {
        ...document.source,
        'out': target.path,
        ...arguments,
      }, onProgress: progress);
      if (widget.tool == PdfTool.watermark && name == 'stamp') {
        final tagged = File('${target.path}.tag.pdf');
        await PdfEngine.instance.run<Object?>('local.tag', {
          'path': target.path,
          'password': document.password,
          'out': tagged.path,
          'counts': [
            for (final stamp in (arguments['stamps'] as List).cast<Map>())
              ...(stamp['pages'] as List).cast<int>(),
          ],
        });
        await tagged.rename(target.path);
      }
      return true;
    });
    if (done == null || !mounted) return;
    await show(
      [ToolResult(target, resultName ?? this.resultName)],
      canReplace: canReplace,
      note: note?.call(document.file, target),
    );
  }

  Future<void> show(
    List<ToolResult> results, {
    bool canReplace = false,
    String? note,
  }) => showResults(
    context,
    results,
    original: file.stored,
    canReplace: canReplace,
    note: note,
    closesPage: true,
  );

  Widget grid({
    required Set<int> chosen,
    required void Function(int page) onTap,
  }) => Builder(
    builder: (context) => PageGrid(
      images: images,
      chosen: chosen,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + ToolInset.of(context)),
      onTap: onTap,
    ),
  );

  /// Lets the user choose one of the pages.
  Future<int?> pickPage() => showBottomSheetComponent<int>(
    context: context,
    builder: (context) => BottomSheetComponent(
      title: 'All pages',
      content: SizedBox(
        height: MediaQuery.sizeOf(context).height * .62,
        child: PageGrid(
          images: images,
          padding: const EdgeInsets.only(top: 4),
          onTap: (page) => Navigator.of(context).pop(page),
        ),
      ),
    ),
  );
}

/// How much of the lower end of a page is covered by the glass of a [ToolFrame].
class ToolInset extends InheritedWidget {
  const ToolInset({super.key, required this.bottom, required super.child});

  final double bottom;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ToolInset>()?.bottom ??
      MediaQuery.viewPaddingOf(context).bottom;

  @override
  bool updateShouldNotify(ToolInset oldWidget) => oldWidget.bottom != bottom;
}

/// How high the glass of the tool in front is, which messages stay above.
double _shownHeight = 0;

/// A short message above the glass of a tool.
void showToolMessage(BuildContext context, String message) => showToast(
  context,
  message,
  bottom: _shownHeight + MediaQuery.viewPaddingOf(context).bottom + 64,
);

/// The frame of all tools: what is worked on, and floating over it on glass its settings and one
/// button.
class ToolFrame extends StatefulWidget {
  const ToolFrame({
    super.key,
    required this.title,
    required this.body,
    this.settings,
    this.actionLabel,
    this.onAction,
    this.actions = const [],
    this.canPop = true,
  });

  final String title;
  final Widget body;
  final Widget? settings;
  final String? actionLabel;

  /// Null while there is nothing to do yet.
  final Future<void> Function()? onAction;
  final List<Widget> actions;

  /// Whether nothing would be lost by leaving.
  final bool canPop;

  @override
  State<ToolFrame> createState() => _ToolFrameState();
}

class _ToolFrameState extends State<ToolFrame> {
  final _panel = GlobalKey();
  double _height = 0;

  void _measure() {
    if (!mounted) return;
    final height =
        (_panel.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        0;
    _shownHeight = height;
    if ((height - _height).abs() > .5) setState(() => _height = height);
  }

  Future<void> _askToLeave() async {
    final leaves = await showBottomSheetComponent<bool>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: 'Leave without saving?',
        message: 'What you did here will be lost.',
        actions: [
          ButtonComponent(
            label: 'Leave',
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (leaves == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isTyping = MediaQuery.viewInsetsOf(context).bottom > 0;
    final below = isTyping ? 0.0 : MediaQuery.viewPaddingOf(context).bottom;
    final hasPanel =
        widget.settings != null || widget.actionLabel != null && !isTyping;
    final gap = below + 10;
    return PopScope(
      canPop: widget.canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_askToLeave());
      },
      child: Scaffold(
        backgroundColor: colors.backgroundBase,
        appBar: PlainBarComponent(title: widget.title, actions: widget.actions),
        body: PageGlow(
          strength: .7,
          child: Stack(
            children: [
              Positioned.fill(
                child: ToolInset(
                  bottom: hasPanel ? _height + gap : below,
                  child: widget.body,
                ),
              ),
              if (hasPanel)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: gap,
                  child: NotificationListener<SizeChangedLayoutNotification>(
                    onNotification: (_) {
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => _measure(),
                      );
                      return true;
                    },
                    child: SizeChangedLayoutNotifier(
                      child: KeyedSubtree(
                        key: _panel,
                        child: _glass(isTyping: isTyping),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(ToolFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  Widget _glass({required bool isTyping}) => GlassSurface(
    kind: GlassKind.panel,
    borderRadius: BorderRadius.circular(Radii.bottomSheet),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.settings case final settings?)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .44,
              ),
              child: SingleChildScrollView(child: settings),
            ),
          if (widget.actionLabel case final label? when !isTyping) ...[
            if (widget.settings != null) const SizedBox(height: 14),
            ButtonComponent(
              label: label,
              isDisabled: widget.onAction == null,
              shouldSurfaceExecutionStates: false,
              onTap: widget.onAction,
            ),
          ],
        ],
      ),
    ),
  );
}

/// One page at a time, with the way to the others over it.
class PagedCanvas extends StatelessWidget {
  const PagedCanvas({
    super.key,
    required this.images,
    required this.page,
    required this.onPage,
    required this.pickPage,
    this.foreground,
    this.onCanvasDown,
    this.onDown,
    this.onMove,
    this.onUp,
    this.onCancel,
    this.onTap,
  });

  final PageImages images;
  final int page;
  final void Function(int page) onPage;
  final Future<int?> Function() pickPage;
  final Widget Function(BuildContext context, Rect page)? foreground;
  final void Function(Offset place)? onDown;

  /// Optional raw viewport coordinates for handles outside the page edge.
  /// With this callback, onMove also receives viewport coordinates.
  final void Function(Offset point, Rect bounds)? onCanvasDown;
  final void Function(Offset place)? onMove;
  final VoidCallback? onUp;
  final VoidCallback? onCancel;
  final void Function(Offset place)? onTap;

  @override
  Widget build(BuildContext context) {
    final count = images.document.pages.length;
    final inset = ToolInset.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: PageCanvas(
            images: images,
            page: page,
            foreground: foreground,
            onCanvasDown: onCanvasDown,
            onDown: onDown,
            onMove: onMove,
            onUp: onUp,
            onCancel: onCancel,
            onTap: onTap,
            bottom: inset + (count > 1 ? 52 : 0),
            onSwipe: (by) {
              final next = page + by;
              if (next >= 0 && next < count) onPage(next);
            },
          ),
        ),
        if (count > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 12 + inset,
            child: Center(
              child: PagePager(
                page: page,
                count: count,
                onChanged: onPage,
                onAll: () async {
                  final chosen = await pickPage();
                  if (chosen != null) onPage(chosen);
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// A name for a setting, and the setting.
class SettingLine extends StatelessWidget {
  const SettingLine({
    super.key,
    required this.label,
    required this.child,
    this.isBelow = false,
  });

  final String label;
  final Widget child;
  final bool isBelow;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      label,
      style: TextStyles.body.copyWith(color: context.componentColors.textBase),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: isBelow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [name, const SizedBox(height: 8), child],
            )
          : Row(
              children: [
                Expanded(child: name),
                child,
              ],
            ),
    );
  }
}

/// A small word above a group of settings.
class SettingHeading extends StatelessWidget {
  const SettingHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 8),
    child: Text(
      text,
      style: TextStyles.miniBold.copyWith(
        color: context.componentColors.textLight,
      ),
    ),
  );
}

/// A value between two others, with what it means.
class SettingSlider extends StatelessWidget {
  const SettingSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.describe,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final void Function(double value) onChanged;
  final String Function(double value) describe;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: TextStyles.body.copyWith(color: colors.textBase),
          ),
        ),
        Expanded(
          child: GlassSlider(
            value: value,
            min: min,
            max: max,
            semanticFormatterCallback: describe,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 46,
          child: Text(
            describe(value),
            textAlign: TextAlign.end,
            style: TextStyles.mini.copyWith(color: colors.textLight),
          ),
        ),
      ],
    );
  }
}

/// The colours that tools draw with.
const toolColors = [
  Color(0xFF1C1C1E),
  Color(0xFFE5342B),
  Color(0xFFFF9500),
  Color(0xFFFFD60A),
  Color(0xFF28A745),
  Color(0xFF0A74FF),
  Color(0xFF8E44EC),
  Color(0xFFFFFFFF),
];

class ColorRow extends StatelessWidget {
  const ColorRow({
    super.key,
    required this.color,
    required this.onChanged,
    this.colors = toolColors,
  });

  final Color color;
  final List<Color> colors;
  final void Function(Color color) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (final option in colors)
        // As on the Appearance page, only smaller
        SizedBox(
          width: 38,
          height: 38,
          child: FittedBox(
            child: ColorSwatchButton(
              color: option,
              label: 'Colour',
              isSelected: option == color,
              onTap: () => onChanged(option),
            ),
          ),
        ),
    ],
  );
}

/// Draws [child] into a picture with a clear background, [width] pixels wide.
Future<File> savePicture(
  Size size,
  int width,
  void Function(Canvas canvas, Size size) paint,
) async {
  final recorder = ui.PictureRecorder();
  final scale = width / size.width;
  final canvas = Canvas(recorder)..scale(scale);
  paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, (size.height * scale).ceil());
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File(newPdfPath('picture.png'));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file;
}

/// Deletes what a tool needed for a moment.
void deleteLater(Iterable<File> files) {
  for (final file in files) {
    unawaited(deleteWorkingCopy(file));
  }
}
