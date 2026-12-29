import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:material_ui/material_ui.dart";

typedef ViewerAction = Future<void> Function(BuildContext);

/// What can be done with a document while looking at it.
class ViewerActions {
  final ViewerAction openExternally;
  final ViewerAction? download;
  final ViewerAction? share;

  /// Changes the document.
  final ViewerAction? edit;

  /// What [openExternally] does, if it does something else.
  final String? openExternallyLabel;

  const ViewerActions({
    required this.openExternally,
    this.download,
    this.share,
    this.edit,
    this.openExternallyLabel,
  });
}

class ViewerToolbar extends StatelessWidget implements PreferredSizeWidget {
  const ViewerToolbar({
    super.key,
    required this.visible,
    required this.fileName,
    required this.actions,
    this.onCopyText,
  });

  final bool visible;
  final String fileName;
  final ViewerActions actions;
  final ViewerAction? onCopyText;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.72),
                Colors.black.withValues(alpha: 0.6),
                Colors.black.withValues(alpha: 0.05),
                Colors.black.withValues(alpha: 0.025),
                Colors.transparent,
              ],
              stops: const [0, 0.2, 0.9, 0.95, 1],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: PlainBarComponent(
              title: fileName,
              onBack: () => Navigator.maybePop(context),
              actions: [
                ViewerButtons(actions: actions, onCopyText: onCopyText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Share, and a menu with everything else.
class ViewerButtons extends StatelessWidget {
  const ViewerButtons({
    super.key,
    required this.actions,
    this.onCopyText,
    this.copyTextLabel,
    this.opensPdfTools = false,
  });

  final ViewerActions actions;
  final ViewerAction? onCopyText;
  final String? copyTextLabel;
  final bool opensPdfTools;

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (actions.edit case final edit?) ...[
          RoundButtonComponent(
            icon: HugeIcon(
              icon: opensPdfTools
                  ? HugeIcons.strokeRoundedTools
                  : HugeIcons.strokeRoundedEdit02,
              strokeWidth: 1.9,
            ),
            tooltip: opensPdfTools ? 'PDF tools' : l10n.edit,
            onTap: () => edit(context),
          ),
          const SizedBox(width: Spacing.sm),
        ],
        if (actions.share case final share?) ...[
          RoundButtonComponent(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedShare03,
              strokeWidth: 1.9,
            ),
            tooltip: l10n.share,
            onTap: () => share(context),
          ),
          const SizedBox(width: Spacing.sm),
        ],
        Builder(
          builder: (buttonContext) => RoundButtonComponent(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedMoreHorizontal,
              strokeWidth: 2.2,
            ),
            tooltip: l10n.more,
            onTap: () => _showMenu(buttonContext),
          ),
        ),
      ],
    );
  }

  Future<void> _showMenu(BuildContext context) async {
    final l10n = context.strings;
    final action = await showVaultPopupMenu<ViewerAction>(
      context: context,
      options: [
        if (onCopyText != null)
          VaultPopupMenuOption(
            value: onCopyText!,
            label: copyTextLabel ?? l10n.copyText,
          ),
        if (actions.download != null)
          VaultPopupMenuOption(value: actions.download!, label: l10n.download),
        VaultPopupMenuOption(
          value: actions.openExternally,
          label: actions.openExternallyLabel ?? l10n.openInAnotherApp,
        ),
      ],
    );
    if (action != null && context.mounted) await action(context);
  }
}
