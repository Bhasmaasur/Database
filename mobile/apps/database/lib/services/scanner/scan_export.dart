import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:database/services/scanner/pdf_writer.dart';

typedef ScanRaster = ({
  String path,
  int width,
  int height,
  double? split,
  bool corrected,
});

/// One physical raster per spread. The two page boxes reference the same
/// object, with separate translations. No re-encoding or resampling.
Future<void> writeScan(String output, List<ScanRaster> scans) =>
    Isolate.run(() => _write(output, scans));

void _write(String path, List<ScanRaster> scans) {
  final views = <(int, int, int)>[];
  for (final (i, scan) in scans.indexed) {
    if (scan.split case final at?) {
      final cut = (at * scan.width).round().clamp(1, scan.width - 1);
      views.add((i, 0, cut));
      views.add((i, cut, scan.width - cut));
    } else {
      views.add((i, 0, scan.width));
    }
  }
  final out = File(path).openSync(mode: FileMode.write);
  try {
    final startImages = 3 + 2 * views.length;
    final offsets = List<int>.filled(startImages + scans.length, 0);
    void emit(String text) => out.writeFromSync(latin1.encode(text));
    void obj(int n) {
      offsets[n] = out.positionSync();
      emit('$n 0 obj\n');
    }

    String f(double v) => v.toStringAsFixed(7);
    emit('%PDF-1.5\n%\xE2\xE3\xCF\xD3\n');
    obj(1);
    emit('<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
    obj(2);
    emit('<< /Type /Pages /Count ${views.length} /Kids [');
    for (int i = 0; i < views.length; i++) {
      emit('${3 + 2 * i} 0 R ');
    }
    emit('] >>\nendobj\n');
    for (final (i, (source, left, width)) in views.indexed) {
      final scan = scans[source];
      final size = PdfPageLayout.fromRaster(
        widthPixels: width,
        heightPixels: scan.height,
      );
      final unit = size.widthMm * 72 / 25.4 / width;
      final w = f(width * unit), h = f(scan.height * unit);
      final n = 3 + 2 * i;
      obj(n);
      emit(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] /Resources << /XObject << /PageImage ${startImages + source} 0 R >> >> /Contents ${n + 1} 0 R >>\nendobj\n',
      );
      final draw =
          'q\n0 0 $w $h re W n\n${f(unit * scan.width)} 0 0 $h ${f(-unit * left)} 0 cm\n/PageImage Do\nQ\n';
      obj(n + 1);
      emit('<< /Length ${draw.length} >>\nstream\n${draw}endstream\nendobj\n');
    }
    for (final (i, scan) in scans.indexed) {
      final input = File(scan.path).openSync();
      try {
        String color = '/DeviceRGB';
        if (!scan.corrected) {
          final info = JpegInfo.parse(input.readSync(262144));
          if (info.width != scan.width || info.height != scan.height) {
            throw const FormatException('Scan dimensions changed');
          }
          color = info.pdfColorSpace;
          input.setPositionSync(0);
        }
        obj(startImages + i);
        emit(
          '<< /Type /XObject /Subtype /Image /Width ${scan.width} /Height ${scan.height} /ColorSpace $color /BitsPerComponent 8 /Filter ${scan.corrected ? "/FlateDecode" : "/DCTDecode"} /Length ${input.lengthSync()} >>\nstream\n',
        );
        while (true) {
          final block = input.readSync(262144);
          if (block.isEmpty) break;
          out.writeFromSync(block);
        }
        emit('\nendstream\nendobj\n');
      } finally {
        input.closeSync();
      }
    }
    final xref = out.positionSync();
    emit('xref\n0 ${offsets.length}\n0000000000 65535 f \n');
    for (final offset in offsets.skip(1)) {
      emit('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    emit(
      'trailer\n<< /Size ${offsets.length} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
    );
    out.flushSync();
  } finally {
    out.closeSync();
  }
}
