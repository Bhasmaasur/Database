import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/services/built_in_models.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/tools/erase_selection.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

class ErasePage extends PdfToolPage {
  const ErasePage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.erase;

  @override
  State<ErasePage> createState() => _EraseState();
}

class _EraseState extends PdfToolState<ErasePage> {
  int _page = 0;
  bool _auto = true, _running = false;
  bool _miss = false, _banners = true, _allLinks = true;
  bool _linksOnly = false;
  String _bannerPages = '', _protectedPages = '';
  final _boxes = EraseSelection();
  List<EraseRegion> get _regions => _boxes.regions;
  OpenPdf? _after;
  PageImages? _processed;
  bool _original = false;
  int _changed = 0, _links = 0, _marks = 0, _visual = 0;
  String get _details => [
    if (_links > 0)
      '$_links clickable ${_links == 1 ? "link" : "links"} removed',
    if (_marks > 0) '$_marks ${_marks == 1 ? "overlay" : "overlays"} removed',
    if (_visual > 0)
      '$_visual ${_visual == 1 ? "page image" : "page images"} edited',
    if (_bannerPages.isNotEmpty) 'Banner cleared on $_bannerPages',
    if (_protectedPages.isNotEmpty)
      'Some marks kept to protect text on pages $_protectedPages',
  ].join(' · ');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_preview());
    });
  }

  Future<void> _release({bool delete = true}) async {
    final copy = _after;
    _processed?.close();
    _processed = null;
    _after = null;
    if (copy != null) {
      try {
        await copy.close();
      } finally {
        if (delete) await deleteWorkingCopy(copy.file);
      }
    }
  }

  @override
  void dispose() {
    unawaited(_release());
    super.dispose();
  }

  Future<void> _preview() async {
    if (_running || _after != null) return;
    _running = true;
    final restoring = !_linksOnly &&
        _regions.any((r) => r.mode == EraseRegion.restore);
    final target = File(newPdfPath('cleaned.pdf'));
    final report = File('${target.path}.txt');
    final status = File('${target.path}.progress');
    PhoneFiles.instance.keepAwake(true);
    try {
      final result = await runJob(
        context,
        _linksOnly
            ? 'Checking links…'
            : restoring
            ? 'Restoring selected areas offline…'
            : _auto
            ? 'Finding repeated stamps and links…'
            : 'Cleaning selected areas…',
        (progress) async {
          await target.parent.create(recursive: true);
          int last = -1;
          bool reading = false;
          final ticker = Timer.periodic(const Duration(milliseconds: 450), (
            t,
          ) async {
            if (reading) return;
            reading = true;
            try {
              final percent = int.tryParse(await status.readAsString());
              if (t.isActive &&
                  mounted &&
                  percent != null &&
                  percent > last &&
                  percent < 100) {
                last = percent;
                progress(percent, 100);
              }
            } on FileSystemException {
              // First status has not arrived yet.
            } finally {
              reading = false;
            }
          });
          try {
            await PdfEngine.instance.run<Object?>('local.erase', {
              'status': status.path,
              if (_linksOnly || _auto)
                'cleanupModel': await BuiltInModels.cleanupPath(),
              if (restoring || (_auto && !_linksOnly))
                'restoreModel': await BuiltInModels.restorePath(),
              ...document.source,
              'regions': [
                if (!_linksOnly)
                  for (final r in _regions) r.wire,
              ],
              'linksOnly': _linksOnly,
              'auto': _auto && !_linksOnly,
              'banners': _banners,
              'allLinks': _allLinks,
              'out': target.path,
              'report': report.path,
            });
          } finally {
            ticker.cancel();
          }
          final counts = await report.readAsLines();
          final n = int.parse(counts.first);
          _protectedPages = counts.length > 6 ? counts[6].trim() : '';
          if (n == 0) return (0, 0, null as OpenPdf?);
          _links = int.parse(counts[2]);
          _marks = int.parse(counts[3]);
          _visual = int.parse(counts[4]);
          _bannerPages = counts.length > 5 ? counts[5].trim() : '';
          final copy = await PdfEngine.instance.open(
            target,
            password: document.password,
          );
          if (copy.pages.length != pageCount) {
            await copy.close();
            throw const PdfProblem(
              'The cleaned copy is incomplete. Your original is unchanged.',
            );
          }
          progress(100, 100);
          return (n, int.parse(counts[1]), copy);
        },
      );
      if (result == null) return;
      final copy = result.$3;
      if (!mounted) {
        await copy?.close();
        return;
      }
      if (copy == null) {
        setState(() {
          _miss = true;
          if (!_linksOnly) _auto = false;
        });
        return;
      }
      setState(() {
        _after = copy;
        _processed = PageImages(copy);
        _original = false;
        _miss = false;
        _changed = result.$1;
        if (_linksOnly || _regions.isEmpty) _changePage(result.$2);
      });
    } finally {
      _running = false;
      PhoneFiles.instance.keepAwake(false);
      await deleteWorkingCopy(status);
      await deleteWorkingCopy(report);
      if (_after?.file.path != target.path) await deleteWorkingCopy(target);
    }
  }

  void _adjust() {
    setState(() {
      unawaited(_release());
      _original = false;
    });
  }

  Future<void> _save() async {
    final copy = _after;
    if (copy == null) return;
    final result = ToolResult(copy.file, '${file.title} cleaned.pdf');
    final closing = _release(delete: false);
    setState(() {
      _original = false;
    });
    await closing;
    if (!mounted) return result.delete();
    await show(
      [result],
      note:
          '$_changed ${_changed == 1 ? "page" : "pages"} updated · Original kept',
    );
  }

  void _changePage(int p) {
    _page = p;
    _boxes.changePage(p);
  }

  void _rotate(double degrees) =>
      setState(() => _boxes.rotate(degrees, document.pages[_page]));

  String _degrees(double angle) =>
      angle.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  Future<void> _enterAngle() async {
    double? parse(String s) =>
        double.tryParse(s.replaceAll(',', '.').replaceAll('−', '-').trim());
    await showTextInputSheet(
      context,
      title: 'Rotation in degrees',
      hintText: 'Clockwise, e.g. 12.5 or -45',
      initialValue: _degrees(_boxes.active!.angle),
      selectInitialValue: true,
      keyboardType: const TextInputType.numberWithOptions(
        signed: true,
        decimal: true,
      ),
      submitButtonLabel: 'Apply',
      validator: (s) =>
          parse(s)?.isFinite == true ? null : 'Enter an angle in degrees',
      onSubmit: (s) async {
        if (mounted) _rotate(parse(s)!);
      },
    );
  }

  Widget _angleControls(EraseRegion box) {
    Widget button(String label, List<List<dynamic>> icon, VoidCallback press) =>
        IconButton(
          tooltip: label,
          icon: HugeIcon(
            icon: icon,
            size: 20,
            color: context.componentColors.textBase,
          ),
          onPressed: press,
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        button(
          'Rotate left 1°',
          HugeIcons.strokeRoundedMinusSign,
          () => _rotate(box.angle - 1),
        ),
        Flexible(
          child: TextButton(
            onPressed: _enterAngle,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${_degrees(box.angle)}°'),
            ),
          ),
        ),
        button(
          'Rotate right 1°',
          HugeIcons.strokeRoundedPlusSign,
          () => _rotate(box.angle + 1),
        ),
        button(
          'Reset rotation',
          HugeIcons.strokeRoundedRefresh,
          () => _rotate(0),
        ),
        button(
          'Delete box',
          HugeIcons.strokeRoundedDelete02,
          () => setState(_boxes.remove),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _after != null;
    final readOnly = preview || _linksOnly;
    final c = context.componentColors;
    Widget hint(String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyles.mini.copyWith(color: c.textLight),
    );
    return ToolFrame(
      title: 'AI eraser',
      canPop: _regions.isEmpty,
      actions: [
        if (preview)
          TextButton(onPressed: _adjust, child: const Text('Adjust'))
        else if (!_linksOnly)
          RoundButtonComponent(
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowTurnBackward,
              strokeWidth: 2,
              color: !_boxes.canUndo ? c.textLightest : null,
            ),
            tooltip: 'Undo box edit',
            onTap: _boxes.canUndo ? () => setState(_boxes.undo) : null,
          ),
      ],
      settings: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (preview) ...[
            SegmentedComponent<bool>(
              segments: const [(true, 'Original'), (false, 'Cleaned')],
              selected: _original,
              onChanged: (v) => setState(() => _original = v),
            ),
            const SizedBox(height: 9),
            hint(
              [
                _details,
                if (_links > 0)
                  _allLinks
                      ? 'This includes page navigation. Tap Adjust to keep internal links.'
                      : 'Internal links kept.',
                if (_visual > 0) 'Review edited images before saving.',
              ].join(' '),
            ),
          ] else ...[
            SegmentedComponent<bool>(
              segments: const [(false, 'Full cleanup'), (true, 'Links only')],
              selected: _linksOnly,
              onChanged: (v) => setState(() {
                _linksOnly = v;
                _miss = false;
              }),
            ),
            const SizedBox(height: 8),
            SegmentedComponent<bool>(
              segments: const [
                (false, 'Promotional links'),
                (true, 'All links'),
              ],
              selected: _allLinks,
              onChanged: (v) => setState(() {
                _allLinks = v;
                _miss = false;
              }),
            ),
            const SizedBox(height: 10),
            if (_linksOnly)
              hint(
                _miss
                    ? 'No matching links found.'
                    : _allLinks
                    ? 'Removes every clickable link, including page navigation.'
                    : 'Removes detected channel invitations and their image banners. Keeps internal page links. Printed URLs may remain.',
              ),
            if (!_linksOnly) ...[
              SegmentedComponent<int>(
                segments: const [
                  (2, 'Erase'),
                  (EraseRegion.restore, 'Restore'),
                  (0, 'Colour'),
                  (1, 'Faint'),
                ],
                selected: _boxes.mode,
                onChanged: (v) => setState(() {
                  _boxes.setMode(v);
                  if (v == EraseRegion.restore) _auto = false;
                }),
              ),
              const SizedBox(height: 6),
              if (_boxes.active case final box?)
                _angleControls(box)
              else
                SizedBox(
                  height: 48,
                  child: Center(
                    child: hint(
                      _miss && _protectedPages.isNotEmpty
                          ? 'Kept text on pages $_protectedPages. Select a smaller area.'
                          : _miss
                          ? 'No match found. Draw a box over the remaining mark.'
                          : 'Draw a box to select an area. Pinch to zoom.',
                    ),
                  ),
                ),
              hint(
                _boxes.active != null
                    ? 'Drag inside to move, corners to resize or the circle to rotate. Tap degrees for an exact angle.'
                    : switch (_boxes.mode) {
                        EraseRegion.restore =>
                          'Draw a tight box over a pale mark. Check restored text and artwork before saving.',
                        0 => 'Colour targets pale coloured ink on white paper.',
                        1 => 'Faint lightens grey ink and may lighten photos.',
                        _ =>
                          'Box a mark or one margin label tightly. Erase hides it visually. Avoid using it for private information.',
                      },
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'AI scan',
                      style: TextStyles.mini.copyWith(color: c.textBase),
                    ),
                  ),
                  GlassSwitch(
                    value: _auto,
                    onChanged: (v) => setState(() => _auto = v),
                  ),
                  if (pageCount > 1) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'Repeat box',
                        style: TextStyles.mini.copyWith(color: c.textBase),
                      ),
                    ),
                    GlassSwitch(
                      value: _boxes.repeat,
                      onChanged: (v) => setState(() => _boxes.setRepeat(v)),
                    ),
                  ],
                ],
              ),
              if (_boxes.repeat)
                hint('Repeat on all pages. Selected margin text must match.'),
              if (_auto)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Clear ad banners and strips',
                        style: TextStyles.mini.copyWith(color: c.textBase),
                      ),
                    ),
                    GlassSwitch(
                      value: _banners,
                      onChanged: (v) => setState(() => _banners = v),
                    ),
                  ],
                ),
            ],
          ],
        ],
      ),
      actionLabel: preview
          ? 'Save cleaned copy'
          : _linksOnly
          ? (_allLinks ? 'Remove all links' : 'Remove promotional links')
          : _regions.isEmpty
          ? (_boxes.mode == EraseRegion.restore && !_auto
                ? 'Draw a box to restore'
                : 'Scan automatically')
          : 'Preview ${_regions.length} ${_regions.length == 1 ? "box" : "boxes"}',
      onAction: preview
          ? _save
          : () async {
              if (!_linksOnly && _regions.isEmpty) {
                if (_boxes.mode == EraseRegion.restore && !_auto) {
                  setState(() => _miss = true);
                  return;
                }
                setState(() => _auto = true);
              }
              await _preview();
            },
      body: PagedCanvas(
        images: preview && !_original ? _processed! : images,
        page: _page,
        onPage: (p) => setState(() => _changePage(p)),
        pickPage: pickPage,
        onCanvasDown: readOnly
            ? null
            : (p, sheet) => setState(() => _boxes.down(p, sheet)),
        onMove: readOnly ? null : (p) => setState(() => _boxes.move(p)),
        onUp: readOnly
            ? null
            : () => setState(() {
                _boxes.finish();
                _miss = false;
              }),
        onCancel: readOnly ? null : () => setState(_boxes.cancel),
        foreground: readOnly
            ? null
            : (ctx, sheet) => IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: ErasePainter(sheet, _boxes, _page),
                ),
              ),
      ),
    );
  }
}
