import 'dart:io';
import 'package:database/services/workbench/passage_index.dart';
import 'package:database/services/workbench/review.dart';

void main() {
  final model = Potion(
    File('assets/models/potion.bin').readAsBytesSync().buffer.asByteData(),
  );
  for (final engine in [model, null]) {
    final result = differences(
      ['Contract', 'Rent Rs. 4500', 'Signed by owner'],
      ['New cover', 'Contract', 'Rent Rs. 4600', 'Signed by owner'],
      engine,
    );
    assert(
      result.length == 2 &&
          result.first.before == null &&
          result.last.after == 3 &&
          result.last.left.contains('4500'),
    );
    assert(differences(['A', 'B', 'C'], ['A', 'C'], engine).single.before == 2);
    assert(differences(['line one\n  two'], ['line one two'], engine).isEmpty);
    assert(differences([''], [''], engine).single.uncertain);
    assert(differences(['राशि ८००'], ['राशि ९००'], engine).isNotEmpty);
  }
  assert(
    privateHits(
          'user@example.org ABCDE1234F ९८७६५४३२१० 2345 6789 0123',
        ).length ==
        4,
  );
  assert(privateHits('2026-10-31   Payment 500').isEmpty);
  assert(privateHits('4321 5678 1234 5678').single.kind == 'Long number');
  assert(!privacyReport(['a@example.org']).contains('@'));
}
