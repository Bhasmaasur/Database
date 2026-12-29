import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

enum _Way { chosen, every, parts }

/// Makes several documents of one, or one of a few of its pages.
class SplitPage extends PdfToolPage {
  const SplitPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.split;

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends PdfToolState<SplitPage> {
  _Way _way = _Way.chosen;
  final _chosen = <int>{};

  /// Pages that a new document starts with.
  final _starts = <int>{};
  int _size = 1;

  List<List<int>> get _documents => switch (_way) {
    _Way.chosen => [if (_chosen.isNotEmpty) _chosen.toList()..sort()],
    _Way.every => [
      for (var from = 0; from < pageCount; from += _size)
        [for (var i = from; i < from + _size && i < pageCount; i++) i],
    ],
    _Way.parts => _parts,
  };

  List<List<int>> get _parts {
    final parts = <List<int>>[];
    for (var i = 0; i < pageCount; i++) {
      if (i == 0 || _starts.contains(i)) parts.add([]);
      parts.last.add(i);
    }
    return parts;
  }

  @override
  Widget build(BuildContext context) {
    final count = _documents.length;
    final canSplit = _way == _Way.chosen ? count > 0 : count > 1;
    return ToolFrame(
      title: 'Split',
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedComponent<_Way>(
            segments: const [
              (_Way.chosen, 'Some pages'),
              (_Way.every, 'Evenly'),
              (_Way.parts, 'At pages'),
            ],
            selected: _way,
            onChanged: (way) => setState(() => _way = way),
          ),
          const SizedBox(height: 12),
          if (_way == _Way.every && pageCount > 2)
            SettingSlider(
              label: 'Pages',
              value: _size.toDouble(),
              min: 1,
              max: (pageCount - 1).toDouble(),
              describe: (value) => '${value.round()}',
              onChanged: (value) => setState(() => _size = value.round()),
            )
          else
            Text(
              switch (_way) {
                _Way.chosen => 'Tap the pages for the new document',
                _Way.every => 'Every page becomes a document',
                _Way.parts => 'Tap every page that a new document starts with',
              },
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(
                color: context.componentColors.textLight,
              ),
            ),
        ],
      ),
      actionLabel: !canSplit
          ? 'Split'
          : _way == _Way.chosen
          ? 'Take out ${_chosen.length} ${_chosen.length == 1 ? 'page' : 'pages'}'
          : 'Make $count documents',
      onAction: canSplit ? _split : null,
      body: grid(
        chosen: switch (_way) {
          _Way.chosen => _chosen,
          _Way.every => {for (final part in _documents) part.first},
          _Way.parts => {0, ..._starts},
        },
        onTap: (page) => setState(() {
          switch (_way) {
            case _Way.chosen:
              _chosen.remove(page) || _chosen.add(page);
            case _Way.parts:
              if (page > 0) _starts.remove(page) || _starts.add(page);
            case _Way.every:
              break;
          }
        }),
      ),
    );
  }

  Future<void> _split() async {
    final documents = _documents;
    final results = await runJob(context, 'Splitting…', (progress) async {
      final results = <ToolResult>[];
      for (final (i, pages) in documents.indexed) {
        final range = pages.length == 1
            ? '${pages.first + 1}'
            : '${pages.first + 1}-${pages.last + 1}';
        final name = '${file.title} $range.pdf';
        final target = File(newPdfPath(name));
        await target.parent.create(recursive: true);
        await PdfEngine.instance.run<Object?>('assemble', {
          'sources': [document.source],
          'parts': [
            for (final page in pages) {'source': 0, 'page': page},
          ],
          'out': target.path,
        });
        results.add(ToolResult(target, name));
        progress(i + 1, documents.length);
      }
      return results;
    });
    if (results != null && mounted) await show(results);
  }
}
