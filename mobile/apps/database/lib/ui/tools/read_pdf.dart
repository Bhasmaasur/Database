import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:database/services/files/working_copies.dart';
import 'package:database/services/ocr/document_ocr.dart';
import 'package:database/services/pdf/pdf_engine.dart';

typedef PdfReading = ({
  List<String> text,
  List<Map<String, Object>> layers,
  int skipped,
});

typedef TextBatch = ({int total, List<(String, bool)> pages});

Future<TextBatch> readBatch(Map<String, Object?> source, int from) async {
  final report = File(newPdfPath('pages.txt'));
  try {
    await report.parent.create(recursive: true);
    await PdfEngine.instance.run<Object?>('local.readBatch', {
      ...source,
      'from': from,
      'report': report.path,
    });
    final rows = (await report.readAsString()).split('\u0000');
    if (rows.length < 2) {
      throw const PdfProblem('This PDF has no readable pages.');
    }
    return (
      total: int.parse(rows.first),
      pages: [
        for (final row in rows.skip(1))
          (row.substring(1).trim(), row.startsWith('1')),
      ],
    );
  } finally {
    await deleteWorkingCopy(report);
  }
}

/// One neural OCR session. Tesseract's English and Hindi LSTM models run first.
/// The existing PP-OCRv5 recognizer can recover low-confidence or sparse results.
class ScanReader {
  DocumentOcr? _backup;
  bool _available = true;
  Future<List<List<Object>>> lines(File image) async {
    final report = File('${image.path}.ocr');
    List<List<Object>> rows = [];
    if (_available) {
      try {
        await PdfEngine.instance.run<Object?>('local.recognize', {
          'image': image.path,
          'report': report.path,
        });
        final json = jsonDecode(await report.readAsString()) as List;
        rows = [for (final row in json) (row as List).cast<Object>()];
      } on Object {
        _available = false;
      } finally {
        await deleteWorkingCopy(report);
      }
    }
    if (rows.length >= 2 || rows.any((r) => (r[4] as String).length >= 15)) {
      return rows;
    }
    try {
      final result = await (_backup ??= DocumentOcr()).recognizeImageText(
        image.path,
      );
      final size = result.imageSize;
      if (size.isEmpty) return rows;
      final alt = <List<Object>>[];
      for (final b in result.blocks) {
        final r = b.boundingBox;
        if (!r.isFinite || r.isEmpty || b.text.trim().isEmpty) continue;
        alt.add([
          (r.left / size.width).clamp(0.0, 1.0),
          (r.top / size.height).clamp(0.0, 1.0),
          (r.right / size.width).clamp(0.0, 1.0),
          (r.bottom / size.height).clamp(0.0, 1.0),
          b.text.trim(),
        ]);
      }
      if (alt.length > rows.length &&
          !rows.any(
            (r) => RegExp(r'[\u0900-\u097f]').hasMatch(r[4] as String),
          )) {
        return alt;
      }
    } on Object {
      if (rows.isEmpty) rethrow;
    }
    return rows;
  }

  Future<void> close() async {
    _backup?.dispose();
    try {
      await PdfEngine.instance.run<Object?>('local.recognize', {'close': true});
    } on Object {
      /* native models unavailable */
    }
  }
}

String _normalized(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();

/// OCR an upright page in the same coordinate system as the preview.
Future<List<List<Object>>> scanLines(
  OpenPdf pdf,
  int index,
  ScanReader reader, {
  int longEdge = 2100,
}) async {
  final folder = File(newPdfPath('scan')).parent;
  try {
    await folder.create(recursive: true);
    final dpi = (72 * longEdge / pdf.pages[index].longestSide).round().clamp(
      24,
      340,
    );
    final paths = await PdfEngine.instance.run<List<Object?>>('toImages', {
      ...pdf.source,
      'out': folder.path,
      'name': 'scan',
      'dpi': dpi,
      'format': 'png',
      'pages': [index],
    });
    return await reader.lines(File(paths.single! as String));
  } finally {
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}

// Normalizing every page of a long document can block the UI isolate.
// Only return normalized strings for pages that actually need OCR.
Future<Map<int, String>> _ocrCandidates(
  List<String> text,
  List<bool> raster,
  bool forSearch,
) => Isolate.run(() {
  final candidates = <int, String>{};
  for (int i = 0; i < text.length; i++) {
    final plain = _normalized(text[i]);
    // Short selectable headers should not conceal a scanned page.
    if (!forSearch && plain.length >= (raster[i] ? 220 : 40)) continue;
    if (forSearch && !raster[i] && plain.length >= 100) continue;
    candidates[i] = plain;
  }
  return candidates;
});

Future<PdfReading> readPdf(
  OpenPdf pdf,
  PdfProgress progress, {
  bool forSearch = false,
  bool allowEmpty = false,
}) async {
  final text = <String>[], raster = <bool>[];
  try {
    while (text.length < pdf.pages.length) {
      final batch = await readBatch(pdf.source, text.length);
      if (batch.pages.isEmpty) throw const PdfProblem('No pages returned.');
      for (final (s, image) in batch.pages) {
        text.add(s);
        raster.add(image);
      }
    }
  } on Object {
    for (int i = text.length; i < pdf.pages.length; i++) {
      try {
        text.add((await pdf.letters(i)).text.trim());
      } on Object {
        text.add('');
      }
      raster.add(true);
    }
  }
  final layers = <Map<String, Object>>[];
  int failed = 0;
  ScanReader? reader;
  try {
    final candidates = await _ocrCandidates(text, raster, forSearch);
    for (final entry in candidates.entries) {
      final i = entry.key, plain = entry.value;
      progress(i + 1, text.length);
      try {
        final found = await scanLines(
          pdf,
          i,
          reader ??= ScanReader(),
          longEdge: forSearch ? 2420 : 2100,
        );
        final lines = <List<Object>>[];
        final sourceWords = plain.split(' ').toSet();
        for (final row in found) {
          final words = _normalized(row[4] as String);
          if (words.isEmpty || (' $plain ').contains(' $words ')) continue;
          final terms = words.split(' ');
          if (terms.length >= 5 &&
              terms.where(sourceWords.contains).length >= terms.length * .92) {
            continue;
          }
          lines.add(row);
        }
        if (lines.isNotEmpty) {
          layers.add({'page': i, 'lines': lines});
          text[i] = [
            if (text[i].isNotEmpty) text[i],
            for (final row in lines) row[4] as String,
          ].join('\n');
        } else if (plain.isEmpty) {
          failed++;
        }
      } on Object {
        failed++;
      }
    }
    progress(text.length, text.length);
  } finally {
    await reader?.close();
  }
  if (!allowEmpty && text.every((s) => s.isEmpty)) {
    throw const PdfProblem(
      'No readable text found. Check scan quality, page orientation and free space.',
    );
  }
  return (text: text, layers: layers, skipped: failed);
}
