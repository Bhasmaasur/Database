import "package:flutter/services.dart";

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
  VaultPdfDocument._(this._id, this.pageSizes);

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

  Future<void> close() => VaultPdfRenderer._invoke<void>("close", {"id": _id});
}

class VaultPdfRenderer {
  static const _channel = MethodChannel("io.dbui/pdf_renderer");

  static Future<VaultPdfDocument> open(
    String path, {
    String? password,
    required int maxPages,
  }) => _open({"path": path}, password, maxPages);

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
    return VaultPdfDocument._(reply["id"]! as int, [
      for (var i = 0; i < widths.length; i++) Size(widths[i], heights[i]),
    ]);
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
