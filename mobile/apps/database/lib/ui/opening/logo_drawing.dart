import 'package:material_ui/material_ui.dart';

/// The one colour nearest to the logo's ground. Android shows it while the app starts, so the
/// opening can begin on it.
const logoGround = Color(0xFF0074FF);

/// Where a sheet of the logo is, and how far it is turned, in degrees.
class SheetPlace {
  final Offset middle;
  final double turn;

  const SheetPlace(this.middle, this.turn);

  static SheetPlace between(SheetPlace a, SheetPlace b, double t) => SheetPlace(
    a.middle + (b.middle - a.middle) * t,
    a.turn + (b.turn - a.turn) * t,
  );
}

/// Draws the logo: sheets of paper, fanned out, with a lock on the one in front. The shapes are
/// those of `art/make_art.py`.
abstract final class LogoDrawing {
  /// Of the whole logo with its ground, which is a square.
  static const size = 1024.0;
  static const middle = Offset(size / 2, size / 2);

  /// Of the sheets together.
  static const height = 618.0;

  /// How much larger the sheets are on the icon, and which point of them is in its middle.
  static const zoom = 1.3;
  static const zoomMiddle = Offset(521, 506);

  /// From the front to the back.
  static const places = [
    SheetPlace(Offset(456, 540), -8),
    SheetPlace(Offset(522, 502), 2),
    SheetPlace(Offset(582, 474), 12),
  ];
  static const _solid = [1.0, .78, .5];

  static const sheetSize = Size(444, 520);
  static const sheetCorner = 130.0;
  static const _gap = 10.0;

  static final Rect _sheet = Rect.fromCenter(
    center: Offset.zero,
    width: sheetSize.width,
    height: sheetSize.height,
  );

  /// A box whose corners start more softly than a circle does.
  static Path softBox(Rect box, double corner) {
    final k = corner * .36;
    final Rect(:left, :top, :right, :bottom) = box;
    return Path()
      ..moveTo(left + corner, top)
      ..lineTo(right - corner, top)
      ..cubicTo(right - k, top, right, top + k, right, top + corner)
      ..lineTo(right, bottom - corner)
      ..cubicTo(right, bottom - k, right - k, bottom, right - corner, bottom)
      ..lineTo(left + corner, bottom)
      ..cubicTo(left + k, bottom, left, bottom - k, left, bottom - corner)
      ..lineTo(left, top + corner)
      ..cubicTo(left, top + k, left + k, top, left + corner, top)
      ..close();
  }

  static Path sheet([double more = 0]) =>
      softBox(_sheet.inflate(more), sheetCorner + more);

  /// The lock, in the middle of its sheet. [opened] is how far the shackle is pulled out of it, from
  /// 0 to 1, with one of its ends free.
  static Path lock({double opened = 0}) {
    const width = 252.0, height = 190.0, corner = 40.0;
    const rise = 114.0, out = 86.0, inner = out - 44;
    const top = rise - (height + rise) / 2;
    final body = softBox(
      const Rect.fromLTWH(-width / 2, top, width, height),
      corner,
    );
    final up = 46 * opened;
    final bow = top - rise + out - up;
    final free = top + 20 - up;
    const held = top + 20;
    final shackle = Path()
      ..moveTo(-out, free)
      ..lineTo(-out, bow)
      ..arcToPoint(Offset(out, bow), radius: const Radius.circular(out))
      ..lineTo(out, held)
      ..lineTo(inner, held)
      ..lineTo(inner, bow)
      ..arcToPoint(
        Offset(-inner, bow),
        radius: const Radius.circular(inner),
        clockwise: false,
      )
      ..lineTo(-inner, free)
      ..close();
    return Path.combine(PathOperation.union, body, shackle);
  }

  static Matrix4 _to(SheetPlace place) => Matrix4.identity()
    ..translateByDouble(place.middle.dx, place.middle.dy, 0, 1)
    ..rotateZ(place.turn * 3.141592653589793 / 180);

  static Shader _downwards(Rect box, List<Color> colors, [List<double>? at]) =>
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
        stops: at,
      ).createShader(box);

  /// White at the top, with a little of the ground at the bottom.
  static Shader paper(Rect box) =>
      _downwards(box, const [Color(0xFFFFFFFF), Color(0xFFE9F2FF)]);

  static final _paper = paper(_sheet);
  static final _glass = [
    for (final solid in _solid)
      _downwards(_sheet, [
        Color.fromRGBO(255, 255, 255, solid),
        Color.fromRGBO(255, 255, 255, solid * .55),
      ]),
  ];

  /// The colours of the ground, from the top to the bottom of [box].
  static Shader ground(Rect box) => _downwards(
    box,
    const [Color(0xFF3AA8FF), Color(0xFF0A84FF), Color(0xFF0057F0)],
    const [0, .45, 1],
  );

  /// What the ground looks like through the lock, with the shadow on it.
  static const inLock = [Color(0xFF066AE2), Color(0xFF035BD6)];

  /// Paints the sheets behind the front one, each with a gap around those before it, and the shadow
  /// of the front one on them.
  static void paintBehind(
    Canvas canvas,
    List<SheetPlace> places, {
    double opacity = 1,
    double shadow = 1,
  }) {
    if (opacity > 0) {
      const all = Rect.fromLTRB(-4 * size, -4 * size, 5 * size, 5 * size);
      for (var i = 2; i > 0; i--) {
        canvas.save();
        for (final before in places.take(i)) {
          canvas.clipPath(
            Path()
              ..fillType = PathFillType.evenOdd
              ..addRect(all)
              ..addPath(sheet(_gap), Offset.zero, matrix4: _to(before).storage),
          );
        }
        canvas
          ..transform(_to(places[i]).storage)
          ..drawPath(
            sheet(),
            Paint()
              ..shader = _glass[i]
              ..color = Color.fromRGBO(0, 0, 0, opacity),
          )
          ..restore();
      }
    }
    if (shadow <= 0) return;
    canvas
      ..save()
      ..translate(0, 26)
      ..transform(_to(places.first).storage)
      ..drawPath(
        sheet(),
        Paint()
          ..color = const Color(0xFF002A8C).withValues(alpha: .32 * shadow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      )
      ..restore();
  }

  /// Paints the front sheet with [lock] cut out of it.
  static void paintFront(
    Canvas canvas,
    SheetPlace place, {
    Path? lock,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    canvas
      ..save()
      ..transform(_to(place).storage)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addPath(sheet(), Offset.zero)
          ..addPath(lock ?? LogoDrawing.lock(), Offset.zero),
        Paint()
          ..shader = _paper
          ..color = Color.fromRGBO(0, 0, 0, opacity),
      )
      ..restore();
  }
}
