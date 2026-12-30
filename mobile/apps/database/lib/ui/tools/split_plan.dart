/// Internally all page spans are zero based and end-exclusive. Keep spans
/// compact until the native assembler actually needs an output document.
typedef PageSpan = ({int start, int end});

class SplitPlan {
  SplitPlan._(this.pageCount, this._step, this._ranges);

  final int pageCount;
  final int? _step;
  final List<PageSpan> _ranges;
  int get count =>
      _step == null ? _ranges.length : (pageCount - 1) ~/ _step + 1;
  int get selectedPages => _step == null
      ? _ranges.fold<int>(0, (n, span) => n + span.end - span.start)
      : pageCount;

  factory SplitPlan.every(int pages, String input) {
    final raw = input.trim();
    final n = int.tryParse(raw);
    if (!RegExp(r'^[0-9]+$').hasMatch(raw) || n == null || n < 1 || n > pages) {
      throw FormatException('Enter a whole number from 1 to $pages.');
    }
    return SplitPlan._(pages, n, const []);
  }

  factory SplitPlan.custom(int pages, String input) {
    final spans = <PageSpan>[];
    final pattern = RegExp(r'^([0-9]+)(?:\s*[-–—]\s*([0-9]+))?$');
    for (final piece in input.split(',')) {
      final match = pattern.firstMatch(piece.trim());
      if (match == null) {
        throw const FormatException(
          'Use page numbers or ranges, e.g. 1-5, 7-8, 10.',
        );
      }
      final first = int.tryParse(match[1]!);
      final last = int.tryParse(match[2] ?? match[1]!);
      if (first == null ||
          last == null ||
          first < 1 ||
          last < 1 ||
          first > pages ||
          last > pages) {
        throw FormatException('Page numbers must be between 1 and $pages.');
      }
      if (first > last) {
        throw FormatException(
          'Start with the smaller page number, e.g. $last-$first.',
        );
      }
      spans.add((start: first - 1, end: last));
    }
    final ordered = spans.toList()..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < ordered.length; i++) {
      if (ordered[i].start < ordered[i - 1].end) {
        throw FormatException(
          'Page ${ordered[i].start + 1} is included twice.',
        );
      }
    }
    return SplitPlan._(pages, null, spans);
  }

  factory SplitPlan.at(int pages, Set<int> starts) {
    final points = [0, ...starts.where((p) => p > 0 && p < pages), pages]
      ..sort();
    return SplitPlan._(pages, null, [
      for (int i = 1; i < points.length; i++)
        (start: points[i - 1], end: points[i]),
    ]);
  }

  bool marked(int page) => _step == null
      ? _ranges.any((r) => page >= r.start && page < r.end)
      : page % _step == 0;

  Iterable<PageSpan> get spans sync* {
    final step = _step;
    if (step == null) {
      yield* _ranges;
    } else {
      for (int from = 0; from < pageCount; from += step) {
        yield (
          start: from,
          end: from + step > pageCount ? pageCount : from + step,
        );
      }
    }
  }

  Iterable<Iterable<int>> outputs({required bool merge}) sync* {
    Iterable<int> pages(PageSpan span) =>
        Iterable.generate(span.end - span.start, (i) => span.start + i);
    if (merge) {
      yield spans.expand(pages);
    } else {
      yield* spans.map(pages);
    }
  }
}
