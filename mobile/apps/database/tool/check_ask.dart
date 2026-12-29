import 'dart:io';
import 'package:database/services/workbench/passage_index.dart';

void main() {
  final model = Potion(
    File('assets/models/potion.bin').readAsBytesSync().buffer.asByteData(),
  );
  final index = PassageIndex(model);
  index.put(
    0,
    'Oranges grow on trees. This report describes plants and farming.',
  );
  index.put(1, 'Total payable\n4500');
  index.put(2, 'The automobile needs gasoline and regular maintenance.');
  index.put(3, 'चालान की राशि 4500 है।');
  index.put(4, 'The physician prescribed antibiotics at the hospital.');
  for (final (q, n) in [
    ('How much do I owe?', 2),
    ('What fuel does the car use?', 3),
    ('राशि', 4),
    ('What medicine did the doctor recommend?', 5),
  ]) {
    final a = index.answer(q);
    stdout.writeln('$q -> ${a.split("\n").first}');
    assert(a.startsWith('Page $n'));
  }
  assert(index.answer('4501').startsWith('No matching'));
  assert(index.answer('राशि').contains('4500'));
  final t = Stopwatch()..start();
  for (int i = 5; i < 505; i++) {
    index.put(i, 'An example page about history. ' * 100);
  }
  stdout.writeln('500 pages indexed in ${t.elapsedMilliseconds} ms');
  t.reset();
  assert(index.answer('What fuel does the car use?').startsWith('Page 3'));
  stdout.writeln('Next question in ${t.elapsedMilliseconds} ms');
}
