import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/ui/pages/folder_browser_page.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// Moves files and folders to a place that the user goes to.
class MoveActions {
  const MoveActions._();

  static final _logger = Logger('MoveActions');

  /// Whether they were moved. A page that is in another one is taken out of it by [inner] first.
  static Future<bool> moveFiles(
    BuildContext context,
    List<DatabaseFile> files, {
    ({Undo takeOut, Undo putBack})? inner,
  }) async {
    final service = CollectionService.instance;
    final places = [for (final file in files) await service.foldersOf(file)];
    bool isThere(Collection? place) =>
        inner == null &&
        places.every(
          (folders) => place == null
              ? folders.isEmpty
              : folders.length == 1 && folders.single.id == place.id,
        );
    final first = places.first.firstOrNull;
    if (!context.mounted) return false;
    final folder = await browseFoldersForFiles(
      context,
      about: _about(
        files.length == 1 ? files.single.displayName : null,
        files.length,
      ),
      actionLabel: context.strings.moveHere,
      start: isThere(first) ? first : null,
      isThere: isThere,
    );
    if (folder == null || !context.mounted) return false;
    return _move(context, () async {
      if (inner == null) return service.moveFilesToFolder(files, folder);
      await inner.takeOut();
      final undo = await service.moveFilesToFolder([
        for (final file in files)
          await VaultDB.instance.getFile(file.uploadedFileID!) ?? file,
      ], folder);
      return () async {
        await undo();
        await inner.putBack();
      };
    }, to: folder.type == CollectionType.uncategorized ? null : folder);
  }

  /// With all that is in them.
  static Future<bool> moveFolders(
    BuildContext context,
    List<Collection> folders,
  ) async {
    final service = CollectionService.instance;
    final tree = await service.getFolderTree();
    final parents = [for (final folder in folders) tree.parentOf(folder)];
    bool isThere(Collection? place) =>
        parents.every((parent) => parent?.id == place?.id);
    if (!context.mounted) return false;
    final choice = await browseFolders(
      context,
      about: _about(
        folders.length == 1 ? folders.single.displayName : null,
        folders.length,
      ),
      actionLabel: context.strings.moveHere,
      start: isThere(parents.first) ? parents.first : null,
      isThere: isThere,
      closed: {for (final folder in folders) folder.id},
    );
    if (choice == null || !context.mounted) return false;
    return _move(
      context,
      () => service.moveFolders(folders, choice.folder),
      to: choice.folder,
    );
  }

  static String _about(String? name, int count) =>
      name == null || name.isEmpty ? 'Moving $count items' : 'Moving “$name”';

  static Future<bool> _move(
    BuildContext context,
    Future<Undo> Function() change, {
    required Collection? to,
  }) async {
    // The page of a folder is gone once the folder is somewhere else.
    final app = Navigator.of(context).context;
    final l10n = app.strings;
    final undo = await _run(app, change);
    if (undo == null) return false;
    if (app.mounted) {
      showToast(
        app,
        l10n.movedTo(
          folder: to == null
              ? l10n.homeScreen
              : to.displayName ?? l10n.unnamedFolder,
        ),
        action: (
          label: 'Undo',
          onTap: () async {
            final isBack = await _run(app, () async {
              await undo();
              return true;
            });
            if (isBack == true && app.mounted) showToast(app, 'Moved back');
          },
        ),
      );
    }
    return true;
  }

  static Future<T?> _run<T>(
    BuildContext app,
    Future<T> Function() change,
  ) async {
    final dialog = await showDatabaseProgressDialog(app, app.strings.pleaseWait);
    try {
      final result = await change();
      await dialog.hide();
      return result;
    } catch (e, s) {
      _logger.severe('Failed to move', e, s);
      await dialog.hide();
      if (app.mounted) await showDatabaseErrorSheet(app, e);
      return null;
    }
  }
}
