import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:database/services/workbench/office.dart';
import 'package:database/services/workbench/vector_art.dart';
import 'package:image/image.dart' as img;

const officeKinds = {
  '.docx',
  '.xlsx',
  '.pptx',
  '.odt',
  '.ods',
  '.odp',
  '.epub',
};
const studioPictures = {
  '.tiff',
  '.tif',
  '.tga',
  '.psd',
  '.pnm',
  '.ppm',
  '.pgm',
  '.pbm',
};

int studioLimit(String ext) {
  if (officeKinds.contains(ext) || studioPictures.contains(ext)) {
    return 16 * 1024 * 1024;
  }
  if (ext == '.svg' || ext == '.svgz' || ext == '.xml') return vectorLimit;
  return 2 * 1024 * 1024;
}

class StudioText {
  const StudioText(
    this.text, {
    required this.bom,
    this.utf16,
    required this.gzipEncoded,
    required this.drawing,
  });
  final String text;
  final bool bom;
  final Endian? utf16;
  final bool gzipEncoded;
  final bool drawing;

  Future<List<int>> encodeAsync(String edited) =>
      Isolate.run(() => encode(edited));

  List<int> encode(String edited) {
    if (utf16 case final order?) {
      final data = ByteData(2 + edited.length * 2)..setUint16(0, 0xfeff, order);
      for (var i = 0; i < edited.length; i++) {
        data.setUint16(2 + 2 * i, edited.codeUnitAt(i), order);
      }
      final bytes = data.buffer.asUint8List();
      return gzipEncoded ? gzip.encode(bytes) : bytes;
    }
    final bytes = utf8.encode(edited);
    final result = bom ? [239, 187, 191, ...bytes] : bytes;
    return gzipEncoded ? gzip.encode(result) : result;
  }
}

class StudioPicture {
  const StudioPicture(this.png);
  final Uint8List png;
}

/// Use the same bounded decoders for encrypted streams and local files.
/// Preserve access to the original bytes if decoding fails.
Future<Object> studioData(Uint8List bytes, String ext) => Isolate.run(() async {
  if (bytes.length > studioLimit(ext)) return 'bytes';
  try {
    if (officeKinds.contains(ext)) return OfficeFile(bytes, ext.substring(1));
    if (studioPictures.contains(ext)) {
      final decoder = img.findDecoderForNamedImage('file$ext')!;
      final info = decoder.startDecode(bytes);
      if (info == null ||
          info.width <= 0 ||
          info.height <= 0 ||
          info.width > 16384 ||
          info.height > 16384 ||
          info.width * info.height > 8000000) {
        return 'bytes';
      }
      final picture = decoder.decodeFrame(0);
      if (picture == null) return 'bytes';
      return StudioPicture(
        img.encodePng(img.bakeOrientation(picture), level: 1),
      );
    }
    final compressed =
        ext == '.svgz' ||
        (ext == '.svg' &&
            bytes.length >= 2 &&
            bytes[0] == 0x1f &&
            bytes[1] == 0x8b);
    final data = compressed ? await inflateSvg(bytes) : bytes;
    final buffer = ByteData.sublistView(data);
    final order = data.length < 2
        ? null
        : switch (buffer.getUint16(0)) {
            0xfffe => Endian.little,
            0xfeff => Endian.big,
            _ => null,
          };
    if (order != null && data.length.isOdd) return 'bytes';
    final text = order == null
        ? utf8.decode(data)
        : String.fromCharCodes([
            for (var i = 2; i < data.length; i += 2) buffer.getUint16(i, order),
          ]);
    if (text.contains('\x00')) return 'bytes';
    return StudioText(
      text,
      bom:
          data.length >= 3 &&
          data[0] == 239 &&
          data[1] == 187 &&
          data[2] == 191,
      utf16: order,
      gzipEncoded: compressed,
      drawing:
          ext == '.svg' ||
          ext == '.svgz' ||
          (ext == '.xml' && looksLikeVector(text)),
    );
  } catch (_) {
    return 'bytes';
  }
});
