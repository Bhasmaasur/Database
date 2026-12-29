import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:material_ui/material_ui.dart';

class LockLoadError extends StatelessWidget {
  const LockLoadError({
    super.key,
    required this.enabled,
    required this.onRetry,
    this.onLogout,
  });

  final bool enabled;
  final VoidCallback onRetry;
  final void Function(BuildContext)? onLogout;

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showBottomSheetComponent<bool>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: context.strings.logout,
        message: LockScreenSettings.instance.logoutWarning(context),
        actions: [
          ButtonComponent(
            label: context.strings.logout,
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) onLogout?.call(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            children: [
              const Spacer(),
              SymbolComponent(
                icon: HugeIcons.strokeRoundedAlert02,
                color: colors.caution,
              ),
              const SizedBox(height: Spacing.lg),
              Text(
                context.strings.somethingWentWrong,
                textAlign: TextAlign.center,
                style: TextStyles.h2.copyWith(color: colors.textBase),
              ),
              const Spacer(),
              ButtonComponent(
                label: context.strings.retry,
                shouldSurfaceExecutionStates: false,
                onTap: enabled ? onRetry : null,
              ),
              if (onLogout != null) ...[
                const SizedBox(height: Spacing.sm),
                ButtonComponent(
                  label: context.strings.logout,
                  variant: ButtonComponentVariant.link,
                  shouldSurfaceExecutionStates: false,
                  onTap: enabled ? () => _confirmLogout(context) : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
