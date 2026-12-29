import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// WordPiece lookup with per-row int8 weights for Potion Base 8M.
class Potion {
  Potion(ByteData data) {
    final len = data.getUint32(0, Endian.little),
        rows = data.getUint32(4, Endian.little);
    final start = data.offsetInBytes + 8;
    final table = utf8.decode(data.buffer.asUint8List(start, len)).split('\n');
    _vocab = {for (final (i, word) in table.indexed) word: i};
    final offset = start + ((len + 3) ~/ 4) * 4;
    _scale = data.buffer.asFloat32List(offset, rows);
    _weights = data.buffer.asInt8List(offset + rows * 4, rows * 256);
  }
  late final Map<String, int> _vocab;
  late final Float32List _scale;
  late final Int8List _weights;
  Iterable<int> _pieces(String word) sync* {
    if (word.length > 64 || word.codeUnitAt(0) > 0x024f) return;
    final direct = _vocab[word];
    if (direct != null) {
      yield direct;
      return;
    }
    int start = 0;
    while (start < word.length) {
      int? found;
      int end = word.length;
      while (end > start) {
        found = _vocab[(start == 0 ? '' : '##') + word.substring(start, end)];
        if (found != null) break;
        end--;
      }
      if (found == null) return;
      yield found;
      start = end;
    }
  }

  Float32List encode(List<String> words) {
    final v = Float32List(256);
    for (final word in words) {
      for (final id in _pieces(word)) {
        final scale = _scale[id], offset = id * 256;
        for (var i = 0; i < 256; i++) {
          v[i] += scale * _weights[offset + i];
        }
      }
    }
    final norm = math.sqrt(v.fold<double>(0, (s, e) => s + e * e));
    if (norm > 0) {
      for (var i = 0; i < 256; i++) {
        v[i] /= norm;
      }
    }
    return v;
  }
}

class _Passage {
  _Passage(this.text, this.words, this.vector);
  final String text;
  final Set<String> words;
  final Float32List? vector;
}

/// A session-local index with stable page numbers, including unrecognized scans.
class PassageIndex {
  PassageIndex(this.model);
  final Potion? model;
  final _pages = <int, List<_Passage>>{};
  static final _token = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static const _stop = {
    'a',
    'of',
    'is',
    'in',
    'at',
    'it',
    'and',
    'the',
    'what',
    'when',
    'which',
    'how',
    'to',
    'are',
    'do',
    'does',
    'document',
    'this',
    'pdf',
    'my',
    'i',
    'was',
    'did',
    'please',
    'show',
    'me',
    'tell',
    'for',
    'from',
    'about',
    'on',
    'where',
    'can',
    'you',
    'who',
    'an',
    'there',
    'has',
    'be',
    'will',
    'by',
  };
  static List<String> _words(String s) => _token
      .allMatches(s.toLowerCase())
      .map((m) => m[0]!)
      .where((e) => !_stop.contains(e))
      .toList();
  void put(int page, String text) {
    final parts = <_Passage>[];
    final block = <String>[];
    var length = 0;
    void flush() {
      if (block.isEmpty) return;
      final chunk = block.join('\n'), words = _words(chunk);
      if (words.isNotEmpty) {
        parts.add(_Passage(chunk, words.toSet(), model?.encode(words)));
      }
      length = 0;
      block.clear();
    }

    for (final line in text.split(RegExp(r'\n+|(?<=[.!?।])\s+'))) {
      final clean = line.trim();
      for (var i = 0; i < clean.length;) {
        var end = math.min(i + 350, clean.length);
        if (end < clean.length) {
          final space = clean.lastIndexOf(' ', end);
          if (space > i + 150) end = space;
        }
        final part = clean.substring(i, end);
        if (length + part.length > 410 || length >= 155) flush();
        block.add(part);
        length += part.length;
        i = end;
      }
    }
    flush();
    _pages[page] = parts;
  }

  String answer(String question) {
    final q = question.toLowerCase().trim();
    final query = _words(q);
    final summary =
        RegExp(
          r'\b(summary|summarize|summarise|key points|highlights|overview)\b',
        ).hasMatch(q) ||
        q == 'what is this about';
    final words = query.toSet();
    if (RegExp(r'\b(how much|total|price|amount|payable)\b').hasMatch(q)) {
      words.addAll(['total', 'price', 'amount', 'payable', 'cost']);
    }
    if (q.startsWith('when')) words.addAll(['date', 'deadline', 'due']);
    if (q.startsWith('where')) words.addAll(['location', 'address']);
    final vector = model?.encode(query);
    final numbers = words.where((w) => RegExp(r'^\d+$').hasMatch(w)).toSet();
    final counts = <String, int>{};
    int size = 0;
    for (final page in _pages.values) {
      for (final p in page) {
        size++;
        for (final w in summary ? p.words : words) {
          if (summary || p.words.contains(w)) counts[w] = (counts[w] ?? 0) + 1;
        }
      }
    }
    final top = <(double, int, String)>[];
    for (final entry in _pages.entries) {
      for (final p in entry.value) {
        if (numbers.isNotEmpty && !p.words.containsAll(numbers)) continue;
        var score = 0.0;
        if (summary) {
          for (final w in p.words) {
            score += math.log(1 + counts[w]!);
          }
          score /= math.sqrt(10 + p.words.length);
        } else {
          double sim = 0;
          final v = p.vector;
          if (vector != null && v != null) {
            for (int i = 0; i < 256; i++) {
              sim += vector[i] * v[i];
            }
          }
          final matches = p.words.intersection(words);
          if (matches.isEmpty && sim < .29) continue;
          score = sim * 2.4;
          for (final key in matches) {
            score +=
                (query.contains(key) ? 0.65 : 0.33) *
                (1 + math.log((1 + size) / (1 + counts[key]!)) * .28);
          }
          if (p.text.toLowerCase().contains(q)) score += 2;
        }
        if (top.length >= 5 && score <= top.last.$1) continue;
        if (top.any((hit) => hit.$3 == p.text)) continue;
        top.add((score, entry.key, p.text));
        top.sort((a, b) => b.$1.compareTo(a.$1));
        if (top.length > 5) top.removeLast();
      }
    }
    if (top.isEmpty) {
      return 'No matching passage found. Try a name or phrase from the PDF.';
    }
    if (summary) top.sort((a, b) => a.$2.compareTo(b.$2));
    return top.map((r) => 'Page ${r.$2 + 1}\n${r.$3}').join('\n\n');
  }
}
