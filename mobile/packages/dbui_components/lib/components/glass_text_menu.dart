import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Cut, Copy, Paste and so on, on glass above what is marked in a text field.
class GlassTextMenu extends StatelessWidget {
  const GlassTextMenu({super.key, required this.state});

  final EditableTextState state;

  @override
  Widget build(BuildContext context) => _GlassMenu(
    items: state.contextMenuButtonItems,
    anchors: state.contextMenuAnchors,
  );
}

/// The same for text that can be marked but not changed.
class GlassSelectionMenu extends StatelessWidget {
  const GlassSelectionMenu({super.key, required this.state});

  final SelectableRegionState state;

  @override
  Widget build(BuildContext context) => _GlassMenu(
    items: state.contextMenuButtonItems,
    anchors: state.contextMenuAnchors,
  );
}

class _GlassMenu extends StatelessWidget {
  const _GlassMenu({required this.items, required this.anchors});

  final List<ContextMenuButtonItem> items;
  final TextSelectionToolbarAnchors anchors;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = context.componentColors;
    final top = MediaQuery.paddingOf(context).top + 8;
    const height = 46.0;
    const gap = 10.0;
    final above = anchors.primaryAnchor;
    final below = anchors.secondaryAnchor ?? above;
    final offset = Offset(8, top);
    return Padding(
      padding: EdgeInsets.fromLTRB(8, top, 8, 8),
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: above - offset - const Offset(0, gap),
          // Below the drops that move the ends
          anchorBelow: below - offset + const Offset(0, gap + 20),
          fitsAbove: above.dy - top - gap >= height,
        ),
        child: GlassSurface(
          kind: GlassKind.panel,
          // The menu lies above the page, where text has no style around it.
          child: Material(
            type: MaterialType.transparency,
            child: SizedBox(
              height: height,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in items)
                      Semantics(
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: item.onPressed,
                          child: Container(
                            height: height,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            child: Text(
                              AdaptiveTextSelectionToolbar.getButtonLabel(
                                context,
                                item,
                              ),
                              style: TextStyles.body.copyWith(
                                fontSize: 15,
                                color: colors.textBase,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
