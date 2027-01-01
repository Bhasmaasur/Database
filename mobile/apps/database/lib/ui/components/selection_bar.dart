import "package:database/models/selected_collections.dart";
import "package:database/models/selected_files.dart";
import "package:database/services/collections/models/collection.dart";
import "package:database/services/files/sync/models/file.dart";
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

class SelectionAction {
  const SelectionAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final List<List<dynamic>> icon;
  final String label;

  /// Null if it cannot be done now.
  final VoidCallback? onTap;
  final bool isDestructive;
}

/// What a page shows at its top while files or folders on it are selected, or null.
SelectionTitle? selectionTitle(
  BuildContext context, {
  SelectedFiles? selectedFiles,
  List<DatabaseFile> files = const [],
  SelectedCollections? selectedFolders,
  List<Collection> folders = const [],
}) {
  final chosenFiles = selectedFiles?.files ?? const {};
  final chosenFolders = selectedFolders?.collections ?? const {};
  final count = chosenFiles.length + chosenFolders.length;
  if (count == 0) return null;
  final isAboutFiles = chosenFiles.isNotEmpty;
  final areAllSelected = isAboutFiles
      ? files.isNotEmpty && files.every(chosenFiles.contains)
      : chosenFolders.length == folders.length;
  void clear() {
    selectedFiles?.clearAll();
    selectedFolders?.clearAll();
  }

  final l10n = context.strings;
  return SelectionTitle(
    title: l10n.selectedCount(count: count),
    toggleAllLabel: areAllSelected ? l10n.deselectAll : l10n.selectAll,
    onToggleAll: () {
      if (areAllSelected) {
        clear();
      } else if (isAboutFiles) {
        selectedFiles?.selectAll(files.toSet());
      } else {
        selectedFolders?.select(folders.toSet());
      }
    },
    doneTooltip: l10n.done,
    onDone: clear,
  );
}

/// What can be done with everything that is selected. It takes the place of the bar with the main
/// pages: a capsule of glass, and one round button for what takes things away.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.actions});

  /// Hidden if there are none.
  final List<SelectionAction> actions;

  /// More than these are in a menu.
  static const _atOnce = 4;

  @override
  Widget build(BuildContext context) {
    final isShown = actions.isNotEmpty;
    return IgnorePointer(
      ignoring: !isShown,
      child: AnimatedSlide(
        duration: Duration(milliseconds: isShown ? 460 : 260),
        curve: isShown ? const Cubic(.2, 1.18, .32, 1) : Curves.easeInCubic,
        offset: isShown ? Offset.zero : const Offset(0, 1.1),
        child: isShown ? _bar(context) : const _Leaving(),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final usual = actions.where((action) => !action.isDestructive).toList();
    final destructive = actions
        .where((action) => action.isDestructive)
        .firstOrNull;
    final hasMenu = usual.length > _atOnce;
    final shown = hasMenu ? usual.take(_atOnce - 1).toList() : usual;
    final rest = usual.skip(shown.length).toList();
    return Stack(
      children: [
        const Positioned.fill(child: ScrollEdge(isTop: false, strength: .6)),
        Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            FloatingBarComponent.margin + 18,
            20,
            FloatingBarComponent.margin +
                MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (usual.isNotEmpty)
                Expanded(
                  child: LiquidTouch(
                    child: GlassSurface(
                      stationary: true,
                      child: SizedBox(
                        height: FloatingBarComponent.height,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            children: [
                              for (final action in shown)
                                Expanded(child: ActionButton(action: action)),
                              if (hasMenu)
                                Expanded(
                                  child: Builder(
                                    builder: (context) => ActionButton(
                                      action: SelectionAction(
                                        icon: HugeIcons
                                            .strokeRoundedMoreHorizontal,
                                        label: context.strings.more,
                                        onTap: () => _showMenu(context, rest),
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
              if (destructive case final action?) ...[
                if (usual.isNotEmpty) const SizedBox(width: 12),
                RoundButtonComponent(
                  size: FloatingBarComponent.height,
                  tooltip: action.label,
                  onTap: action.onTap,
                  color: context.componentColors.warning,
                  icon: HugeIcon(
                    icon: action.icon,
                    color: context.componentColors.warning,
                    size: 26,
                    strokeWidth: 1.9,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showMenu(
    BuildContext context,
    List<SelectionAction> actions,
  ) async {
    final chosen = await showVaultPopupMenu<SelectionAction>(
      context: context,
      options: [
        for (final action in actions)
          VaultPopupMenuOption(
            value: action,
            label: action.label,
            enabled: action.onTap != null,
            leadingWidget: HugeIcon(icon: action.icon, strokeWidth: 1.9),
          ),
      ],
    );
    chosen?.onTap?.call();
  }
}

/// Nothing is selected any more, so there is nothing to do with it.
class _Leaving extends StatelessWidget {
  const _Leaving();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: FloatingBarComponent.spaceFor(context),
  );
}

/// A symbol with its name under it.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.action});

  final SelectionAction action;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _isPressed = false;

  void _press(bool value) {
    if (widget.action.onTap != null) setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final action = widget.action;
    return Semantics(
      button: true,
      enabled: action.onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 120),
          opacity: _isPressed || action.onTap == null ? .4 : 1,
          child: SizedBox(
            height: FloatingBarComponent.height,
            child: FloatingBarLabel(
              item: FloatingBarItem(icon: action.icon, label: action.label),
              color: action.isDestructive ? colors.warning : colors.textBase,
            ),
          ),
        ),
      ),
    );
  }
}
