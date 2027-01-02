import "package:flutter/services.dart";

typedef PdfRead = Future<Uint8List> Function(int offset, int count);

class PdfPasswordRequiredException implements Exception {
  const PdfPasswordRequiredException();
}

class PdfPasswordIncorrectException implements Exception {
  const PdfPasswordIncorrectException();
}

class PdfPasswordUnsupportedException implements Exception {
  const PdfPasswordUnsupportedException();
}

class PdfException implements Exception {
  const PdfException(this.message);

  final String message;

  @override
  String toString() => "PdfException: $message";
}

class VaultPdfDocument {
  VaultPdfDocument._(
    this._id,
    this.pageSizes,
    this._source,
    this._initiallyMeasured,
  );
  final int _initiallyMeasured;
  final int? _source;
  final _measured = <int>{};

  /// Measure only pages entering the viewport. The others use page one's size.
  Future<bool> measure(int index) async {
    if (index < _initiallyMeasured || _measured.contains(index)) return false;
    final result = await VaultPdfRenderer._invoke<List<Object?>>('pageSize', {
      'id': _id,
      'page': index + 1,
    });
    final size = Size(result![0]! as double, result[1]! as double);
    _measured.add(index);
    if (pageSizes[index] == size) return false;
    pageSizes[index] = size;
    return true;
  }

  final int _id;
  final List<Size> pageSizes;

  int get pageCount => pageSizes.length;

  Future<Uint8List> render(
    int page, {
    required int width,
    required int height,
  }) async {
    final bytes = await VaultPdfRenderer._invoke<Uint8List>("render", {
      "id": _id,
      "page": page,
      "width": width,
      "height": height,
    });
    if (bytes == null) {
      throw PdfException("Page $page rendered nothing");
    }
    return bytes;
  }

  Future<void> close() {
    VaultPdfRenderer._sources.remove(_source);
    return VaultPdfRenderer._invoke<void>("close", {"id": _id});
  }
}

class VaultPdfRenderer {
  static const _channel = MethodChannel("io.dbui/pdf_renderer");

  static int _nextSource = 0;
  static final _sources = <int, PdfRead>{};

  static Future<Uint8List> _read(MethodCall call) async {
    final args = call.arguments as Map;
    final read = _sources[args['source']];
    if (call.method != 'read' || read == null) {
      throw PlatformException(code: 'closed');
    }
    try {
      return await read(args['offset'] as int, args['count'] as int);
    } catch (_) {
      throw PlatformException(code: 'read_failed');
    }
  }

  /// Android 8+ seekable, read-only source. No plaintext file is created.
  static Future<VaultPdfDocument> openRange({
    required int length,
    required PdfRead read,
    required int maxPages,
    String? password,
  }) async {
    if (length <= 0) throw const PdfException('Empty PDF');
    _channel.setMethodCallHandler(_read);
    final source = ++_nextSource;
    _sources[source] = read;
    try {
      return await _open(
        {'source': source, 'length': length},
        password,
        maxPages,
      );
    } catch (_) {
      _sources.remove(source);
      rethrow;
    }
  }

  static Future<VaultPdfDocument> open(
    String path, {
    String? password,
    required int maxPages,
    bool deferSizes = false,
  }) => _open(
    {"path": path, if (deferSizes) "deferSizes": true},
    password,
    maxPages,
  );

  /// Opens a document that is only in memory.
  static Future<VaultPdfDocument> openBytes(
    Uint8List bytes, {
    String? password,
    required int maxPages,
  }) => _open({"bytes": bytes}, password, maxPages);

  static Future<VaultPdfDocument> _open(
    Map<String, Object?> source,
    String? password,
    int maxPages,
  ) async {
    final reply = await _invoke<Map<Object?, Object?>>("open", {
      ...source,
      "password": password,
      "maxPages": maxPages,
    });
    final widths = (reply!["widths"]! as List).cast<double>();
    final heights = (reply["heights"]! as List).cast<double>();
    final count = reply['count'] as int? ?? widths.length;
    final sizes = count == 0
        ? <Size>[]
        : List<Size>.filled(count, Size(widths.first, heights.first));
    for (var i = 1; i < widths.length; ++i) {
      sizes[i] = Size(widths[i], heights[i]);
    }
    return VaultPdfDocument._(
      reply["id"]! as int,
      sizes,
      source['source'] as int?,
      widths.length,
    );
  }

  static Future<T?> _invoke<T>(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      switch (e.code) {
        case "password_required":
          throw const PdfPasswordRequiredException();
        case "password_incorrect":
          throw const PdfPasswordIncorrectException();
        case "password_unsupported":
          throw const PdfPasswordUnsupportedException();
        default:
          throw PdfException(e.message ?? e.code);
      }
    }
  }
}
