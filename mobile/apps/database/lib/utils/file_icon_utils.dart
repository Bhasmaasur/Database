import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

enum FileIconColorRole { warning, green, primary, neutral }

class FileIconConfig {
  final dynamic icon;
  final Set<String> extensions;
  final FileIconColorRole colorRole;

  const FileIconConfig({
    required this.icon,
    required this.extensions,
    required this.colorRole,
  });
}

class FileIconUtils {
  static const Map<String, FileIconConfig> _fileTypeConfigs = {
    'pdf': FileIconConfig(
      extensions: {'.pdf'},
      icon: HugeIcons.strokeRoundedFile01,
      colorRole: FileIconColorRole.warning,
    ),
    'image': FileIconConfig(
      extensions: {
        '.jpg',
        '.jpeg',
        '.png',
        '.heic',
        '.heif',
        '.webp',
        '.gif',
        '.bmp',
      },
      icon: HugeIcons.strokeRoundedImage01,
      colorRole: FileIconColorRole.green,
    ),
    'video': FileIconConfig(
      extensions: {'.mp4', '.m4v', '.mov', '.mkv', '.webm', '.3gp', '.avi'},
      icon: HugeIcons.strokeRoundedVideo01,
      colorRole: FileIconColorRole.primary,
    ),
    'audio': FileIconConfig(
      extensions: {'.mp3', '.m4a', '.aac', '.wav', '.ogg', '.opus', '.flac'},
      icon: HugeIcons.strokeRoundedMusicNote01,
      colorRole: FileIconColorRole.primary,
    ),
    'presentation': FileIconConfig(
      extensions: {'.pptx', '.ppt', '.odp'},
      icon: HugeIcons.strokeRoundedPresentation01,
      colorRole: FileIconColorRole.primary,
    ),
    'spreadsheet': FileIconConfig(
      extensions: {'.xlsx', '.xls', '.csv', '.ods'},
      icon: HugeIcons.strokeRoundedGridTable,
      colorRole: FileIconColorRole.green,
    ),
  };

  static const FileIconConfig _defaultConfig = FileIconConfig(
    extensions: {},
    icon: HugeIcons.strokeRoundedFile02,
    colorRole: FileIconColorRole.neutral,
  );

  static FileIconConfig _getFileConfig(String fileName) {
    final lowerFileName = fileName.toLowerCase();
    final lastDotIndex = lowerFileName.lastIndexOf('.');

    if (lastDotIndex == -1) {
      return _defaultConfig;
    }

    final extension = lowerFileName.substring(lastDotIndex);

    for (final config in _fileTypeConfigs.values) {
      if (config.extensions.contains(extension)) {
        return config;
      }
    }

    return _defaultConfig;
  }

  static Widget getFileIcon(
    BuildContext context,
    String fileName, {
    double size = 24,
  }) {
    final colors = context.componentColors;
    final config = _getFileConfig(fileName);
    return buildRoleIcon(
      icon: config.icon,
      foregroundColor: _foregroundColor(config.colorRole, colors),
      size: size,
    );
  }

  static Color _foregroundColor(FileIconColorRole role, ColorTokens colors) {
    return switch (role) {
      FileIconColorRole.warning => colors.warning,
      FileIconColorRole.green => colors.green,
      FileIconColorRole.primary => colors.primary,
      FileIconColorRole.neutral => colors.textLight,
    };
  }
}

Widget buildRoleIcon({
  required dynamic icon,
  required Color foregroundColor,
  double size = 24,
}) {
  return IconTile(
    icon: HugeIcon(icon: icon, color: foregroundColor, size: size),
    backgroundColor: foregroundColor.withValues(alpha: .13),
  );
}

class IconTile extends StatelessWidget {
  final Widget icon;
  final Color backgroundColor;

  const IconTile({
    super.key,
    required this.icon,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Padding(padding: const EdgeInsets.all(8.0), child: icon),
    );
  }
}

class SelectionCheckBadge extends StatelessWidget {
  const SelectionCheckBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
      child: HugeIcon(
        icon: HugeIcons.strokeRoundedTick02,
        color: colors.onPrimary,
        size: 12,
        strokeWidth: 2,
      ),
    );
  }
}
