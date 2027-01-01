import 'dart:io';

import 'package:archive/archive_io.dart';
import "package:file_saver/file_saver.dart";
import "package:intl/intl.dart";
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vault_logging/logging.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart' as pure_utils;
import 'package:vault_strings/extensions.dart';
import 'package:vault_ui/components/buttons/button_widget.dart';
import 'package:vault_ui/components/buttons/models/button_type.dart';
import 'package:vault_ui/components/dialog_widget.dart';
import 'package:vault_ui/pages/log_file_viewer.dart';
import 'package:vault_utils/file_saver_util.dart';
import 'package:vault_utils/share_utils.dart';

bool isValidEmail(String? email) {
  if (email == null) {
    return false;
  }
  return pure_utils.isValidEmail(email);
}

/// Lets the user look at the logs or save them. This app sends them nowhere.
Future<void> sendLogs(BuildContext context) async {
  await showDialogWidget(
    context: context,
    title: context.strings.exportLogs,
    icon: Icons.bug_report_outlined,
    buttons: [
      ButtonWidget(
        isInAlert: true,
        buttonType: ButtonType.neutral,
        labelText: context.strings.exportLogs,
        buttonAction: ButtonAction.first,
        shouldSurfaceExecutionStates: false,
        onTap: () async {
          final zipFilePath = await getZippedLogsFile();
          try {
            await exportLogs(null, zipFilePath);
          } finally {
            final copy = File(zipFilePath);
            if (await copy.exists()) await copy.delete();
          }
        },
      ),
      ButtonWidget(
        buttonType: ButtonType.secondary,
        labelText: context.strings.viewLogs,
        buttonAction: ButtonAction.second,
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LogFileViewer(SuperLogging.logFile!),
            ),
          );
        },
      ),
      ButtonWidget(
        isInAlert: true,
        buttonType: ButtonType.secondary,
        labelText: context.strings.cancel,
        buttonAction: ButtonAction.cancel,
      ),
    ],
  );
}

Future<String> getZippedLogsFile({String logsSubPath = "safe_logs"}) async {
  final logsPath = (await getApplicationSupportDirectory()).path;
  final logsDirectory = Directory("$logsPath/$logsSubPath");
  final tempPath = (await pure_utils.DirectoryUtils.getTempsDir()).path;
  final zipFilePath = "$tempPath/logs.zip";
  final encoder = ZipFileEncoder();
  encoder.create(zipFilePath);
  await encoder.addDirectory(logsDirectory);
  await encoder.close();
  return zipFilePath;
}

Future<void> exportLogs(
  BuildContext? context,
  String zipFilePath, [
  bool isSharing = false,
]) async {
  if (!isSharing) {
    final DateTime now = DateTime.now().toUtc();
    final String shortMonthName = DateFormat('MMM').format(now);
    final String logFileName =
        'database-logs-${now.year}-$shortMonthName-${now.day}-${now.hour}-${now.minute}';

    final bytes = await File(zipFilePath).readAsBytes();
    await FileSaverUtil.saveFile(logFileName, 'zip', bytes, MimeType.zip);
  } else {
    await shareFiles([
      XFile(zipFilePath, mimeType: 'application/zip'),
    ], context: context);
  }
}
