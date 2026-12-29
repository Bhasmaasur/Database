import 'dart:io';
import 'dart:math' as math;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:flutter/services.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/settings/components/choice_mark.dart';
import 'package:database/ui/tools/page_canvas.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/read_pdf.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Makes a document smaller by making its pictures smaller.
class CompressPage extends PdfToolPage {
  const CompressPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.compress;

  @override
  State<CompressPage> createState() => _CompressPageState();
}

class _CompressPageState extends PdfToolState<CompressPage> {
  static const _levels = [
    ('Best quality', 'For printing', 2600, 82),
    ('Balanced', 'Good on every screen', 1700, 66),
    ('Smallest', 'For e-mail and forms with a size limit', 1100, 42),
  ];
  int _level = 1;

  static String _note(File before, File after) {
    final (was, now) = (before.lengthSync(), after.lengthSync());
    if (now >= was) return 'Could not get smaller';
    return '${((1 - now / was) * 100).round()}% smaller, was ${formatBytes(was)}';
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'Compress PDF',
    settings: MenuGroupComponent(
      backgroundColor: context.componentColors.fillDark,
      dividerPadding: const EdgeInsetsDirectional.only(start: 16),
      items: [
        for (final (i, (name, purpose, _, _)) in _levels.indexed)
          SettingsItem(
            title: name,
            subtitle: purpose,
            showChevron: false,
            trailing: ChoiceMark(isSelected: i == _level),
            onTap: () => setState(() => _level = i),
          ),
      ],
    ),
    actionLabel: 'Compress',
    onAction: () => make(
      'compress',
      {'longest': _levels[_level].$3, 'quality': _levels[_level].$4},
      message: 'Compressing…',
      note: _note,
    ),
    body: PagedPreview(state: this),
  );
}

/// The pages of the document, only to look at.
class PagedPreview extends StatefulWidget {
  const PagedPreview({super.key, required this.state, this.foreground});

  final PdfToolState state;
  final Widget Function(BuildContext context, int index, Rect page)? foreground;

  @override
  State<PagedPreview> createState() => _PagedPreviewState();
}

class _PagedPreviewState extends State<PagedPreview> {
  int _page = 0;

  @override
  Widget build(BuildContext context) => PagedCanvas(
    images: widget.state.images,
    page: _page,
    onPage: (page) => setState(() => _page = page),
    pickPage: widget.state.pickPage,
    foreground: widget.foreground == null
        ? null
        : (context, page) => widget.foreground!(context, _page, page),
  );
}

/// Turns pages into photos.
class ToImagesPage extends PdfToolPage {
  const ToImagesPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.pdfToImage;

  @override
  State<ToImagesPage> createState() => _ToImagesPageState();
}

class _ToImagesPageState extends PdfToolState<ToImagesPage> {
  String _format = 'jpg';
  int _dpi = 200;
  final _chosen = <int>{};

  @override
  void initState() {
    super.initState();
    _chosen.addAll([for (var i = 0; i < pageCount; i++) i]);
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'PDF to Image',
    settings: Column(
      children: [
        SegmentedComponent<String>(
          segments: const [('jpg', 'JPG'), ('png', 'PNG')],
          selected: _format,
          onChanged: (format) => setState(() => _format = format),
        ),
        const SizedBox(height: 10),
        SegmentedComponent<int>(
          segments: const [(110, 'Small'), (200, 'Sharp'), (320, 'For print')],
          selected: _dpi,
          onChanged: (dpi) => setState(() => _dpi = dpi),
        ),
      ],
    ),
    actionLabel: _chosen.length == 1
        ? 'Make 1 image'
        : 'Make ${_chosen.length} images',
    onAction: _chosen.isEmpty ? null : _run,
    body: ChosenPages(state: this, chosen: _chosen, onChanged: setState),
  );

  Future<void> _run() async {
    final results = await runImages(context, document, 'toImages', {
      'dpi': _dpi,
      'format': _format,
      'pages': _chosen.toList()..sort(),
    }, file.title);
    if (results != null && mounted) await show(results);
  }
}

/// Runs a tool that writes several pictures.
Future<List<ToolResult>?> runImages(
  BuildContext context,
  OpenPdf document,
  String tool,
  Map<String, Object?> arguments,
  String name,
) => runJob(context, 'Working…', (progress) async {
  final folder = p.dirname(newPdfPath(name));
  final paths = await PdfEngine.instance.run<List<Object?>>(tool, {
    ...document.source,
    'out': folder,
    'name': name,
    ...arguments,
  }, onProgress: progress);
  return [
    for (final path in paths.cast<String>())
      ToolResult(File(path), p.basename(path)),
  ];
});

/// The text of a document, to copy or to save.
class ToTextPage extends PdfToolPage {
  const ToTextPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.pdfToText;

  @override
  State<ToTextPage> createState() => _ToTextPageState();
}

