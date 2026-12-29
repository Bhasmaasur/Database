import "dart:async";

import 'package:vault_strings/vault_strings.dart';
import "package:vault_ui/utils/toast_util.dart";
import "package:database/extensions/collection_extension.dart";
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import "package:database/ui/components/delete_confirmation_sheet.dart";
import 'package:database/ui/components/database_progress_dialog.dart';
import "package:database/ui/components/text_input_sheet.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import "package:database/utils/move_actions.dart";
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// What can be done with folders.
class CollectionActions {
  static final _logger = Logger('CollectionActions');

  /// Asks for the name of a new folder, which will be in [parent] or at the top.
  static Future<Collection?> createCollection(
    BuildContext context, {
    Collection? parent,
  }) async {
    final l10n = context.strings;
    Collection? created;
    final result = await showTextInputSheet(
      context,
      title: parent == null
          ? l10n.newFolder
          : l10n.newFolderIn(folder: parent.displayName ?? l10n.unnamedFolder),
      hintText: l10n.folderName,
      submitButtonLabel: l10n.createFolder,
      onSubmit: (text) async {
        try {
          created = await CollectionService.instance.createCollection(
            text,
            parent: parent,
          );
        } catch (e, s) {
          _logger.severe('Failed to create a folder', e, s);
          rethrow;
        }
      },
    );
    if (result != null) {
      if (context.mounted) await showDatabaseErrorSheet(context, result);
      return null;
    }
    return created;
  }

  static Future<void> renameCollection(
    BuildContext context,
    Collection collection,
  ) async {
    final l10n = context.strings;
    if (!collection.type.canEdit) {
      showToast(context, l10n.folderCannotBeChanged);
      return;
    }
    await showTextInputSheet(
      context,
      title: l10n.renameFolder,
      initialValue: collection.name ?? '',
      hintText: l10n.folderName,
      submitButtonLabel: l10n.save,
      onSubmit: (name) async {
        if (name == collection.name) return;
        await _run(
          context,
          () => CollectionService.instance.rename(collection, name),
          done: l10n.folderRenamed,
        );
      },
    );
  }

  /// Asks for another place for [collections], with all that is in them. Whether they are there now.
  static Future<bool> moveCollections(
    BuildContext context,
    Iterable<Collection> collections,
  ) async {
    final folders = _changeable(context, collections);
    if (folders.isEmpty) return false;
    return MoveActions.moveFolders(context, folders);
  }

  /// Deletes [collections] with the folders in them. Asks first, unless they are empty.
  static Future<void> deleteCollections(
    BuildContext context,
    Iterable<Collection> collections,
  ) async {
    final l10n = context.strings;
    final folders = _changeable(context, collections);
    if (folders.isEmpty) return;

    final service = CollectionService.instance;
    final tree = await service.getFolderTree();
    final chosen = {for (final folder in folders) folder.id};
    final inside = {
      for (final folder in folders)
        for (final each in tree.descendantsOf(folder))
          if (!chosen.contains(each.id)) each,
    };
    var items = 0;
    for (final folder in [...folders, ...inside]) {
      items += await service.getFileCount(folder);
    }
    if (!context.mounted) return;

    var deletesItems = false;
    if (folders.length > 1 || inside.isNotEmpty || items > 0) {
      final answer = await showDeleteConfirmationSheet(
        context,
        title: l10n.areYouSure,
        body: [
          folders.length > 1
              ? l10n.deleteFoldersBody(count: folders.length)
              : l10n.deleteFolderBody(
                  folder: folders.single.displayName ?? l10n.unnamedFolder,
                ),
          if (inside.isNotEmpty) l10n.deleteFoldersInside(count: inside.length),
          if (items > 0) l10n.deleteFolderKeepsItems,
        ].join(' '),
        deleteButtonLabel: l10n.yesDeleteFolders(count: folders.length),
        illustration: DatabaseBottomSheetIllustration.delete(),
        canDeleteItemsToo: items > 0,
      );
      if (answer == null || !context.mounted) return;
      deletesItems = answer.deletesItemsToo;
    }
    await _run(
      context,
      () => service.deleteFolders(null, folders, keepFiles: !deletesItems),
      done: l10n.foldersDeleted(count: folders.length),
    );
  }

  static List<Collection> _changeable(
    BuildContext context,
    Iterable<Collection> collections,
  ) {
    final folders = collections.where((each) => each.type.canEdit).toList();
    if (folders.length < collections.length) {
      showToast(context, context.strings.folderCannotBeChanged);
    }
    return folders;
  }

  static Future<void> _run(
    BuildContext context,
    Future<void> Function() change, {
    required String done,
  }) async {
    // The page of a folder is gone once the folder is.
    final app = Navigator.of(context).context;
    final dialog = await showDatabaseProgressDialog(
      app,
      // ignore: use_build_context_synchronously
      context.strings.pleaseWait,
    );
    try {
      await change();
      await dialog.hide();
      if (app.mounted) showToast(app, done);
    } catch (e, s) {
      _logger.severe('Failed to change folders', e, s);
      await dialog.hide();
      if (app.mounted) await showDatabaseErrorSheet(app, e);
    }
  }
}
