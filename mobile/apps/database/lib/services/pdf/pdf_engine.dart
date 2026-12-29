import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:vault_base/models/user_facing_error.dart';
import 'package:flutter/services.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// A PDF needs a password, or another one than it was given.
class PdfPasswordException implements Exception {
  final bool isWrong;

  const PdfPasswordException({required this.isWrong});
}

class PdfProblem implements UserFacingError {
  @override
  final String message;

  const PdfProblem(this.message);

  @override
  String toString() => message;
}

/// The phone's browser, which prints web pages and Word documents, does not answer.
class PdfBrowserSilent extends PdfProblem {
  const PdfBrowserSilent()
    : super("This phone's browser did not answer. Please try again.");
}

typedef PdfProgress = void Function(int done, int total);

/// Sizes of paper in points, 1/72 inch.
const a4 = ui.Size(595, 842);
const letter = ui.Size(612, 792);

/// Reads and changes PDF files with the phone's own copy of the MuPDF engine. No file leaves the
/// phone for it.
class PdfEngine {
  PdfEngine._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'progress') return;
      final news = call.arguments as Map;
      _jobs[news['job']]?.call(news['done'] as int, news['total'] as int);
    });
  }

  static final PdfEngine instance = PdfEngine._();
  static const _channel = MethodChannel('app.database.vault/pdf');
  static final _logger = Logger('PdfEngine');

  final _jobs = <int, PdfProgress>{};
  int _lastJob = 0;

  Future<OpenPdf> open(File file, {String? password}) async {
    final answer = await _ask<Map<Object?, Object?>>('open', {
      'path': file.path,
      'password': password,
    });
    final sizes = (answer!['pages']! as List).cast<double>();
    return OpenPdf._(
      file: file,
      password: password,
      id: answer['id']! as int,
      isEncrypted: answer['isEncrypted']! as bool,
      pages: [
        for (var i = 0; i < sizes.length; i += 2)
          ui.Size(sizes[i], sizes[i + 1]),
      ],
    );
  }

  /// Runs one of the tools of PdfTools.kt.
  Future<T> run<T>(
    String tool,
    Map<String, Object?> arguments, {
    PdfProgress? onProgress,
  }) async {
    final job = ++_lastJob;
    if (onProgress != null) _jobs[job] = onProgress;
    try {
      return await _ask<Object?>('run', {
            'tool': tool,
            'arguments': arguments,
            'job': job,
          })
          as T;
    } finally {
      _jobs.remove(job);
    }
  }

  /// Files that a PDF can hold: photos and PNG. Others are turned into one of them.
  Future<File> prepareImage(File file, {int longest = 4000}) async {
    final kind = p.extension(file.path).toLowerCase();
    if (const {'.jpg', '.jpeg', '.png'}.contains(kind)) return file;
    final target = File(newPdfPath('picture'));
    await _ask<void>('prepareImage', {
      'path': file.path,
      'out': target.path,
      'longest': longest,
    });
    return target;
  }

  /// Writes what [PagePrint] has laid out to a PDF. See TextPdf.kt.
  Future<File> compose(
    List<Map<String, Object?>> items, {
    Map<String, List<int>> icons = const {},
    String title = '',
    String font = 'sans',
    ui.Size paper = a4,
    double margin = 48,
    required String name,
  }) async {
    final target = File(newPdfPath(name));
    await target.parent.create(recursive: true);
    final drawn = <String, File>{};
    try {
      for (final MapEntry(key: icon, value: bytes) in icons.entries) {
        final file = File(newPdfPath('icon.png'));
        await file.parent.create(recursive: true);
        drawn[icon] = await file.writeAsBytes(bytes);
      }
      await _ask<Object?>('compose', {
        'items': items,
        'icons': {
          for (final MapEntry(:key, :value) in drawn.entries) key: value.path,
        },
        'title': title,
        'font': font,
        'paper': [paper.width, paper.height],
        'margin': margin,
        'out': target.path,
      });
    } finally {
      for (final file in drawn.values) {
        await deleteWorkingCopy(file);
      }
    }
    return target;
  }

  /// Writes a web page to a PDF with the phone's browser. See HtmlToPdf.kt.
  Future<File> write(
    String html, {
    Map<String, File> files = const {},
    ui.Size paper = a4,
    double margin = 56,
    bool waits = false,
    required String name,
  }) async {
    final target = File(newPdfPath(name));
    await target.parent.create(recursive: true);
    await _ask<Object?>('write', {
      'html': html,
      'files': {
        for (final MapEntry(:key, :value) in files.entries) key: value.path,
      },
      'paper': [paper.width, paper.height],
      'margins': [margin, margin, margin, margin],
      'waits': waits,
      'out': target.path,
    });
    return target;
  }

  static Future<T?> _ask<T>(
    String method,
    Map<String, Object?> arguments,
  ) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      _logger.info('$method: ${e.code}');
      throw switch (e.code) {
        'PASSWORD' => const PdfPasswordException(isWrong: false),
        'WRONG_PASSWORD' => const PdfPasswordException(isWrong: true),
        'PROBLEM' => PdfProblem(e.message ?? ''),
        'SILENT' => const PdfBrowserSilent(),
        'MEMORY' => const PdfProblem(
          'This is too large for the memory of this phone.',
        ),
        _ => const PdfProblem(
          'This file is damaged or of a kind that cannot be read.',
        ),
      };
    }
  }
}

