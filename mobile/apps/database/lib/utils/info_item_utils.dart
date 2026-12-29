import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/models/info/info_item.dart';
import 'package:database/utils/file_icon_utils.dart';
import 'package:material_ui/material_ui.dart';

enum InfoIconColorRole { caution, purple, teal, warning }

class InfoIconConfig {
  final dynamic icon;
  final InfoIconColorRole colorRole;

  const InfoIconConfig({required this.icon, required this.colorRole});
}

/// The contents of an information item, for sharing it with another app.
String infoItemAsText(BuildContext context, InfoItem item) {
  final l10n = context.strings;
  final lines = switch (item.data) {
    PersonalNoteData(:final title, :final content) => [title, content],
    PhysicalRecordData(:final name, :final location, :final notes) => [
      name,
      '${l10n.recordLocation}: $location',
      ?notes,
    ],
    AccountCredentialData(
      :final name,
      :final username,
      :final password,
      :final notes,
    ) =>
      [
        name,
        '${l10n.username}: $username',
        '${l10n.password}: $password',
        ?notes,
      ],
    EmergencyContactData(:final name, :final contactDetails, :final notes) => [
      name,
      contactDetails,
      ?notes,
    ],
    _ => const <String>[],
  };
  return lines.where((line) => line.trim().isNotEmpty).join('\n');
}

class InfoItemUtils {
  static const Map<InfoType, InfoIconConfig> _infoTypeConfigs = {
    InfoType.note: InfoIconConfig(
      icon: HugeIcons.strokeRoundedNote,
      colorRole: InfoIconColorRole.caution,
    ),
    InfoType.physicalRecord: InfoIconConfig(
      icon: HugeIcons.strokeRoundedBriefcase01,
      colorRole: InfoIconColorRole.purple,
    ),
    InfoType.accountCredential: InfoIconConfig(
      icon: HugeIcons.strokeRoundedLockPassword,
      colorRole: InfoIconColorRole.teal,
    ),
    InfoType.emergencyContact: InfoIconConfig(
      icon: HugeIcons.strokeRoundedContactBook,
      colorRole: InfoIconColorRole.warning,
    ),
  };

  static InfoIconConfig _getInfoConfig(InfoType type) {
    return _infoTypeConfigs[type] ?? _infoTypeConfigs[InfoType.note]!;
  }

  static Widget getInfoIcon(
    BuildContext context,
    InfoType type, {
    double size = 24,
  }) {
    final colors = context.componentColors;
    final config = _getInfoConfig(type);
    return buildRoleIcon(
      icon: config.icon,
      foregroundColor: _foregroundColor(config.colorRole, colors),
      size: size,
    );
  }

  static Color _foregroundColor(InfoIconColorRole role, ColorTokens colors) {
    return switch (role) {
      InfoIconColorRole.caution => colors.caution,
      InfoIconColorRole.purple => colors.purple,
      InfoIconColorRole.teal => colors.accentTeal,
      InfoIconColorRole.warning => colors.warning,
    };
  }
}
