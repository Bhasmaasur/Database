import 'package:database/vault/remote_store.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/drive_folder_page.dart';
import 'package:database/vault/ui/drive_setup_page.dart';
import 'package:database/vault/ui/telegram_connect_page.dart';
import 'package:database/vault/vault.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

String storeName(BuildContext context) =>
    switch (Vault.instance.connection?.kind) {
      StoreKind.googleDrive ||
      StoreKind.driveFolder => context.strings.googleDrive,
      StoreKind.local => context.strings.thisPhone,
      StoreKind.telegram || null => context.strings.telegramSavedMessages,
    };

String backupStateText(BuildContext context, BackupStatus status) {
  final l10n = context.strings;
  return switch (status.state) {
    BackupState.idle when status.pending == 0 && status.lastSynced != null =>
      l10n.backupUpToDate,
    BackupState.idle || BackupState.syncing => l10n.backupRunning,
    BackupState.offline => l10n.backupOffline,
    BackupState.signedOut => l10n.backupSignedOut,
    BackupState.storageFull => l10n.backupStorageFull,
    BackupState.failed => l10n.backupFailed,
    BackupState.phoneOnly => l10n.phoneOnlyState,
  };
}

/// The cloud in the top right corner of the home page.
class BackupStatusIcon extends StatelessWidget {
  const BackupStatusIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ValueListenableBuilder(
      valueListenable: Vault.instance.status,
      builder: (context, status, _) {
        final (icon, color) = switch (status.state) {
          BackupState.idle when status.pending == 0 => (
            HugeIcons.strokeRoundedCloudSavingDone01,
            colors.textBase,
          ),
          BackupState.idle || BackupState.syncing => (
            HugeIcons.strokeRoundedCloudUpload,
            colors.textBase,
          ),
          BackupState.offline => (
            HugeIcons.strokeRoundedCloudUpload,
            colors.textLighter,
          ),
          BackupState.phoneOnly => (
            HugeIcons.strokeRoundedCloudOff,
            colors.textBase,
          ),
          _ => (HugeIcons.strokeRoundedCloudUpload, colors.warning),
        };
        return Semantics(
          button: true,
          label: backupStateText(context, status),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              HugeIcon(icon: icon, color: color),
              if (color == colors.warning)
                Positioned(
                  right: -1,
                  top: -1,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colors.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Shows where the backup goes and how it is doing.
class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final connection = Vault.instance.connection;
    final isDrive = connection?.kind.isDrive ?? false;
    return ValueListenableBuilder(
      valueListenable: Vault.instance.status,
      builder: (context, status, _) => status.state == BackupState.phoneOnly
          ? const _PhoneOnlyPage()
          : SettingsPageScaffold(
              title: l10n.backup,
              children: [
                MenuGroupComponent(
                  items: [
                    SettingsItem(
                      title: storeName(context),
                      subtitle: connection?.label,
                      icon: isDrive
                          ? HugeIcons.strokeRoundedFolderCloud
                          : HugeIcons.strokeRoundedBookmark02,
                      tint: colors.primary,
                      showChevron: false,
                    ),
                    SettingsItem(
                      title: backupStateText(context, status),
                      subtitle: _details(context, status),
                      subtitleMaxLines: 3,
                      icon: HugeIcons.strokeRoundedCloudUpload,
                      tint: switch (status.state) {
                        BackupState.idle || BackupState.syncing => colors.green,
                        BackupState.offline => const Color(0xFF8E8E93),
                        _ => colors.warning,
                      },
                      showChevron: false,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Text(
                    [
                      l10n.filesOnlyInCloud(cloud: storeName(context)),
                      if (connection?.kind == StoreKind.driveFolder)
                        l10n.driveFolderDelay,
                    ].join('\n\n'),
                    style: TextStyles.mini.copyWith(color: colors.textLight),
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                if (status.conflicts > 0)
                  ButtonComponent(
                    label: 'Review conflicting edits (${status.conflicts})',
                    onTap: () => _review(context),
                  ),
                if (status.state == BackupState.signedOut)
                  ButtonComponent(
                    label: l10n.connectAgain,
                    onTap: () => _connectAgain(context, connection!.kind),
                    shouldSurfaceExecutionStates: false,
                  )
                else
                  ButtonComponent(
                    label: l10n.backUpNow,
                    isDisabled: status.state == BackupState.syncing,
                    onTap: () => Vault.instance.syncNow(),
                    shouldSurfaceExecutionStates: false,
                  ),
                const SizedBox(height: Spacing.xl),
                SettingsItem(
                  title: l10n.howBackupWorks,
                  icon: HugeIcons.strokeRoundedHelpCircle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BackupHelpPage(),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  static Future<void> _review(BuildContext context) async {
    final pair = await Vault.instance.nextConflict();
    if (pair == null || !context.mounted) return;
    final (local, current) = pair;
    final kind = switch (local.kind) {
      'f' => 'Document',
      'c' => 'Folder',
      'm' => 'Folder membership',
      _ => 'Trash record',
    };
    String time(int v) => DateFormat.yMd().add_jms().format(
      DateTime.fromMicrosecondsSinceEpoch(v),
    );
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Conflicting edits'),
        content: Text(
          '$kind ${local.key}\nThis phone: ${time(local.version)}'
          '\nCurrent: ${time(current.version)}\n\n'
          'Choosing a version replaces the other edit. If unsure, keep both '
          'on this phone and review later. Resolve before signing out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          if (!local.isDeleted && !current.isDeleted)
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Use phone edit'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep current'),
          ),
        ],
      ),
    );
    if (choice != null && context.mounted) {
      try {
        await Vault.instance.resolveConflict(local, current, useLocal: choice);
      } on StateError {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sync and review the edits again.')),
          );
        }
      }
    }
  }

  static String _details(BuildContext context, BackupStatus status) {
    final l10n = context.strings;
    final last = status.lastSynced;
    return [
      if (status.conflicts > 0) 'Conflicting edits saved on this phone',
      if (status.pending > 0) l10n.backupPending(count: status.pending),
      if (last == null)
        l10n.neverBackedUp
      else
        l10n.lastBackedUp(
          time: DateFormat.yMMMd(
            Localizations.localeOf(context).toString(),
          ).add_jm().format(last),
        ),
    ].join('\n');
  }

  static Future<void> _connectAgain(BuildContext context, StoreKind kind) =>
      switch (kind) {
        StoreKind.googleDrive => ConnectFlow.connectDrive(context),
        StoreKind.driveFolder => _open(context, const DriveFolderPage()),
        StoreKind.telegram ||
        StoreKind.local => _open(context, const TelegramConnectPage()),
      };

  static Future<void> _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

/// Offers a backup to someone who uses the app without an account.
class _PhoneOnlyPage extends StatelessWidget {
  const _PhoneOnlyPage();

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return SettingsPageScaffold(
      title: l10n.backup,
      children: [
        SettingsItem(
          title: l10n.phoneOnlyState,
          subtitle: l10n.phoneOnlyDetails,
          wrapText: true,
          icon: HugeIcons.strokeRoundedCloudOff,
          showChevron: false,
        ),
        const SizedBox(height: Spacing.xl),
        ButtonComponent(
          label: l10n.connectTelegram,
          variant: ButtonComponentVariant.neutral,
          onTap: () => BackupPage._open(context, const TelegramConnectPage()),
          shouldSurfaceExecutionStates: false,
        ),
        const SizedBox(height: Spacing.md),
        ButtonComponent(
          label: l10n.connectGoogleDrive,
          variant: ButtonComponentVariant.neutral,
          onTap: () => BackupPage._open(context, const DriveFolderPage()),
          shouldSurfaceExecutionStates: false,
        ),
        const SizedBox(height: Spacing.xl),
        SettingsItem(
          title: l10n.howBackupWorks,
          icon: HugeIcons.strokeRoundedHelpCircle,
          onTap: () => BackupPage._open(context, const BackupHelpPage()),
        ),
      ],
    );
  }
}

class BackupHelpPage extends StatelessWidget {
  const BackupHelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final points = [
      (HugeIcons.strokeRoundedSquareLock02, l10n.howBackupWorksLock),
      (HugeIcons.strokeRoundedBookmark02, l10n.howBackupWorksTelegram),
      (HugeIcons.strokeRoundedFolderCloud, l10n.howBackupWorksDrive),
      (HugeIcons.strokeRoundedSmartPhone01, l10n.howBackupWorksRestore),
      (HugeIcons.strokeRoundedKey01, l10n.howBackupWorksPassword),
    ];
    return SettingsPageScaffold(
      title: l10n.howBackupWorks,
      children: [
        for (final (icon, text) in points)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xl),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SymbolTile(icon: icon, color: colors.primary, size: 34),
                const SizedBox(width: Spacing.md),
                Expanded(child: Text(text, style: TextStyles.body)),
              ],
            ),
          ),
        SettingsItem(
          title: l10n.setUpGoogleDrive,
          icon: HugeIcons.strokeRoundedSettings01,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const DriveSetupPage(canConnect: false),
            ),
          ),
        ),
      ],
    );
  }
}