/// A new file in the app's folder for temporary files, which is cleaned up by itself.
String newPdfPath(String name) => p.join(
  Configuration.instance.getTempDirectory(),
  'picked',
  const Uuid().v4(),
  name,
);

/// A PDF whose pages are shown.
class OpenPdf {
  final File file;
  final String? password;
  final bool isEncrypted;

  /// What is seen of every page, in points.
  final List<ui.Size> pages;
  final int _id;
  bool _isClosed = false;

  OpenPdf._({
    required this.file,
    required this.password,
    required this.isEncrypted,
    required this.pages,
    required int id,
  }) : _id = id;

  /// What every tool needs to read this file.
  Map<String, Object?> get source => {'path': file.path, 'password': password};

  Future<ui.Image> render(int page, {required int width}) async {
    if (_isClosed) throw StateError('closed');
    final answer = await PdfEngine._ask<Map<Object?, Object?>>('render', {
      'id': _id,
      'page': page,
      'width': width,
    });
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      answer!['pixels']! as Uint8List,
      answer['width']! as int,
      answer['height']! as int,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  /// The text of a page, and where each letter is in fractions of the page.
  Future<PageText> letters(int page) async {
    final answer = await PdfEngine._ask<Map<Object?, Object?>>('letters', {
      'id': _id,
      'page': page,
    });
    return PageText(
      answer!['text']! as String,
      (answer['places']! as List).cast<double>(),
    );
  }

  /// Where [text] is, by page.
  Future<Map<int, List<ui.Rect>>> search(String text) async {
    final found = (await PdfEngine._ask<List<Object?>>('search', {
      'id': _id,
      'text': text,
    }))!.cast<double>();
    final places = <int, List<ui.Rect>>{};
    for (var i = 0; i < found.length; i += 5) {
      places
          .putIfAbsent(found[i].toInt(), () => [])
          .add(
            ui.Rect.fromLTRB(
              found[i + 1],
              found[i + 2],
              found[i + 3],
              found[i + 4],
            ),
          );
    }
    return places;
  }

  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await PdfEngine._ask<void>('close', {'id': _id});
  }
}

class PageText {
  final String text;
  final List<double> _places;

  const PageText(this.text, this._places);

  bool get isEmpty => text.trim().isEmpty;

  ui.Rect placeOf(int index) => ui.Rect.fromLTRB(
    _places[index * 4],
    _places[index * 4 + 1],
    _places[index * 4 + 2],
    _places[index * 4 + 3],
  );

  /// The letter at a place, or the nearest one in reading order.
  int? nearest(ui.Offset place, {double reach = double.infinity}) {
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < text.length; i++) {
      if (text[i] == '\n') continue;
      final letter = placeOf(i);
      final dy = place.dy < letter.top
          ? letter.top - place.dy
          : place.dy > letter.bottom
          ? place.dy - letter.bottom
          : 0.0;
      final dx = place.dx < letter.left
          ? letter.left - place.dx
          : place.dx > letter.right
          ? place.dx - letter.right
          : 0.0;
      // The right line matters more than the right letter.
      final distance = dy * 4 + dx;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return bestDistance <= reach ? best : null;
  }

  /// One place for every line between two letters.
  List<ui.Rect> between(int from, int to) {
    final lines = <ui.Rect>[];
    ui.Rect? line;
    for (var i = from < to ? from : to; i <= (from < to ? to : from); i++) {
      if (text[i] == '\n') {
        if (line != null) lines.add(line);
        line = null;
        continue;
      }
      final letter = placeOf(i);
      line = line?.expandToInclude(letter) ?? letter;
    }
    if (line != null) lines.add(line);
    return lines;
  }
}
