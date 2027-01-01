import 'dart:async';
import 'dart:collection';
import 'dart:core';
import 'dart:io';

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
    // Allow only known component names and fixed labels. Never stringify
    // exceptions, server responses, stack traces, or free-form log messages.
    const known = {
      'Vault',
      'DriveStore',
      'FileDownloader',
      'FileUploader',
      'Configuration',
      'AppLock',
      'WorkingCopies',
      'DriveAuth',
      'TelegramStore',
      'rust',
      'logging',
      'UserService',
      'PageStore',
      'DocumentServer',
      'PreviewService',
      'AppUpdates',
    };
    final component = known.contains(loggerName) ? loggerName : 'Application';
    final severity = level >= log.Level.SEVERE
        ? 'SEVERE'
        : level >= log.Level.WARNING
        ? 'WARNING'
        : 'INFO';
    final type = switch (error) {
      null => 'event',
      TimeoutException() => 'timeout',
      FileSystemException() => 'storage error',
      SocketException() => 'network error',
      FormatException() => 'format error',
      _ => 'operation failed',
    };
    return '[$component][$severity] [$time] $type';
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

    log.Logger.root.level = kDebugMode ? log.Level.ALL : log.Level.WARNING;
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
    if (kDebugMode) printLog(str);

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
    try {
      while (fileQueueEntries.isNotEmpty) {
        final batch = fileQueueEntries.join();
        fileQueueEntries.clear();
        await logFile!.writeAsString(batch, mode: FileMode.append);
      }
    } on FileSystemException {
      fileQueueEntries.clear();
    } finally {
      isFlushing = false;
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
      dirPath = join(root.path, 'safe_logs');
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
