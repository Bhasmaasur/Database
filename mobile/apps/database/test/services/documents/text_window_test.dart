import 'dart:convert';
import 'dart:typed_data';

import 'package:database/services/documents/document_stream.dart';
import 'package:database/services/documents/text_window.dart';
import 'package:flutter_test/flutter_test.dart';

class _Text implements DocumentStream {
  _Text(this.data);
  final Uint8List data;
  final reads = <int>[];
  @override
  int get size => data.length;
  @override
  Future<Uint8List> readAt(int offset, int count) async {
    reads.add(count);
    return Uint8List.sublistView(data, offset, offset + count);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('large text loads in sections and preserves split UTF-8', () async {
    final text = '${'a' * (256 * 1024 - 1)}📄more';
    final source = _Text(utf8.encode(text));
    final window = TextWindow();
    final first = await window.read(source, 0);
    expect(source.reads.single, lessThan(source.size));
    expect(window.hasNext(0), isTrue);
    expect(first.single + (await window.read(source, 1)).single, text);
    expect(window.hasNext(1), isFalse);
    expect(await window.read(source, 0), first);
  });
  test('UTF-16 sections keep endianness and surrogate pairs', () async {
    final text = '${'a' * (128 * 1024 - 2)}📄more';
    final bytes = ByteData(2 + text.length * 2)..setUint16(0, 0xfeff);
    for (var i = 0; i < text.length; i++) {
      bytes.setUint16(2 + i * 2, text.codeUnitAt(i));
    }
    final source = _Text(bytes.buffer.asUint8List());
    final window = TextWindow();
    expect(
      (await window.read(source, 0)).single +
          (await window.read(source, 1)).single,
      text,
    );
  });
}
