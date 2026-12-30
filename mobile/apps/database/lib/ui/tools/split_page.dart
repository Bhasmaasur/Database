import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/page_grid.dart';
import 'package:database/ui/tools/split_plan.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

enum _Way { every, ranges, single, chosen, parts }

/// Makes several documents of one, or one of a few of its pages.
class SplitPage extends PdfToolPage {
  const SplitPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.split;

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends PdfToolState<SplitPage> {
  _Way _way = _Way.ranges;
  _Way _previous = _Way.ranges;
  final _chosen = <int>{};
  final _starts = <int>{};
  final _ranges = TextEditingController();
  late final _size = TextEditingController(text: pageCount >= 2 ? '2' : '1');
  bool _running = false;

  @override
  void dispose() {
    _ranges.dispose();
    _size.dispose();
    super.dispose();
  }

  SplitPlan? _plan() => switch (_way) {
    _Way.every => SplitPlan.every(pageCount, _size.text),
    _Way.single => SplitPlan.every(pageCount, '1'),
    _Way.ranges =>
      _ranges.text.trim().isEmpty
          ? null
          : SplitPlan.custom(pageCount, _ranges.text),
    _Way.chosen =>
      _chosen.isEmpty
          ? null
          : SplitPlan.custom(
              pageCount,
              (_chosen.toList()..sort()).map((p) => p + 1).join(','),
            ),
    _Way.parts => _starts.isEmpty ? null : SplitPlan.at(pageCount, _starts),
  };

  void _switch(_Way way) {
    FocusScope.of(context).unfocus();
    setState(() {
      _way = way;
      if (way != _Way.chosen && way != _Way.parts) _previous = way;
    });
  }

  Widget _modes(List<(_Way, String)> items) {
    final c = context.componentColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.fillLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final (way, label) in items)
              Expanded(
                child: Semantics(
                  selected: way == _way,
                  child: TextButton(
                    onPressed: () => _switch(way),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      backgroundColor: way == _way
                          ? c.primary
                          : Colors.transparent,
                      foregroundColor: way == _way ? c.onPrimary : c.textBase,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visual = _way == _Way.chosen || _way == _Way.parts;
    final custom = _way == _Way.ranges;
    SplitPlan? plan;
    String? error;
    try {
      plan = _plan();
    } on FormatException catch (e) {
      error = e.message;
    }
    final count = plan?.count ?? 0;
    final summary = switch (_way) {
      _Way.chosen =>
        count == 0
            ? 'Tap pages to extract into one PDF.'
            : '$count selected · 1 PDF',
      _Way.parts =>
        count == 0 ? 'Tap the first page of each new part.' : '$count PDFs',
      _Way.ranges when count == 0 =>
        'Separate ranges with commas. You can merge them at the end.',
      _Way.ranges when count > 1 =>
        '$count PDFs · ${plan!.selectedPages} pages · Merge available at the next step',
      _ =>
        count == 0
            ? ''
            : count == 1
            ? '1 PDF'
            : '$count PDFs',
    };
    return ToolFrame(
      title: 'Split PDF',
      settings: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pages in this PDF: $pageCount',
                  style: TextStyles.mini,
                ),
              ),
              TextButton(
                onPressed: () => _switch(visual ? _previous : _Way.chosen),
                child: Text(visual ? 'Enter ranges' : 'Pick visually'),
              ),
            ],
          ),
          _modes(
            visual
                ? const [(_Way.chosen, 'Some pages'), (_Way.parts, 'At pages')]
                : const [
                    (_Way.every, 'Every N pages'),
                    (_Way.ranges, 'Custom ranges'),
                    (_Way.single, 'Every page'),
                  ],
          ),
          if (custom || _way == _Way.every) ...[
            const SizedBox(height: 10),
            Semantics(
              label: custom ? 'Page ranges' : 'Pages per PDF',
              child: TextInputComponent(
                key: ValueKey(_way),
                controller: custom ? _ranges : _size,
                hintText: custom
                    ? 'Page ranges, e.g. 1-5, 7-8, 10'
                    : 'Pages per PDF',
                autocorrect: false,
                keyboardType: custom
                    ? TextInputType.text
                    : TextInputType.number,
                textInputAction: TextInputAction.done,
                shouldUnfocusOnClearOrSubmit: true,
                isClearable: true,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              error ?? summary,
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(
                color: error == null
                    ? context.componentColors.textLight
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
      actionLabel: _way == _Way.chosen ? 'Extract pages' : 'Split',
      onAction: plan == null ? null : () => _split(plan!),
      body: Builder(
        builder: (context) => PageGrid(
          images: images,
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + ToolInset.of(context)),
          isSelected: (page) => switch (_way) {
            _Way.chosen => _chosen.contains(page),
            _Way.parts => page == 0 || _starts.contains(page),
            _ => plan?.marked(page) ?? false,
          },
          onTap: (page) {
            FocusScope.of(context).unfocus();
            if (!visual || (_way == _Way.parts && page == 0)) return;
            final set = _way == _Way.parts ? _starts : _chosen;
            setState(() {
              if (!set.remove(page)) set.add(page);
            });
          },
        ),
      ),
    );
  }

  Future<void> _split(SplitPlan plan) async {
    if (_running) return;
    _running = true;
    final results = <ToolResult>[];
    bool handedOff = false;
    try {
      bool merge = _way == _Way.chosen;
      if (_way == _Way.ranges && plan.count > 1) {
        final choice = await showBottomSheetComponent<bool>(
          context: context,
          builder: (ctx) => BottomSheetComponent(
            title: 'Save selected ranges',
            message:
                'Keep each range separate or merge all ${plan.selectedPages} pages in the order you entered.',
            actions: [
              ButtonComponent(
                label: 'Save ${plan.count} separate PDFs',
                shouldSurfaceExecutionStates: false,
                onTap: () => Navigator.of(ctx).pop(false),
              ),
              ButtonComponent(
                label: 'Merge into one PDF',
                shouldSurfaceExecutionStates: false,
                onTap: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        merge = choice;
      }
      final done = await runJob(context, 'Splitting…', (progress) async {
        for (final pages in plan.outputs(merge: merge)) {
          if (!mounted) return false;
          final range = merge
              ? 'selection'
              : pages.first == pages.last
              ? '${pages.first + 1}'
              : '${pages.first + 1}-${pages.last + 1}';
          final name = '${file.title} $range.pdf';
          final target = File(newPdfPath(name));
          results.add(ToolResult(target, name));
          await target.parent.create(recursive: true);
          await PdfEngine.instance.run<Object?>('assemble', {
            'sources': [document.source],
            'parts': [
              for (final page in pages) {'source': 0, 'page': page},
            ],
            'out': target.path,
          });
          progress(results.length, merge ? 1 : plan.count);
        }
        return true;
      });
      if (done == true && mounted) {
        handedOff = true;
        await show(results);
      }
    } finally {
      _running = false;
      if (!handedOff) {
        for (final result in results) {
          await result.delete();
        }
      }
    }
  }
}
