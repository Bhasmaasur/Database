import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:vault_events/event_bus.dart';
import "package:vault_strings/vault_strings.dart";
import 'package:vault_ui/pages/base_home_page.dart';
import "package:vault_utils/email_util.dart";
import 'package:database/core/errors.dart';
import 'package:database/events/user_details_refresh_event.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/upload/file_upload_service.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/ui/pages/file_upload_screen.dart';
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

abstract class UploaderPage extends BaseHomePage {
  const UploaderPage({super.key});
}

enum _UploadFilesOutcome { cancelled, succeeded, failed }

abstract class UploaderPageState<T extends UploaderPage> extends State<T> {
  final _logger = Logger('UploaderPage');

  Collection? get selectedCollection => null;

  void onFileUploadComplete();

  Future<bool> addFile() async {
    final List<File> files;
    try {
      files = await PhoneFiles.instance.pick();
    } catch (e, s) {
      _logger.severe('Could not pick files', e, s);
      if (mounted) await showDatabaseErrorSheet(context, e);
      return false;
    }
    if (files.isEmpty || !mounted) return false;
    return await _uploadFiles(files) != _UploadFilesOutcome.cancelled;
  }

  Future<bool> uploadFiles(List<File> files) async =>
      await _uploadFiles(files) == _UploadFilesOutcome.succeeded;

  Future<_UploadFilesOutcome> _uploadFiles(List<File> files) async {
    var outcome = _UploadFilesOutcome.cancelled;
    var hasUploadError = false;
    var completedPrimaryUploads = 0;
    var didShowDialog = false;
    var filesToUpload = <File>[];
    final l10n = context.strings;
    DatabaseProgressDialog? progressDialog;

    try {
      final futures = <Future<void>>[];

      final regularCollections = await CollectionService.instance
          .getCollectionsForUI();

      if (!mounted) {
        return _UploadFilesOutcome.cancelled;
      }

      final uploadResult = await Navigator.of(context)
          .push<FileUploadScreenResult>(
            MaterialPageRoute(
              builder: (context) => FileUploadScreen(
                files: files,
                collections: regularCollections,
                selectedCollection: selectedCollection,
              ),
            ),
          );

      filesToUpload = uploadResult?.files ?? [];
      if (filesToUpload.isEmpty) {
        return _UploadFilesOutcome.cancelled;
      }

      final isUncategorizedUpload =
          uploadResult != null && uploadResult.selectedCollections.isEmpty;
      final isRegularUpload =
          uploadResult != null && uploadResult.selectedCollections.isNotEmpty;

      if (isUncategorizedUpload || isRegularUpload) {
        outcome = _UploadFilesOutcome.failed;
        if (isUncategorizedUpload) {
          final uncategorizedCollection = await CollectionService.instance
              .getOrCreateUncategorizedCollection();
          uploadResult.selectedCollections.add(uncategorizedCollection);
        }

        if (mounted) {
          progressDialog = await showDatabaseProgressDialog(
            context,
            l10n.uploadedFilesProgress(
              completed: 0,
              total: filesToUpload.length,
            ),
          );
          didShowDialog = progressDialog.didShow;
        }

        int completedUploads = 0;
        for (final file in filesToUpload) {
          final fileUploadFuture = FileUploader.instance.upload(
            file,
            uploadResult.selectedCollections.first,
            fileName: uploadResult.fileNames[file.path],
          );
          futures.add(
            fileUploadFuture.then<void>(
              (databaseFile) async {
                completedPrimaryUploads++;
                completedUploads++;
                if (didShowDialog &&
                    mounted &&
                    !hasUploadError &&
                    progressDialog?.isShowing() == true) {
                  try {
                    progressDialog?.update(
                      message: l10n.uploadedFilesProgress(
                        completed: completedUploads,
                        total: filesToUpload.length,
                      ),
                    );
                  } catch (e, s) {
                    _logger.warning('Failed to update upload progress', e, s);
                  }
                }

                final postUploadFutures = <Future<dynamic>>[];
                for (
                  int cIndex = 1;
                  cIndex < uploadResult.selectedCollections.length;
                  cIndex++
                ) {
                  // Don't trigger a sync for each additional collection – do one
                  // sync at the end after all files are processed.
                  postUploadFutures.add(
                    CollectionService.instance.addToCollection(
                      uploadResult.selectedCollections[cIndex],
                      databaseFile,
                      runSync: false,
                    ),
                  );
                }

                if (uploadResult.note.isNotEmpty) {
                  postUploadFutures.add(
                    MetadataUpdaterService.instance.editFileCaption(
                      databaseFile,
                      uploadResult.note,
                    ),
                  );
                }

                await Future.wait(postUploadFutures);
              },
              onError: (Object e, StackTrace s) async {
                completedUploads++;
                _logger.severe('File upload failed', e, s);
                if (hasUploadError) {
                  return;
                }
                hasUploadError = true;
                if (didShowDialog && progressDialog?.isShowing() == true) {
                  await progressDialog?.hide();
                  didShowDialog = false;
                }
                if (mounted) {
                  await _showUploadFailureError(e);
                }
              },
            ),
          );
        }

        if (futures.isNotEmpty) {
          await Future.wait(futures);

          if (mounted) {
            onFileUploadComplete();
          }
          Bus.instance.fire(UserDetailsRefreshEvent());

          await CollectionService.instance.sync().catchError((e) {
            _logger.warning('Background sync failed after upload', e);
          });
        }
        if (!hasUploadError) {
          outcome = _UploadFilesOutcome.succeeded;
        }
      }
    } catch (e, s) {
      final didUploadAllFiles =
          filesToUpload.isNotEmpty &&
          completedPrimaryUploads == filesToUpload.length;
      outcome = didUploadAllFiles
          ? _UploadFilesOutcome.succeeded
          : _UploadFilesOutcome.failed;
      _logger.severe('Failed to complete file upload', e, s);
      if (didShowDialog && progressDialog?.isShowing() == true) {
        await progressDialog?.hide();
        didShowDialog = false;
      }
      if (mounted) {
        await _showUploadFailureError(e);
      }
    } finally {
      if (didShowDialog && progressDialog?.isShowing() == true) {
        await progressDialog?.hide();
        didShowDialog = false;
      }
      for (final file in {...files, ...filesToUpload}) {
        await PhoneFiles.instance.discard(file);
      }
    }

    return outcome;
  }

