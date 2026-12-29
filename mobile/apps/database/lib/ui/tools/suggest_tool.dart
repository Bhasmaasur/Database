import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:database/services/workbench/passage_index.dart';
import 'package:database/ui/tools/catalog.dart';
import 'package:database/ui/tools/pdf_tool.dart';

const _examples = <PdfTool, String>{
  PdfTool.merge: 'combine multiple documents together into one join',
  PdfTool.compress: 'shrink make smaller reduce file size attachment',
  PdfTool.split: 'separate extract individual pages range',
  PdfTool.erase: 'remove stamps watermarks links cleanup',
  PdfTool.redact: 'hide confidential personal information mask sensitive data',
  PdfTool.compare: 'changes differences revisions between two versions',
  PdfTool.organise: 'turn rotate sideways rearrange remove pages',
  PdfTool.protect: 'secure lock encrypt password',
  PdfTool.unprotect: 'unlock remove password protection',
  PdfTool.pdfToText: 'read scanned documents copy text pictures recognition',
  PdfTool.imageToPdf: 'convert photos pictures to document',
  PdfTool.sign: 'handwritten signature sign contract',
  PdfTool.repair: 'restore damaged broken corrupt document fix',
  PdfTool.invoice: 'tax bill customer receipt invoice',
  PdfTool.scan: 'camera scan paper document',
};
Future<List<ToolCard>> suggestTools(String query) async {
  final data = TransferableTypedData.fromList([
    await rootBundle.load('assets/models/potion.bin'),
  ]);
  final results = await Isolate.run(
    () => rankTools(Potion(data.materialize().asByteData()), query),
  );
  return [
    for (final t in results) ToolCard(t.title, [t]),
  ];
}

List<PdfTool> rankTools(Potion model, String query) {
  const skip = {
    'a',
    'an',
    'the',
    'in',
    'on',
    'can',
    'to',
    'of',
    'pdf',
    'please',
    'i',
    'my',
    'how',
    'me',
    'do',
    'is',
    'want',
    'this',
    'that',
    'and',
    'it',
    'for',
    'files',
    'file',
    'need',
    'help',
    'you',
    'with',
  };
  List<String> words(String s) => RegExp(r'[a-z0-9]+')
      .allMatches(s.toLowerCase())
      .map((m) => m[0]!)
      .where((w) => !skip.contains(w))
      .take(35)
      .toList();
  final q = words(query);
  if (q.isEmpty) return [];
  final queryVector = model.encode(q);
  final scores = <(PdfTool, double)>[];
  for (final t
      in Shelf.values.expand((s) => s.cards).expand((c) => c.commands)) {
    final labels = words(_examples[t] ?? '${t.title} ${aliases[t] ?? ""}');
    final vector = model.encode(labels);
    var score = 0.0;
    for (int i = 0; i < vector.length; i++) {
      score += vector[i] * queryVector[i];
    }
    score += .35 * q.where(labels.contains).length / q.length;
    if (score >= .32) scores.add((t, score));
  }
  scores.sort((a, b) => b.$2.compareTo(a.$2));
  return [
    for (final pair in scores.take(3))
      if (pair.$2 >= scores.first.$2 - .17) pair.$1,
  ];
}
