import 'dart:math' as math;
import 'dart:typed_data';
import 'package:database/services/workbench/passage_index.dart';

typedef PrivateHit = ({String kind, int start, int end});
final _patterns = <String, RegExp>{
  'Email': RegExp(
    r'[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}',
    caseSensitive: false,
  ),
  'Phone': RegExp(
    r'(?<!\d)(?:\+?91[ .-]?)?[6-9]\d{4}[ .-]?\d{5}(?!\d)|(?<!\d)\+\d{1,3}[ -]\d{2,4}[ -]\d{3,4}[ -]\d{3,4}(?!\d)',
  ),
  'PAN': RegExp(r'\b[A-Z]{5}[0-9]{4}[A-Z]\b', caseSensitive: false),
  'Possible Aadhaar': RegExp(r'(?<!\d)[2-9]\d{3}[ -]?\d{4}[ -]?\d{4}(?!\d)'),
  'Long number': RegExp(r'(?<!\d)\d{4}(?:[ -]?\d{4}){3}(?!\d)'),
};
List<PrivateHit> privateHits(String text) {
  final normalized = text.replaceAllMapped(
    RegExp(r'[०-९]'),
    (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0x966 + 48),
  );
  final hits = <PrivateHit>[
    for (final e in _patterns.entries)
      for (final m in e.value.allMatches(normalized))
        (kind: e.key, start: m.start, end: m.end),
  ];
  hits.sort(
    (a, b) => a.start != b.start
        ? a.start.compareTo(b.start)
        : b.end.compareTo(a.end),
  );
  final unique = <PrivateHit>[];
  for (final h in hits) {
    if (unique.isEmpty || unique.last.end <= h.start) unique.add(h);
  }
  return unique;
}

String privacyReport(List<String> pages) {
  final byKind = <String, Set<int>>{};
  for (final (i, page) in pages.indexed) {
    for (final h in privateHits(page)) {
      (byKind[h.kind] ??= <int>{}).add(i + 1);
    }
  }
  if (byKind.isEmpty) {
    return 'No common contact or ID patterns detected in readable text.';
  }
  return [
    'Possible private information',
    for (final e in byKind.entries)
      '${e.key} · pages ${e.value.take(30).join(", ")}${e.value.length > 30 ? " …" : ""}',
  ].join('\n');
}

typedef Difference = ({
  int? before,
  int? after,
  String left,
  String right,
  bool uncertain,
});

class _Features {
  _Features(this.text, Potion? model) {
    final words = RegExp(
      r'[\p{L}\p{M}\p{N}]+',
      unicode: true,
    ).allMatches(text.toLowerCase()).take(384).map((m) => m[0]!).toList();
    terms = words.toSet();
    vector = model?.encode(words);
  }
  final String text;
  late final Set<String> terms;
  late final Float32List? vector;
  double similarity(_Features other) {
    if (text == other.text) return 1;
    final a = vector, b = other.vector;
    var semantic = 0.0;
    if (a != null && b != null) {
      for (int i = 0; i < a.length; i++) {
        semantic += a[i] * b[i];
      }
    }
    final total = terms.length + other.terms.length;
    if (total == 0) return 0;
    final overlap = 2 * terms.where(other.terms.contains).length / total;
    return math.max(overlap, .64 * semantic + .36 * overlap);
  }
}

/// Align pages in order, but only treat text as equal after an exact
/// comparison. Never hide a changed digit because the meanings are close.
List<Difference> differences(
  List<String> left,
  List<String> right,
  Potion? model,
) {
  final ws = RegExp(r'\s+');
  List<_Features> prepare(List<String> pages) => [
    for (final s in pages) _Features(s.replaceAll(ws, ' ').trim(), model),
  ];
  final a = prepare(left), b = prepare(right);
  final n = a.length, m = b.length;
  final result = <Difference>[];
  void emit(int? i, int? j) {
    final s = i == null ? '' : a[i].text, t = j == null ? '' : b[j].text;
    if (s == t && s.isNotEmpty) return;
    int k = 0;
    while (k < s.length && k < t.length && s[k] == t[k]) {
      k++;
    }
    String excerpt(String v) {
      final start = math.max(0, k - 45), end = math.min(v.length, k + 145);
      return '${start > 0 ? "…" : ""}${v.substring(start, end)}${end < v.length ? "…" : ""}';
    }

    result.add((
      before: i == null ? null : i + 1,
      after: j == null ? null : j + 1,
      left: excerpt(s),
      right: excerpt(t),
      uncertain: (i != null && s.isEmpty) || (j != null && t.isEmpty),
    ));
  }

  int i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i].text == b[j].text) {
      emit(i++, j++);
      continue;
    }
    double best = a[i].similarity(b[j]) + .14;
    int shift = 0;
    for (int k = 1; k <= 10; k++) {
      if (i + k < n && b[j].text.isNotEmpty) {
        final score = a[i + k].similarity(b[j]) - .018 * k;
        if (score > best && score > .58) {
          best = score;
          shift = k;
        }
      }
      if (j + k < m && a[i].text.isNotEmpty) {
        final score = b[j + k].similarity(a[i]) - .018 * k;
        if (score > best && score > .58) {
          best = score;
          shift = -k;
        }
      }
    }
    if (shift > 0) {
      for (int k = 0; k < shift; k++) {
        emit(i++, null);
      }
    } else if (shift < 0) {
      for (int k = 0; k > shift; k--) {
        emit(null, j++);
      }
    } else {
      emit(i++, j++);
    }
  }
  while (i < n) {
    emit(i++, null);
  }
  while (j < m) {
    emit(null, j++);
  }
  return result;
}
