import 'dart:collection';
import 'dart:core';
import 'dart:io';

import "package:dio/dio.dart";
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart' as log;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

typedef FutureOrVoidCallback = dynamic Function();

extension SuperString on String {
  Iterable<String> chunked(int chunkSize) sync* {
    var start = 0;

    while (true) {
      final stop = start + chunkSize;
      if (stop > length) break;
      yield substring(start, stop);
      start = stop;
    }

    if (start < length) {
      yield substring(start);
    }
  }
}

extension SuperLogRecord on log.LogRecord {
  String toPrettyString([String? extraLines]) {
    // Only fixed categories and status codes can reach exported logs.
    final severity = level >= log.Level.SEVERE
        ? 'SEVERE'
        : level >= log.Level.WARNING
        ? 'WARNING'
        : 'INFO';
    final cause = error;
    final header = '[App][$severity] [$time]';
    if (cause is DioException) {
      final status = cause.response?.statusCode;
      final code = status != null && status >= 100 && status < 600
          ? ' $status'
          : '';
      return '$header network ${cause.type.name}$code';
    }
    return '$header ${cause == null ? "event" : "error"}';
  }
}

class LogConfig {
  // Null disables file logging; empty uses the default directory.
  String? logDirPath;

  int maxLogFiles;

  bool enableInDebugMode;

  FutureOrVoidCallback? body;

  DateFormat? dateFmt;

  String prefix;

  LogConfig({
    this.logDirPath,
    this.maxLogFiles = 10,
    this.enableInDebugMode = false,
    this.body,
    this.dateFmt,
    this.prefix = "",
  }) {
    dateFmt ??= DateFormat("y-M-d");
  }
}

class SuperLogging {
  static final $ = log.Logger('logging');

  static late LogConfig config;

  static Future<void> main([LogConfig? appConfig]) async {
    appConfig ??= LogConfig();
    SuperLogging.config = appConfig;

    WidgetsFlutterBinding.ensureInitialized();

    appVersion ??= await getAppVersion();

    final enable = appConfig.enableInDebugMode || kReleaseMode;
    fileIsEnabled = enable && appConfig.logDirPath != null;

    if (fileIsEnabled) {
      await setupLogDir();
    }

    log.Logger.root.level = kDebugMode ? log.Level.ALL : log.Level.INFO;
    log.Logger.root.onRecord.listen(onLogRecord);

    if (!enable) {
      $.info("detected debug mode; file logging disabled.");
    }
    if (fileIsEnabled) {
      $.info("log file for today: $logFile with prefix ${appConfig.prefix}");
    }

    await appConfig.body?.call();
  }

  static Future onLogRecord(log.LogRecord rec) async {
    final str = rec.toPrettyString();
    printLog(str);

    if (fileIsEnabled) {
      fileQueueEntries.add('$str\n');
      if (fileQueueEntries.length == 1) {
        flushQueue();
      }
    }
  }

  static final _packagePrefix = RegExp(
    r'(?<![A-Za-z])(lib)?(?:vault|dbui)[_\-]|(?:Vault|Dbui)(?=[A-Z])',
  );

  /// The user can look at the logs, where the names of the shared packages would only confuse.
  static String withoutPackagePrefix(String text) =>
      text.replaceAllMapped(_packagePrefix, (match) => match[1] ?? '');

  static final Queue<String> fileQueueEntries = Queue();
  static bool isFlushing = false;

  static void flushQueue() async {
    if (isFlushing || logFile == null) {
      return;
    }
    isFlushing = true;
    final entry = fileQueueEntries.removeFirst();
    await logFile!.writeAsString(entry, mode: FileMode.append, flush: true);
    isFlushing = false;
    if (fileQueueEntries.isNotEmpty) {
      flushQueue();
    }
  }

  // Long logs are truncated unless chunked.
  // https://github.com/flutter/flutter/issues/22665
  static var logChunkSize = 800;

  static void printLog(String text) {
    text.chunked(logChunkSize).forEach(debugPrint);
  }

  static File? logFile;

  static bool fileIsEnabled = false;

  static Future<void> setupLogDir() async {
    var dirPath = config.logDirPath;

    if (dirPath == null || dirPath.isEmpty) {
      final root = await getApplicationSupportDirectory();
      dirPath = join(root.path, 'safe-diagnostics');
    }

    final dir = Directory(dirPath);
    await dir.create(recursive: true);

    final files = <File>[];
    final dates = <File, DateTime>{};

    await for (final file in dir.list()) {
      try {
        final date = config.dateFmt!.parse(basename(file.path));
        dates[file as File] = date;
        files.add(file);
      } on Exception catch (_) {}
    }
    final nowTime = DateTime.now();

    if (files.length > config.maxLogFiles) {
      files.sort(
        (a, b) => (dates[a] ?? nowTime).compareTo((dates[b] ?? nowTime)),
      );

      final extra = files.length - config.maxLogFiles;
      final toDelete = files.sublist(0, extra);

      for (final file in toDelete) {
        try {
          $.fine("deleting log file ${file.path}");
          await file.delete();
        } on Exception catch (_) {}
      }
    }

    logFile = File(
      join(dirPath, "${config.dateFmt!.format(DateTime.now())}.txt"),
    );
  }

  static String? appVersion;

  static Future<String> getAppVersion() async {
    final pkgInfo = await PackageInfo.fromPlatform();
    return "${pkgInfo.version}+${pkgInfo.buildNumber}";
  }
}
