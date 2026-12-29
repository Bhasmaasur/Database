import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/ui/tools/page_grid.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Pages can be dragged to another place, turned, copied and deleted.
class OrganisePage extends PdfToolPage {
  const OrganisePage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.organise;

  @override
  State<OrganisePage> createState() => _OrganisePageState();
}

class _Page {
  final int source;
  int turns;

  _Page(this.source, [this.turns = 0]);

  _Page copy() => _Page(source, turns);
}

class _OrganisePageState extends PdfToolState<OrganisePage> {
  late List<_Page> _pages = [for (var i = 0; i < pageCount; i++) _Page(i)];
  final _chosen = <_Page>{};
  final _before = <List<_Page>>[];

  /// The page that is being dragged.
  _Page? _dragged;

  bool get _isChanged => _before.isNotEmpty;

  void _change(void Function() change) => setState(() {
    _before.add([for (final page in _pages) page.copy()]);
    change();
  });

  void _undo() => setState(() {
    _pages = _before.removeLast();
    _chosen.clear();
  });

  void _turn() => _change(() {
    for (final page in _chosen) {
      page.turns++;
    }
  });

  void _copy() => _change(() {
    _pages = [
      for (final page in _pages) ...[
        page,
        if (_chosen.contains(page)) page.copy(),
      ],
    ];
  });

  void _delete() {
    if (_chosen.length == _pages.length) {
      showToolMessage(context, 'A document needs at least one page');
      return;
    }
    _change(() {
      _pages.removeWhere(_chosen.contains);
      _chosen.clear();
    });
  }

  void _move(_Page page, int to) {
    final from = _pages.indexOf(page);
    if (from == to) return;
    setState(() {
      _pages
        ..removeAt(from)
        ..insert(to, page);
    });
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'Pages',
    canPop: !_isChanged,
    actions: [
      RoundButtonComponent(
        icon: HugeIcon(
          icon: HugeIcons.strokeRoundedArrowTurnBackward,
          strokeWidth: 2,
          color: _isChanged ? null : context.componentColors.textLightest,
        ),
        tooltip: 'Undo',
        onTap: _isChanged ? _undo : null,
      ),
    ],
    settings: _chosen.isEmpty
        ? Text(
            'Tap pages to turn, copy or delete them. Hold one to drag it to another place.',
            textAlign: TextAlign.center,
            style: TextStyles.mini.copyWith(
              color: context.componentColors.textLight,
            ),
          )
        : Row(
            children: [
              for (final (icon, label, action, isRed) in [
                (HugeIcons.strokeRoundedRotateClockwise, 'Turn', _turn, false),
                (HugeIcons.strokeRoundedCopy01, 'Copy', _copy, false),
                (HugeIcons.strokeRoundedDelete02, 'Delete', _delete, true),
              ])
                Expanded(
                  child: ToolButton(
                    icon: icon,
                    label: label,
                    isRed: isRed,
                    onTap: action,
                  ),
                ),
            ],
          ),
    actionLabel: 'Done',
    onAction: _isChanged ? _save : null,
    body: Builder(
      builder: (context) => GridView.builder(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + ToolInset.of(context)),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisExtent: 172,
          crossAxisSpacing: 14,
          mainAxisSpacing: 10,
        ),
        itemCount: _pages.length,
        itemBuilder: (context, i) => _tile(_pages[i], i),
      ),
    ),
  );

  Widget _tile(_Page page, int i) {
    final tile = PageTile(
      images: images,
      page: page.source,
      number: i + 1,
      turns: page.turns,
      isChosen: _chosen.contains(page),
      onTap: () => setState(() => _chosen.remove(page) || _chosen.add(page)),
    );
    return DragTarget<_Page>(
      key: ObjectKey(page),
      onWillAcceptWithDetails: (details) {
        _move(details.data, i);
        return true;
      },
      builder: (context, _, _) => LongPressDraggable<_Page>(
        data: page,
        onDragStarted: () {
          _before.add([for (final page in _pages) page.copy()]);
          setState(() => _dragged = page);
        },
        onDragEnd: (_) => setState(() => _dragged = null),
        feedback: SizedBox(
          width: 110,
          height: 150,
          child: Center(
            child: AspectRatio(
              aspectRatio:
                  document.pages[page.source].width /
                  document.pages[page.source].height,
              child: PageSheet(
                isMarked: true,
                child: PagePicture(images: images, page: page.source),
              ),
            ),
          ),
        ),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 120),
          opacity: _dragged == page ? .25 : 1,
          child: tile,
        ),
      ),
    );
  }

  Future<void> _save() {
    // The same page twice cannot be arranged within one document.
    final isCopied =
        {for (final page in _pages) page.source}.length != _pages.length;
    if (!isCopied) {
      return make('arrange', {
        'pages': [for (final page in _pages) page.source],
        'turns': [for (final page in _pages) page.turns % 4 * 90],
      });
    }
    return make('assemble', {
      'sources': [document.source],
      'parts': [
        for (final page in _pages)
          {'source': 0, 'page': page.source, 'turn': page.turns % 4 * 90},
      ],
    });
  }
}

/// A symbol with its name below.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isRed = false,
    this.isChosen = false,
  });

  final List<List<dynamic>> icon;
  final String label;
  final VoidCallback? onTap;
  final bool isRed;
  final bool isChosen;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final color = onTap == null
        ? colors.textLightest
        : isRed
        ? colors.warning
        : isChosen
        ? colors.primary
        : colors.textBase;
    return Semantics(
      button: true,
      selected: isChosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: isChosen ? .12 : 0),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HugeIcon(icon: icon, color: color, size: 24, strokeWidth: 1.8),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                style: TextStyles.tiny.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
