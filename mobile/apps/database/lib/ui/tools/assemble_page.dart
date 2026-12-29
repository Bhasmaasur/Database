import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

class _Part {
  final ToolFile file;

  /// A picture that a PDF can hold
  final File? picture;
  final OpenPdf? document;
  final PageImages? images;
  int turns = 0;

  _Part.picture(this.file, File this.picture) : document = null, images = null;

  _Part.document(this.file, OpenPdf this.document)
    : picture = null,
      images = PageImages(document);

  void close() {
    images?.close();
    unawaited(document?.close());
    file.close();
  }
}

/// Makes one PDF of several documents and pictures.
class AssemblePage extends StatefulWidget {
  const AssemblePage({
    super.key,
    required this.files,
    required this.onlyImages,
  });

  final List<ToolFile> files;
  final bool onlyImages;

  @override
  State<AssemblePage> createState() => _AssemblePageState();
}

class _AssemblePageState extends State<AssemblePage> {
  final _parts = <_Part>[];
  bool _fillsPaper = false;
  double _margin = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _add(widget.files));
  }

  @override
  void dispose() {
    for (final part in _parts) {
      part.close();
    }
    super.dispose();
  }

  Future<void> _add(List<ToolFile> files) async {
    for (final file in files) {
      if (file.isPdf) {
        final document = await openPdf(context, file);
        if (document == null) {
          file.close();
        } else {
          _parts.add(_Part.document(file, document));
        }
      } else {
        final picture = await runJob(
          context,
          'Opening…',
          (progress) async => PdfEngine.instance.prepareImage(
            await file.content(onProgress: progress),
          ),
        );
        if (picture == null) {
          file.close();
        } else {
          _parts.add(_Part.picture(file, picture));
        }
      }
      if (!mounted) return;
      setState(() {});
    }
  }

  Future<void> _more() async {
    final files = await pickToolFiles(
      context,
      title: widget.onlyImages ? 'Add images' : 'Add files',
      kinds: widget.onlyImages ? imageKinds : {...pdfKinds, ...imageKinds},
      kindName: widget.onlyImages ? 'images' : 'PDF files or images',
      many: true,
    );
    if (mounted) await _add(files);
  }

  int get _pages =>
      _parts.fold(0, (sum, part) => sum + (part.document?.pages.length ?? 1));

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final hasPictures = _parts.any((part) => part.picture != null);
    return ToolFrame(
      title: widget.onlyImages ? 'Image to PDF' : 'Merge',
      actions: [
        RoundButtonComponent(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedPlusSign,
            strokeWidth: 2,
          ),
          tooltip: 'Add more',
          onTap: _more,
        ),
      ],
      settings: !hasPictures
          ? null
          : Column(
              children: [
                SegmentedComponent<bool>(
                  segments: const [(false, 'As the image'), (true, 'A4 paper')],
                  selected: _fillsPaper,
                  onChanged: (value) => setState(() => _fillsPaper = value),
                ),
                const SizedBox(height: 10),
                SettingSlider(
                  label: 'Margin',
                  value: _margin,
                  min: 0,
                  max: 60,
                  describe: (value) => '${value.round()}',
                  onChanged: (value) => setState(() => _margin = value),
                ),
              ],
            ),
      actionLabel: _pages < 2 ? 'Make PDF' : 'Make PDF with $_pages pages',
      onAction: _parts.isEmpty ? null : _save,
      body: Builder(
        builder: (context) => ReorderableListView.builder(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + ToolInset.of(context)),
          itemCount: _parts.length,
          buildDefaultDragHandles: false,
          proxyDecorator: (child, _, animation) => AnimatedBuilder(
            animation: animation,
            builder: (_, _) => Transform.scale(
              scale: 1 + .03 * animation.value,
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
          onReorderItem: (from, to) =>
              setState(() => _parts.insert(to, _parts.removeAt(from))),
          itemBuilder: (context, i) => Padding(
            key: ObjectKey(_parts[i]),
            padding: const EdgeInsets.only(bottom: 10),
            child: _row(_parts[i], i, colors),
          ),
        ),
      ),
    );
  }

  Widget _row(_Part part, int i, ColorTokens colors) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
    decoration: BoxDecoration(
      color: colors.fillLight,
      borderRadius: BorderRadius.circular(Radii.button),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 56,
          height: 72,
          child: Center(
            child: AnimatedRotation(
              turns: part.turns / 4,
              duration: const Duration(milliseconds: 260),
              child: switch (part) {
                _Part(:final images?) => AspectRatio(
                  aspectRatio:
                      part.document!.pages.first.width /
                      part.document!.pages.first.height,
                  child: PageSheet(
                    radius: 6,
                    child: PagePicture(images: images, page: 0),
                  ),
                ),
                _ => PageSheet(
                  radius: 6,
                  child: Image.file(
                    part.picture!,
                    cacheWidth: 240,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const SizedBox.square(dimension: 40),
                  ),
                ),
              },
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                part.file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.body.copyWith(color: colors.textBase),
              ),
              Text(switch (part.document?.pages.length) {
                null => 'Image',
                1 => '1 page',
                final count => '$count pages',
              }, style: TextStyles.mini.copyWith(color: colors.textLight)),
            ],
          ),
        ),
        for (final (tooltip, icon, action) in [
          (
            'Turn',
            HugeIcons.strokeRoundedRotateClockwise,
            () => setState(() => part.turns++),
          ),
          (
            'Remove',
            HugeIcons.strokeRoundedCancel01,
            () => setState(() {
              _parts.remove(part);
              part.close();
            }),
          ),
        ])
          IconButton(
            tooltip: tooltip,
            visualDensity: VisualDensity.compact,
            onPressed: action,
            icon: HugeIcon(
              icon: icon,
              size: 20,
              strokeWidth: 1.9,
              color: colors.textLight,
            ),
          ),
        ReorderableDragStartListener(
          index: i,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedMenu09,
              size: 20,
              strokeWidth: 1.9,
              color: colors.textLighter,
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _save() async {
    final first = _parts.first.file;
    final name = widget.onlyImages || _parts.length == 1
        ? '${first.title}.pdf'
        : '${first.title} merged.pdf';
    final target = File(newPdfPath(name));
    await target.parent.create(recursive: true);
    if (!mounted) return;
    final done = await runJob(context, 'Working…', (progress) async {
      await PdfEngine.instance.run<Object?>('assemble', {
        'out': target.path,
        'sources': [
          for (final part in _parts)
            part.document?.source ??
                {'path': part.picture!.path, 'isImage': true},
        ],
        'parts': [
          for (final (i, part) in _parts.indexed)
            for (
              var page = 0;
              page < (part.document?.pages.length ?? 1);
              page++
            )
              {'source': i, 'page': page, 'turn': part.turns % 4 * 90},
        ],
        if (_fillsPaper) 'paper': [a4.width, a4.height],
        'margin': _margin.roundToDouble(),
      }, onProgress: progress);
      return true;
    });
    if (done == null || !mounted) return;
    await showResults(
      context,
      [ToolResult(target, name)],
      original: first.stored,
      closesPage: true,
    );
  }
}
