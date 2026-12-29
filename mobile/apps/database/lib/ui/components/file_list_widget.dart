import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_pure_utils/vault_pure_utils.dart";
import "package:intl/intl.dart";
import "package:database/models/selected_files.dart";
import "package:database/services/collections/collections_service.dart";
import "package:database/services/configuration.dart";
import "package:database/services/files/sync/models/file.dart";
import "package:database/services/info_file_service.dart";
import "package:database/services/trash/models/trash_file.dart";
import "package:database/ui/components/file_preview_icon.dart";
import "package:database/ui/components/list_row.dart";
import "package:database/utils/file_util.dart";
import "package:database/utils/info_item_utils.dart";
import "package:material_ui/material_ui.dart";

/// A file in a list: what it looks like, its name, and when it was added.
class FileListWidget extends StatelessWidget {
  static const _iconSize = 46.0;

  final DatabaseFile file;
  final RowPlace place;
  final SelectedFiles? selectedFiles;
  final void Function(DatabaseFile)? onTapCallback;
  final void Function(DatabaseFile)? onLongPressCallback;

  const FileListWidget({
    super.key,
    required this.file,
    required this.place,
    this.selectedFiles,
    this.onTapCallback,
    this.onLongPressCallback,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ListRow(
      leading: Stack(
        clipBehavior: Clip.none,
        children: [_icon(context), ?_sharing(colors)],
      ),
      title: file.displayName,
      details: Text(
        _details(context),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyles.mini.copyWith(color: colors.textLight),
      ),
      place: place,
      isSelecting: selectedFiles?.hasSelections ?? false,
      isSelected: selectedFiles?.isFileSelected(file) ?? false,
      onTap: () {
        if (onTapCallback case final onTap?) {
          onTap(file);
        } else {
          FileUtil.openFile(context, file);
        }
      },
      onLongPress: onLongPressCallback == null
          ? null
          : () => onLongPressCallback!(file),
    );
  }

  Widget? _sharing(ColorTokens colors) {
    if (file is TrashFile) return null;
    final collection = file.collectionID == null
        ? null
        : CollectionService.instance.getFromCache(file.collectionID!);
    final userID = Configuration.instance.getUserID();
    if (collection == null || userID == null) return null;
    final isOwner = collection.isOwner(userID);
    if (isOwner && collection.sharees.isEmpty) return null;
    return Positioned(
      right: -4,
      bottom: -4,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.fillLight,
        ),
        padding: const EdgeInsets.all(1.0),
        child: HugeIcon(
          icon: isOwner
              ? HugeIcons.strokeRoundedCircleArrowUpRight
              : HugeIcons.strokeRoundedCircleArrowDownLeft,
          strokeWidth: 2.0,
          color: colors.primary,
          size: 16.0,
        ),
      ),
    );
  }

  String _details(BuildContext context) {
    final time = file.changedTime;
    final size = file.fileSize ?? 0;
    return [
      if (time != null)
        DateFormat.yMMMd(
          Localizations.localeOf(context).toString(),
        ).format(DateTime.fromMicrosecondsSinceEpoch(time)),
      if (size > 0 && !InfoFileService.instance.isInfoFile(file))
        formatBytes(size),
    ].join(' · ');
  }

  Widget _icon(BuildContext context) {
    if (InfoFileService.instance.isInfoFile(file)) {
      try {
        final infoItem = InfoFileService.instance.extractInfoFromFile(file);
        if (infoItem != null) {
          return SizedBox.square(
            dimension: _iconSize,
            child: InfoItemUtils.getInfoIcon(context, infoItem.type),
          );
        }
      } catch (e) {
        // Fallback to default icon if extraction fails
      }
    }
    return FilePreviewIcon.of(file, size: _iconSize);
  }
}
