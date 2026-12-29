import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:database/services/scanner/document_scanner_service.dart';
import 'package:database/services/scanner/scan_export.dart';
import 'package:database/services/scanner/scanner_models.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ScanSessionController extends ChangeNotifier {
  static const _pdfExtension = '.pdf';

  final _logger = Logger('ScanSessionController');
  final DocumentScannerService _service = DocumentScannerService.instance;
  final List<ScannedPage> _pages = [];
  final List<File> _exports = [];
  Future<void> _queue = Future.value();
  int _pendingCount = 0;
  bool _disposed = false;
  Object? _lastError;
  String? _fileName;

  List<ScannedPage> get pages => List.unmodifiable(_pages);
  int get pageCount => _pages.length;
  int get pendingCount => _pendingCount;
  bool get isProcessing => _pendingCount > 0;

  String? get fileName => _fileName;

  void ensureFileName(String fileName) {
    _fileName ??= fileName;
  }

  void renameFile(String baseName) {
    var cleaned = baseName.replaceAll(RegExp(r'[/\\]'), '').trim();
    if (cleaned.toLowerCase().endsWith(_pdfExtension)) {
      cleaned = cleaned
          .substring(0, cleaned.length - _pdfExtension.length)
          .trim();
    }
    if (cleaned.isEmpty) return;
    _fileName = '$cleaned$_pdfExtension';
    notifyListeners();
  }

  ScannedPage? get lastPage => _pages.isEmpty ? null : _pages.last;

  Object? takeLastError() {
    final error = _lastError;
    _lastError = null;
    return error;
  }

  Future<void> init() => _service.init();

  bool get isServiceReady => _service.isReady;

  Future<ScanQuad?> detectLiveYuv({
    required Uint8List y,
    required Uint8List u,
    required Uint8List v,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
    required int width,
    required int height,
    required int rotationDegrees,
  }) => _service.detectLiveYuv(
    y: y,
    u: u,
    v: v,
    yRowStride: yRowStride,
    uvRowStride: uvRowStride,
    uvPixelStride: uvPixelStride,
    width: width,
    height: height,
    rotationDegrees: rotationDegrees,
  );

  Future<ScanQuad?> detectLiveBgra(
    Uint8List bytes,
    int rowStride,
    int width,
    int height,
    int rotationDegrees,
  ) =>
      _service.detectLiveBgra(bytes, rowStride, width, height, rotationDegrees);

  void addCapture(Uint8List capturedJpeg, {ScanCaptureRegion? region}) {
    _pendingCount++;
    notifyListeners();
    _queue = _queue.then((_) async {
      try {
        final page = await _service.processCapture(
          capturedJpeg,
          region: region,
        );
        if (_disposed) {
          await _service.disposePage(page);
          return;
        }
        _pages.add(page);
      } catch (e, s) {
        _logger.severe('Failed to process capture', e, s);
        _lastError = e;
      } finally {
        _pendingCount--;
        if (!_disposed) notifyListeners();
      }
    });
  }

  Future<ScannedPage?> replaceCapture(
    String pageId,
    Uint8List capturedJpeg, {
    ScanCaptureRegion? region,
  }) {
    _pendingCount++;
    notifyListeners();
    final task = _queue.then<ScannedPage?>((_) async {
      try {
        final replacement = await _service.processCapture(
          capturedJpeg,
          region: region,
        );
        final index = _pages.indexWhere((page) => page.id == pageId);
        if (_disposed || index < 0) {
          await _service.disposePage(replacement);
          return null;
        }
        final previous = _pages[index];
        _pages[index] = replacement;
        notifyListeners();
        try {
          await _service.disposePage(previous);
        } catch (e) {
          _logger.warning('Failed to dispose replaced page', e);
        }
        return replacement;
      } catch (e, s) {
        _logger.severe('Failed to replace capture', e, s);
        _lastError = e;
        return null;
      } finally {
        _pendingCount--;
        if (!_disposed) notifyListeners();
      }
    });
    _queue = task.then((_) {});
    return task;
  }

  Future<void> waitForPending() async {
    while (_pendingCount > 0) {
      await _queue;
    }
  }

  Future<void> updatePage(
    String pageId, {
    ScanQuad? quad,
    int? rotationDegrees,
  }) async {
    final index = _pages.indexWhere((page) => page.id == pageId);
    if (index < 0) return;
    final updated = await _service.updatePage(
      _pages[index],
      quad: quad,
      rotationDegrees: rotationDegrees,
    );
    if (_disposed) {
      await _service.disposePage(updated);
      return;
    }
    _pages[index] = updated;
    notifyListeners();
  }

  Future<void> rotatePageClockwise(String pageId) async {
    final index = _pages.indexWhere((page) => page.id == pageId);
    if (index < 0) return;
    await updatePage(
      pageId,
      rotationDegrees: (_pages[index].rotationDegrees + 90) % 360,
    );
  }

  void reorderPage(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _pages.length) return;
    newIndex = newIndex.clamp(0, _pages.length - 1);
    if (newIndex == oldIndex) return;
    final page = _pages.removeAt(oldIndex);
    _pages.insert(newIndex, page);
    notifyListeners();
  }

  Future<void> deletePage(String pageId) async {
    final index = _pages.indexWhere((page) => page.id == pageId);
    if (index < 0) return;
    final page = _pages.removeAt(index);
    notifyListeners();
    await _service.disposePage(page);
  }

  Future<void> toggleLight(ScannedPage page) async {
    final next = page.enhanced
        ? page.copyWith(enhanced: false)
        : await _service.enhance(page);
    final i = _pages.indexOf(page);
    if (i < 0 || _disposed) return;
    _pages[i] = next;
    notifyListeners();
  }

  void splitBook(ScannedPage page, double? fold) {
    final i = _pages.indexOf(page);
    if (i < 0 || _disposed) return;
    _pages[i] = page.copyWith(fold: fold, resetFold: fold == null);
    notifyListeners();
  }

  Future<File> buildPdf() async {
    await waitForPending();
    final pages = List.of(_pages);
    final fileName = _fileName;
    if (fileName == null) {
      throw StateError('fileName has not been set');
    }
    final tmp = await getTemporaryDirectory();
    final dir = await Directory(
      p.join(tmp.path, 'document_scan'),
    ).create(recursive: true);
    final file = File(p.join(dir.path, fileName));
    try {
      await writeScan(file.path, [
        for (final page in pages)
          (
            path: (page.enhanced ? page.litRaster : page.processedJpeg).path,
            width: page.width,
            height: page.height,
            corrected: page.enhanced,
            split: page.fold,
          ),
      ]);
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
    _exports.add(file);
    return file;
  }

  Future<void> disposeSession() async {
    if (_disposed) return;
    _disposed = true;
    await waitForPending();
    for (final page in _pages) {
      try {
        await _service.disposePage(page);
      } catch (e) {
        _logger.warning('Failed to dispose page', e);
      }
    }
    _pages.clear();
    for (final file in _exports) {
      try {
        if (await file.exists()) await file.delete();
      } catch (e) {
        _logger.warning('Failed to delete export', e);
      }
    }
    _exports.clear();
    dispose();
  }
}
