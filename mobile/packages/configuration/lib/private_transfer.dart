import 'dart:io';

import 'package:flutter/services.dart';

/// Never fall back to an unmarked Android clipboard on channel failure.
Future<bool> copyPrivateText(String text) async {
  try {
    if (Platform.isAndroid) {
      await const MethodChannel(
        'app.database.vault/private_clipboard',
      ).invokeMethod<void>('copy', text);
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
    return true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Share Plus stages a separate handoff copy. Keep the source only while
/// handing off, even on cancellation or an exception.
Future<void> withRecoveryExport(
  String root,
  String words,
  Future<void> Function(String) send,
) async {
  final folder = await Directory(root).createTemp('recovery_');
  try {
    final file = File('${folder.path}/database-recovery-key.txt');
    await file.writeAsString(words, flush: true);
    await send(file.path);
  } finally {
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
