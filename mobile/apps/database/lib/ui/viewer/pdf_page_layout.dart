import "dart:math" as math;
import "dart:ui";

import "package:dbui_components/dbui_components.dart";

class PdfPageLayout {
  PdfPageLayout({
    required this.pageSizes,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.topInset,
    required this.bottomPadding,
  }) : contentWidth = viewportWidth - horizontalPadding * 2,
       _offsets = List.filled(pageSizes.length + 1, topInset),
       _shifts = List.filled(pageSizes.length ~/ _block + 1, 0.0) {
    for (var i = 0; i < pageSizes.length; i++) {
      _offsets[i + 1] =
          _offsets[i] + contentWidth / _aspect(pageSizes[i]) + gap;
    }
  }

  static const horizontalPadding = Spacing.lg;
  static const gap = Spacing.md;
  static const _fallbackAspect = 1 / 1.414;

  final List<Size> pageSizes;
  final double viewportWidth;
  final double viewportHeight;
  final double topInset;
  final double bottomPadding;
  final double contentWidth;
  // A late page measurement changes only the remainder of its block
  // and one shift per following block, even in very long scanned books.
  static const _block = 128;
  final List<double> _offsets;
  final List<double> _shifts;

  List<double> get offsets => List.generate(pageCount + 1, pageTop);

  int get pageCount => pageSizes.length;

  double get contentHeight =>
      math.max(viewportHeight, pageTop(pageCount) - gap + bottomPadding);

  static double _aspect(Size size) {
    final aspect = size.width / size.height;
    return aspect.isFinite && aspect > 0 ? aspect : _fallbackAspect;
  }

  double pageTop(int index) => _offsets[index] + _shifts[index ~/ _block];

  double pageHeight(int index) => pageTop(index + 1) - pageTop(index) - gap;

  /// Apply the actual page size, keeping the same point at the viewport top.
  double measured(int index, double top) {
    final before = pageHeight(index);
    final after = contentWidth / _aspect(pageSizes[index]);
    final delta = after - before;
    if (delta.abs() < .001) return 0;
    final fraction = ((top - pageTop(index)) / before).clamp(0.0, 1.0);
    final nextBlock = index ~/ _block + 1;
    final stop = math.min(nextBlock * _block, _offsets.length);
    for (var i = index + 1; i < stop; i++) {
      _offsets[i] += delta;
    }
    for (var i = nextBlock; i < _shifts.length; i++) {
      _shifts[i] += delta;
    }
    return fraction * delta;
  }

  int pageAt(double y) {
    var low = 0, high = pageCount;
    while (low + 1 < high) {
      final middle = low + ((high - low) >> 1);
      if (pageTop(middle) <= y) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  int currentPage(double top, double bottom) {
    var best = pageAt(top);
    var bestFraction = -1.0;
    final last = pageAt(bottom);
    for (var index = best; index <= last; index++) {
      final height = pageHeight(index);
      final pageBottom = pageTop(index) + height;
      final visible =
          math.min(bottom, pageBottom) - math.max(top, pageTop(index));
      if (visible / height > bestFraction) {
        best = index;
        bestFraction = visible / height;
      }
    }
    return best;
  }

  (int, int) visibleRange(double top, double bottom, {int margin = 1}) {
    final first = math.max(0, pageAt(top) - margin);
    final last = math.min(pageCount - 1, pageAt(bottom) + margin);
    return (first, last);
  }

  double clampTranslationY(double y, double scale) =>
      y.clamp(viewportHeight - contentHeight * scale, 0.0);

  int renderWidth(
    int index, {
    required double pixelRatio,
    required int scale,
    required int maxPixels,
  }) {
    final wanted = contentWidth * pixelRatio * scale;
    final capped = math.sqrt(maxPixels * _aspect(pageSizes[index]));
    return math.max(1, math.min(wanted, capped).round());
  }

  int renderHeight(int index, int width) =>
      math.max(1, (width / _aspect(pageSizes[index])).round());

  static int zoomBucket(double scale, {required double maxScale}) =>
      scale.clamp(1.0, maxScale).ceil();
}
