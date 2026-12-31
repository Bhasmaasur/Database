import 'dart:math' as math;
import 'dart:ui';

/// Geometry shared by the signing canvas and the PDF stamp writer.
/// Centres are fractions of each axis, both dimensions are in page widths.
class SignaturePlacement {
  final double _aspect;
  final double shape;
  Offset _anchor;
  double _preferredWidth;
  int degrees = 0;

  SignaturePlacement(Size page, this.shape, this._anchor)
    : _aspect = page.height / page.width,
      _preferredWidth = math.min(.34, .16 / shape);

  double get radians => (degrees % 360) * math.pi / 180;

  Offset rotate(Offset v) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Offset(c * v.dx - s * v.dy, s * v.dx + c * v.dy);
  }

  // Bounding box per unit of ink width, in fractions of each page axis.
  Offset get _extent {
    final c = math.cos(radians).abs();
    final s = math.sin(radians).abs();
    return Offset(c + s * shape, (s + c * shape) / _aspect);
  }

  double get _limit => 1 / math.max(_extent.dx, _extent.dy);

  // Fit temporarily during a turn. Returning to the initial angle restores
  // the user's size and position even for ink placed against a page edge.
  double get width => math.min(_preferredWidth, _limit);
  Offset get middle {
    final half = _extent * (width / 2);
    final x = math.min(.5, half.dx);
    final y = math.min(.5, half.dy);
    return Offset(_anchor.dx.clamp(x, 1 - x), _anchor.dy.clamp(y, 1 - y));
  }

  void move(Offset delta) {
    _anchor = middle + delta;
    _anchor = middle;
  }

  void resize(Offset deltaInPageWidths) {
    final diagonal = rotate(Offset(1, shape));
    final change =
        (diagonal.dx * deltaInPageWidths.dx +
            diagonal.dy * deltaInPageWidths.dy) /
        diagonal.distanceSquared;
    final before = width;
    final center = middle;
    final maxWidth = math.min(.95, _limit);
    _preferredWidth = (before + change).clamp(math.min(before, .08), maxWidth);
    final shift = diagonal * ((_preferredWidth - before) / 2);
    _anchor = center + Offset(shift.dx, shift.dy / _aspect);
    _anchor = middle;
  }

  Map<String, Object> stamp(String path, int page) => {
    'image': path,
    'pages': [page],
    'x': middle.dx,
    'y': middle.dy,
    'width': width,
    'height': width * shape,
    'angle': degrees,
  };
}
