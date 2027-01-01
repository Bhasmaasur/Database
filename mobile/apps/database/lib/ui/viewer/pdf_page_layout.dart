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
       _tree = List.filled(pageSizes.length + 1, 0.0),
       _heights = List.filled(pageSizes.length, 0.0) {
    for (var i = 0; i < pageSizes.length; i++) {
      final height = contentWidth / _aspect(pageSizes[i]);
      _heights[i] = height;
      final node = i + 1;
      _tree[node] += height + gap;
      final parent = node + (node & -node);
      if (parent < _tree.length) _tree[parent] += _tree[node];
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
  // A Fenwick tree of page heights including the following gap. Build once
  // in linear time, then update a measured page or find a position in O(log n).
  final List<double> _tree;
  final List<double> _heights;
  List<double> get offsets => List.generate(pageCount + 1, pageTop);

  int get pageCount => pageSizes.length;

  double get contentHeight =>
      math.max(viewportHeight, pageTop(pageCount) - gap + bottomPadding);

  static double _aspect(Size size) {
    final aspect = size.width / size.height;
    return aspect.isFinite && aspect > 0 ? aspect : _fallbackAspect;
  }

  double pageTop(int index) {
    var sum = topInset;
    for (var node = index; node > 0; node -= node & -node) {
      sum += _tree[node];
    }
    return sum;
  }

  double pageHeight(int index) => _heights[index];

  /// Apply the actual page size, keeping the same point at the viewport top.
  double measured(int index, double top) {
    final before = pageHeight(index);
    final after = contentWidth / _aspect(pageSizes[index]);
    final delta = after - before;
    if (delta.abs() < .001) return 0;
    final fraction = ((top - pageTop(index)) / before).clamp(0.0, 1.0);
    _heights[index] = after;
    for (var i = index + 1; i < _tree.length; i += i & -i) {
      _tree[i] += delta;
    }
    return fraction * delta;
  }

  int pageAt(double y) {
    if (pageCount < 2) return 0;
    var low = 0;
    var top = topInset;
    for (var bit = 1 << (pageCount.bitLength - 1); bit > 0; bit >>= 1) {
      final next = low + bit;
      if (next < pageCount && top + _tree[next] <= y) {
        low = next;
        top += _tree[next];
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
