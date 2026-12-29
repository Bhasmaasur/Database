import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's own PDF tools (PdfTools.kt), running on this computer.
///
/// PDF_HOST is a script that starts PdfHost.kt with the MuPDF library for this computer: build it
/// from MuPDF's source with `make java`, and compile PdfTools.kt and test/pdf_host/PdfHost.kt
/// against its libmupdf.jar and Gson.
class PdfHost {
  final Process _process;
  final StreamIterator<String> _answers;

  PdfHost._(this._process)
    : _answers = StreamIterator(
        _process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );

  static String? get script => Platform.environment['PDF_HOST'];

  static Future<PdfHost> start() async {
    final host = PdfHost._(await Process.start(script!, const []));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('app.database.vault/pdf'),
          host._answer,
        );
    return host;
  }

  void stop() => _process.kill();

  Future<void> _last = Future.value();

  Future<Object?> _answer(MethodCall call) async {
    final a = call.arguments as Map?;
    if (call.method == 'prepareImage') {
      await File(a!['path'] as String).copy(a['out'] as String);
      return null;
    }
    if (call.method == 'write') return _write(a!);
    if (call.method == 'compose') return _compose(a!);
    final before = _last;
    final done = Completer<void>();
    _last = done.future;
    await before;
    try {
      _process.stdin.writeln(
        jsonEncode({'method': call.method, 'arguments': a}),
      );
      await _process.stdin.flush();
      await _answers.moveNext();
      final answer = jsonDecode(_answers.current) as Map<String, dynamic>;
      if (answer['error'] case final String error) {
        // ignore: avoid_print
        print('PDF tools: $error ${answer['message']}');
        throw PlatformException(
          code: error,
          message: answer['message'] as String?,
        );
      }
      return _likeAndroid(answer['value']);
    } on PlatformException {
      rethrow;
    } catch (e, s) {
      // ignore: avoid_print
      print('PDF tools: $e $s');
      rethrow;
    } finally {
      done.complete();
    }
  }

  static Object? _likeAndroid(Object? value) => switch (value) {
    {'pixels': final String pixels} => {
      for (final MapEntry(:key, :value) in (value as Map).entries)
        key: key == 'pixels' ? base64Decode(pixels) : (value as num).toInt(),
    },
    Map() => {
      for (final MapEntry(:key, :value) in value.entries)
        key as Object: key == 'id'
            ? (value as num).toInt()
            : _likeAndroid(value),
    },
    List() when value.isNotEmpty && value.every((one) => one is num) =>
      Float64List.fromList([for (final one in value) (one as num).toDouble()]),
    _ => value,
  };

  /// Android sets the text. Here it is enough that the same words are there.
  static Future<Object?> _compose(Map<Object?, Object?> a) {
    final out = StringBuffer();
    void runs(Object? runs) {
      for (final run in (runs! as List).cast<Map<Object?, Object?>>()) {
        out.write(const HtmlEscape().convert(run['text'] as String? ?? ''));
      }
    }

    for (final item in (a['items']! as List).cast<Map<Object?, Object?>>()) {
      switch (item['kind']) {
        case 'text':
          out.write('<p>');
          runs(item['runs']);
          out.write('</p>');
        case 'table':
          out.write('<table>');
          for (final row in item['rows']! as List) {
            out.write('<tr>');
            for (final cell in row as List) {
              out.write('<td>');
              runs(cell);
              out.write('</td>');
            }
            out.write('</tr>');
          }
          out.write('</table>');
      }
    }
    return _write({...a, 'html': '$out'});
  }

  /// The browser is Android's. Here, MuPDF writes the page, which is good enough to go on with.
  static Future<Object?> _write(Map<Object?, Object?> a) async {
    final html = File('${a['out']}.html')
      ..writeAsStringSync(a['html']! as String);
    final result = await Process.run('python3', [
      '-c',
      '''
import sys, pymupdf
story = pymupdf.Story(html=open(sys.argv[1], encoding='utf-8').read())
writer = pymupdf.DocumentWriter(sys.argv[2])
page, more = pymupdf.Rect(0, 0, 595, 842), 1
while more:
    device = writer.begin_page(page)
    more, _ = story.place(page + (56, 56, -56, -56))
    story.draw(device)
    writer.end_page()
writer.close()
''',
      html.path,
      a['out']! as String,
    ]);
    if (result.exitCode != 0) throw StateError('${result.stderr}');
    return 1;
  }
}
