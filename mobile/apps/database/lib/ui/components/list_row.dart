import 'package:dbui_components/dbui_components.dart';
import 'package:material_ui/material_ui.dart';

/// Whether a row is the first or the last of the card that it is in.
typedef RowPlace = ({bool isFirst, bool isLast});

/// A row of a list: a picture, a name and a few details. All rows of a list are on one card.
class ListRow extends StatefulWidget {
  const ListRow({
    super.key,
    required this.leading,
    required this.title,
    this.details,
    this.trailing,
    required this.place,
    required this.isSelecting,
    required this.isSelected,
    required this.onTap,
    this.onLongPress,
  });

  final Widget leading;
  final String title;
  final Widget? details;
  final Widget? trailing;
  final RowPlace place;

  /// Whether something in the list is selected, and whether this is.
  final bool isSelecting;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static const corner = Radius.circular(Radii.button);

  /// Behind all rows.
  static BoxDecoration card(ColorTokens colors) => BoxDecoration(
    color: colors.fillLight,
    borderRadius: const BorderRadius.all(corner),
  );

  @override
  State<ListRow> createState() => _ListRowState();
}

class _ListRowState extends State<ListRow> {
  bool _isPressed = false;

  void _press(bool value) => setState(() => _isPressed = value);

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final place = widget.place;
    return Semantics(
      button: true,
      selected: widget.isSelected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: _isPressed
                ? colors.fillDark
                : widget.isSelected
                ? colors.primary.withValues(alpha: .1)
                : colors.fillDark.withValues(alpha: 0),
            borderRadius: BorderRadius.vertical(
              top: place.isFirst ? ListRow.corner : Radius.zero,
              bottom: place.isLast ? ListRow.corner : Radius.zero,
            ),
          ),
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsetsDirectional.only(start: 14),
          child: Row(
            children: [
              SelectionCircle(
                isShown: widget.isSelecting,
                isSelected: widget.isSelected,
              ),
              SizedBox(width: 46, child: Center(child: widget.leading)),
              const SizedBox(width: 14),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: place.isLast
                        ? null
                        : Border(
                            bottom: BorderSide(
                              color: colors.strokeFaint,
                              width: .8,
                            ),
                          ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 66),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 14,
                        top: 8,
                        bottom: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyles.body.copyWith(
                                    color: colors.textBase,
                                  ),
                                ),
                                if (widget.details case final details?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: details,
                                  ),
                              ],
                            ),
                          ),
                          if (widget.trailing case final trailing?) ...[
                            const SizedBox(width: Spacing.sm),
                            trailing,
                          ],
                        ],
                      ),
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
}

/// Slides in before a row while something is selected.
class SelectionCircle extends StatelessWidget {
  const SelectionCircle({
    super.key,
    required this.isShown,
    required this.isSelected,
  });

  final bool isShown;
  final bool isSelected;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 240),
    curve: Curves.easeOutCubic,
    alignment: AlignmentDirectional.centerStart,
    child: isShown
        ? Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: SelectionMark(isSelected: isSelected),
          )
        : const SizedBox(height: 24),
  );
}

class SelectionMark extends StatelessWidget {
  const SelectionMark({super.key, required this.isSelected});

  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected
            ? colors.primary
            : colors.primary.withValues(alpha: 0),
        border: Border.all(
          color: isSelected ? colors.primary : colors.textLightest,
          width: 1.6,
        ),
      ),
      child: isSelected
          ? Icon(Icons.check_rounded, size: 16, color: colors.onPrimary)
          : null,
    );
  }
}