class _ToTextPageState extends PdfToolState<ToTextPage> {
  int _skipped = 0;
  String? _text;
  bool _isRecognized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  Future<void> _read() async {
    if (!mounted) return;
    final result = await runJob(
      context,
      'Reading text and scans…',
      (progress) => readPdf(document, progress),
    );
    if (!mounted) return;
    if (result == null) return Navigator.of(context).pop();
    setState(() {
      _text = result.text.where((p) => p.isNotEmpty).join('\n\n');
      _isRecognized = result.layers.isNotEmpty;
      _skipped = result.skipped;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final text = _text;
    return ToolFrame(
      title: 'PDF to Text',
      actions: [
        if (text != null && text.isNotEmpty)
          RoundButtonComponent(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedCopy01,
              strokeWidth: 1.9,
            ),
            tooltip: 'Copy',
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) showShortToast(context, 'Copied');
            },
          ),
      ],
      actionLabel: text == null || text.isEmpty ? null : 'Save as text file',
      onAction: text == null || text.isEmpty ? null : _save,
      body: text == null
          ? const SizedBox.expand()
          : text.isEmpty
          ? Center(
              child: Text(
                'No text was found',
                style: TextStyles.body.copyWith(color: colors.textLight),
              ),
            )
          : SelectionArea(
              child: Builder(
                builder: (context) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    20 + ToolInset.of(context),
                  ),
                  children: [
                    if (_isRecognized || _skipped > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          _skipped > 0
                              ? 'OCR was inconclusive on $_skipped pages. Check the text.'
                              : 'Recognized on device. Check numbers and names.',
                          style: TextStyles.mini.copyWith(
                            color: colors.textLight,
                          ),
                        ),
                      ),
                    Text(
                      text,
                      style: TextStyles.body.copyWith(
                        color: colors.textBase,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Future<void> _save() async {
    final name = '${file.title}.txt';
    final target = File(newPdfPath(name));
    await target.parent.create(recursive: true);
    await target.writeAsString(_text!);
    if (mounted) await show([ToolResult(target, name)]);
  }
}

/// Writes a number on every page.
class NumbersPage extends PdfToolPage {
  const NumbersPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.pageNumbers;

  @override
  State<NumbersPage> createState() => _NumbersPageState();
}

class _NumbersPageState extends PdfToolState<NumbersPage> {
  static const _margin = 26.0;

  String _pattern = '{n}';
  int _across = 0;
  int _down = 1;
  double _size = 12;
  int _first = 1;
  bool _skipsFirst = false;
  Color _color = toolColors.first;

  String _textOf(int page) {
    final index = _skipsFirst ? page - 1 : page;
    final last = _first + pageCount - (_skipsFirst ? 2 : 1);
    return _pattern
        .replaceAll('{n}', '${_first + index}')
        .replaceAll('{total}', '$last');
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'Page Numbers',
    settings: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedComponent<String>(
          segments: const [
            ('{n}', '1'),
            ('{n} / {total}', '1 / 9'),
            ('Page {n}', 'Page 1'),
            ('Page {n} of {total}', '1 of 9'),
          ],
          selected: _pattern,
          onChanged: (pattern) => setState(() => _pattern = pattern),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SegmentedComponent<int>(
                segments: const [(-1, 'Top'), (1, 'Bottom')],
                selected: _down,
                onChanged: (down) => setState(() => _down = down),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SegmentedComponent<int>(
                segments: const [(-1, 'Left'), (0, 'Mid'), (1, 'Right')],
                selected: _across,
                onChanged: (across) => setState(() => _across = across),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ColorRow(
          color: _color,
          onChanged: (color) => setState(() => _color = color),
        ),
        const SizedBox(height: 8),
        SettingSlider(
          label: 'Size',
          value: _size,
          min: 8,
          max: 30,
          describe: (value) => '${value.round()}',
          onChanged: (value) => setState(() => _size = value),
        ),
        const SizedBox(height: 4),
        SettingLine(
          label: 'First number',
          child: _Stepper(
            value: _first,
            onChanged: (value) => setState(() => _first = value),
          ),
        ),
        if (pageCount > 1)
          SettingLine(
            label: 'Not on the first page',
            child: GlassSwitch(
              value: _skipsFirst,
              onChanged: (value) => setState(() => _skipsFirst = value),
            ),
          ),
      ],
    ),
    actionLabel: 'Add numbers',
    onAction: () => make('number', {
      'pattern': _pattern,
      'first': _first,
      'size': _size.roundToDouble(),
      'margin': _margin,
      'color': _color.toARGB32(),
      'across': _across,
      'down': _down,
      if (_skipsFirst) 'pages': [for (var i = 1; i < pageCount; i++) i],
    }),
    body: PagedPreview(
      state: this,
      foreground: (context, index, page) {
        if (_skipsFirst && index == 0) return const SizedBox();
        final scale = page.width / document.pages[index].width;
        return Positioned.fromRect(
          rect: page,
          child: IgnorePointer(
            child: Padding(
              padding: EdgeInsets.all(_margin * scale),
              child: Align(
                alignment: Alignment(_across.toDouble(), _down.toDouble()),
                child: Text(
                  _textOf(index),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: 'Arial',
                    fontSize: _size * scale,
                    height: 1,
                    color: _color,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged});

  final int value;
  final void Function(int value) onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    Widget button(String tooltip, List<List<dynamic>> icon, int to) =>
        IconButton(
          tooltip: tooltip,
          onPressed: to < 0 ? null : () => onChanged(to),
          icon: HugeIcon(
            icon: icon,
            size: 18,
            strokeWidth: 2.2,
            color: to < 0 ? colors.textLightest : colors.textBase,
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fillDark,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button('Less', HugeIcons.strokeRoundedMinusSign, value - 1),
          SizedBox(
            width: 30,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyles.bodyBold.copyWith(color: colors.textBase),
            ),
          ),
          button('More', HugeIcons.strokeRoundedPlusSign, value + 1),
        ],
      ),
    );
  }
}

/// Gives a document a password.
class ProtectPage extends PdfToolPage {
  const ProtectPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.protect;

  @override
  State<ProtectPage> createState() => _ProtectPageState();
}

class _ProtectPageState extends PdfToolState<ProtectPage> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _canPrint = true;
  bool _canCopy = true;
  bool _canEdit = false;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  bool get _isDifferent =>
      _password.text.isNotEmpty &&
      _again.text.isNotEmpty &&
      _again.text != _password.text;

  /// As the PDF standard counts them. The other bits are always set.
  int get _permissions {
    var bits = -3904;
    if (_canPrint) bits |= 4 | 2048;
    if (_canCopy) bits |= 16;
    if (_canEdit) bits |= 8 | 32 | 256 | 1024;
    return bits | 512;
  }

  @override
  Widget build(BuildContext context) {
    final isReady = _password.text.isNotEmpty && _password.text == _again.text;
    return ToolFrame(
      title: 'Password Protect',
      actionLabel: 'Protect',
      onAction: isReady ? _protect : null,
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + ToolInset.of(context)),
          children: [
            const Center(
              child: SymbolComponent(icon: HugeIcons.strokeRoundedSquareLock01),
            ),
            const SizedBox(height: 14),
            Text(
              'The PDF can only be opened with this password. Nobody can bring it back if you '
              'forget it.',
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(
                color: context.componentColors.textLight,
              ),
            ),
            const SizedBox(height: 22),
            TextInputComponent(
              controller: _password,
              hintText: 'Password',
              isPasswordInput: true,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextInputComponent(
              controller: _again,
              hintText: 'The same password again',
              isPasswordInput: true,
              message: _isDifferent ? 'The passwords are different' : null,
              messageType: _isDifferent
                  ? TextInputComponentMessageType.error
                  : TextInputComponentMessageType.helper,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 22),
            MenuGroupComponent(
              dividerPadding: const EdgeInsetsDirectional.only(start: 16),
              items: [
                for (final (label, value, set) in [
                  ('Can be printed', _canPrint, (bool on) => _canPrint = on),
                  ('Text can be copied', _canCopy, (bool on) => _canCopy = on),
                  ('Can be changed', _canEdit, (bool on) => _canEdit = on),
                ])
                  SettingsItem(
                    title: label,
                    showChevron: false,
                    trailing: GlassSwitch(
                      value: value,
                      onChanged: (on) => setState(() => set(on)),
                    ),
                    onTap: () => setState(() => set(!value)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _protect() {
    FocusScope.of(context).unfocus();
    // Whoever knows only the first password is bound to what it allows.
    final random = math.Random.secure();
    final owner = [
      for (var i = 0; i < 24; i++) random.nextInt(36).toRadixString(36),
    ].join();
    return make('protect', {
      'userPassword': _password.text,
      'ownerPassword': owner,
      'permissions': _permissions,
    });
  }
}

/// All pages, with a way to choose all or none of them.
class ChosenPages extends StatelessWidget {
  const ChosenPages({
    super.key,
    required this.state,
    required this.chosen,
    required this.onChanged,
  });

  final PdfToolState state;
  final Set<int> chosen;
  final void Function(VoidCallback change) onChanged;

  @override
  Widget build(BuildContext context) {
    final count = state.pageCount;
    if (count == 1) {
      return PageCanvas(images: state.images, page: 0);
    }
    final isAll = chosen.length == count;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${chosen.length} of $count pages',
                  style: TextStyles.body.copyWith(
                    color: context.componentColors.textLight,
                  ),
                ),
              ),
              GlassTextButton(
                label: isAll ? 'None' : 'All',
                onTap: () => onChanged(() {
                  isAll
                      ? chosen.clear()
                      : chosen.addAll([for (var i = 0; i < count; i++) i]);
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.grid(
            chosen: chosen,
            onTap: (page) =>
                onChanged(() => chosen.remove(page) || chosen.add(page)),
          ),
        ),
      ],
    );
  }
}
