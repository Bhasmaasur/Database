import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The models that find the edges of a scanned page and read text in pictures. They come with the
/// app, and are copied to where the native code looks for them.
abstract final class BuiltInModels {
  static const cleanupName = 'cleanup-20m-v2.onnx';

  static Future<String> cleanupPath() async {
    try {
      final root = await install(const {cleanupName: cleanupName});
      return p.join(root, 'models', cleanupName);
    } on FileSystemException {
      // A low-storage phone may already have the smaller 1.9.8 model.
      const fallback = 'cleanup-1m-v1.onnx';
      final root = await install(const {fallback: fallback});
      return p.join(root, 'models', fallback);
    }
  }

  static const restoreName = 'watermark-v1.onnx';

  static Future<String> restorePath() async {
    final root = await install(const {restoreName: restoreName});
    return p.join(root, 'models', restoreName);
  }

  static const scanner = {
    'document_segmentation/document_segmentation_opt.onnx':
        'document_segmentation_opt.onnx',
  };

  static const textRecognition = {
    'ppocrv5_det_fixed_v1/det.onnx': 'det.onnx',
    'ppocrv5_cls_fixed_v1/cls.onnx': 'cls.onnx',
    'ppocrv5_rec_fixed_v1/rec.onnx': 'rec.onnx',
    'ppocrv5_dict/ppocrv5_dict.txt': 'ppocrv5_dict.txt',
  };

  /// Returns the directory to hand to the native code.
  static Future<String> install(Map<String, String> models) async {
    final support = await getApplicationSupportDirectory();
    final root = p.join(support.path, 'assets');
    // Refresh renamed graphs once on upgrade. Only mark the new revision
    // installed after both files have been replaced successfully.
    final revision = File(p.join(root, 'models', '.ocr-graph-v2'));
    final refresh = models.containsValue('det.onnx') &&
        models.containsValue('rec.onnx') &&
        !await revision.exists();
    for (final MapEntry(key: path, value: asset) in models.entries) {
      final target = File(p.join(root, 'models', path));
      final replace = refresh && (asset == 'det.onnx' || asset == 'rec.onnx');
      if (!replace && await target.exists()) continue;
      await target.parent.create(recursive: true);
      final data = await rootBundle.load('assets/models/$asset');
      // Renamed when complete, so that a crash cannot leave half a model.
      final partial = File('${target.path}.partial');
      try {
        await partial.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
        await partial.rename(target.path);
      } on FileSystemException {
        if (await partial.exists()) await partial.delete();
        rethrow;
      }
    }
    if (refresh) await revision.create();
    return root;
  }
}
