import "package:vault_accounts/models/user_details.dart";
import "package:vault_accounts/services/user_service.dart";
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_pure_utils/vault_pure_utils.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/pages/settings_search_page.dart";
import "package:database/services/trash/trash_service.dart";
import "package:database/states/user_details_state.dart";
import "package:database/ui/components/app_logo.dart";
import "package:database/ui/pages/trash_page.dart";
import "package:database/ui/settings/search/settings_search_registry.dart";
import "package:database/ui/settings/settings_page.dart";
import "package:database/vault/remote_store.dart";
import "package:database/vault/ui/backup_page.dart";
import "package:database/vault/vault.dart";
import "package:material_ui/material_ui.dart";

/// The settings, one of the main pages.
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) => AppBarComponent(
    title: context.strings.settings,
    isMainPage: true,
    actions: [
      RoundButtonComponent(
        tooltip: context.strings.search,
        onTap: () => _openSearch(context),
        icon: const HugeIcon(
          icon: HugeIcons.strokeRoundedSearch01,
          strokeWidth: 2,
        ),
      ),
    ],
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        sliver: SliverList.list(
          children: const [
            _BackupCard(),
            SizedBox(height: Spacing.xl),
            MenuGroupComponent(items: [_TrashItem()]),
            SizedBox(height: Spacing.xl),
            SettingsWidget(hasLoggedIn: true),
          ],
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(height: FloatingBarComponent.spaceFor(context)),
      ),
    ],
  );

  void _openSearch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) {
          final items = SettingsSearchRegistry.getSearchableItems(context);
          return SettingsSearchPage(
            items: items,
            suggestions: SettingsSearchRegistry.getSuggestions(context, items),
            onNavigate: (context, routeBuilder) => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: routeBuilder)),
          );
        },
      ),
    );
  }
}

/// Whose documents these are, how many there are, and whether they are safe.
class _BackupCard extends StatelessWidget {
  const _BackupCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final details = InheritedUserDetails.of(context)?.userDetails;
    final onlyHere = Vault.instance.connection?.kind == StoreKind.local;
    return Semantics(
      button: true,
      child: Material(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(Radii.button),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          highlightColor: colors.fillDark,
          onTap: () => routeToPage(context, const BackupPage()),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
            child: Row(
              children: [
                const AppLogo(size: 60),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ValueListenableBuilder(
                        valueListenable:
                            UserService.instance.emailValueNotifier,
                        builder: (context, name, _) => Text(
                          onlyHere || name == null || name.isEmpty
                              ? "Database"
                              : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.h2.copyWith(color: colors.textBase),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        [
                          storeName(context),
                          if (details is UserDetails) ...[
                            context.strings.itemCount(count: details.fileCount),
                            formatBytes(details.usage),
                          ],
                        ].join(" · "),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.mini.copyWith(
                          color: colors.textLight,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const _BackupState(),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowRight01,
                  size: 20,
                  strokeWidth: 2,
                  color: colors.textLighter.withValues(alpha: .8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BackupState extends StatelessWidget {
  const _BackupState();

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ValueListenableBuilder(
      valueListenable: Vault.instance.status,
      builder: (context, status, _) {
        final color = switch (status.state) {
          BackupState.idle || BackupState.syncing =>
            status.pending == 0 ? colors.green : colors.primary,
          BackupState.offline || BackupState.phoneOnly => colors.textLighter,
          _ => colors.warning,
        };
        return Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                backupStateText(context, status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.mini.copyWith(color: colors.textBase),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TrashItem extends StatelessWidget {
  const _TrashItem();

  @override
  Widget build(BuildContext context) => SettingsItem(
    title: context.strings.trash,
    icon: HugeIcons.strokeRoundedDelete02,
    tint: const Color(0xFF8E8E93),
    onTap: () => _openTrash(context),
  );

  Future<void> _openTrash(BuildContext context) async {
    final trashFiles = await TrashService.instance.getTrashFiles();
    if (!context.mounted) return;
    await routeToPage(context, TrashPage(trashFiles: trashFiles));
  }
}