  Future<void> _showUploadFailureError(Object error) async {
    if (error is NoActiveSubscriptionError) {
      await _showUploadErrorSheet(
        context.strings.uploadSubscriptionExpiredErrorTitle,
        context.strings.uploadSubscriptionExpiredErrorBody,
      );
      return;
    }
    if (error is StorageLimitExceededError) {
      await _showUploadErrorSheet(
        context.strings.uploadStorageLimitErrorTitle,
        context.strings.uploadStorageLimitErrorBody,
      );
      return;
    }
    if (error is FileLimitReachedError) {
      await _showUploadErrorSheet(
        context.strings.uploadFileCountLimitErrorTitle,
        context.strings.uploadFileCountLimitErrorBody,
      );
      return;
    }
    if (error is FileTooLargeForPlanError) {
      await _showUploadErrorSheet(
        context.strings.uploadFileTooLargeErrorTitle,
        context.strings.uploadFileTooLargeErrorBody,
      );
      return;
    }
    await showDatabaseErrorSheet(context, error);
  }

  Future<void> _showUploadErrorSheet(String title, String message) async {
    await showBottomSheetComponent(
      context: context,
      isDismissible: true,
      enableDrag: true,
      builder: (_) => BottomSheetComponent(
        title: title,
        message: message,
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: context.strings.exportLogs,
            onTap: () async {
              await sendLogs(context);
            },
          ),
        ],
      ),
    );
  }
}
