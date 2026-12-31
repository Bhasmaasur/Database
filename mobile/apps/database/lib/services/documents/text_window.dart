import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:database/services/documents/document_stream.dart';

/// Keep just the current section's decoded text. Track boundaries so Back
/// reopens the same section without splitting a Unicode character.
class TextWindow {
  static const _limit = 256 * 1024;
  final _starts = [0];
  Endian? _order;

  bool hasNext(int page) => page + 1 < _starts.length;

  Future<List<String>> read(DocumentStream source, int page) async {
    final offset = _starts[page];
    final count = min(_limit + 4, source.size - offset);
    final bytes = await source.readAt(offset, count);
    final data = ByteData.sublistView(bytes);
    if (offset == 0 && count >= 2) {
      _order = switch (data.getUint16(0)) {
        0xfffe => Endian.little,
        0xfeff => Endian.big,
        _ => null,
      };
    }
    var end = count;
    final order = _order;
    if (count > _limit) {
      end = _limit;
      if (order == null) {
        while (end > _limit - 3 && bytes[end] & 0xc0 == 0x80) {
          end--;
        }
        if (bytes[end - 1] == 13 && bytes[end] == 10) end--;
      } else {
        final last = data.getUint16(end - 2, order);
        if ((last >= 0xd800 && last <= 0xdbff) ||
            (last == 13 && data.getUint16(end, order) == 10)) {
          end -= 2;
        }
      }
      if (!hasNext(page)) _starts.add(offset + end);
    }
    final text = order == null
        ? utf8.decode(
            Uint8List.sublistView(bytes, 0, end),
            allowMalformed: true,
          )
        : String.fromCharCodes([
            for (var i = offset == 0 ? 2 : 0; i + 1 < end; i += 2)
              data.getUint16(i, order),
          ]);
    return const LineSplitter().convert(text);
  }
}
