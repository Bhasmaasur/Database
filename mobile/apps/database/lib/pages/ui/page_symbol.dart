import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The icons that the app draws itself: a tile in one colour, and on it a symbol of two layers, one
/// bright and one that light comes through.
///
/// A page keeps [id] as its icon. [emoji] stands for it in files for other apps.
enum PageSymbol {
  todo('✅', 'to-do check done list', Color(0xFF5BE584), Color(0xFF12A150)),
  journal('📔', 'journal diary book', Color(0xFFFFC163), Color(0xFFF07C12)),
  meeting('💬', 'meeting talk chat', Color(0xFFB79BFF), Color(0xFF6B3FF0)),
  lesson(
    '🎓',
    'class school study learn',
    Color(0xFF7FA6FF),
    Color(0xFF2B4FE3),
  ),
  travel('✈️', 'travel plane trip', Color(0xFF6FD6FF), Color(0xFF0A84F0)),
  recipe('🍲', 'recipe cook food', Color(0xFFFF9F85), Color(0xFFEF4430)),
  board('📋', 'tasks board project', Color(0xFF8E9BFF), Color(0xFF4A47E0)),
  money('💰', 'expenses money wallet', Color(0xFF55E0C2), Color(0xFF079A85)),
  habit('🌱', 'habits plant grow', Color(0xFFB5E64E), Color(0xFF4BA31A)),
  reading('📚', 'reading books read', Color(0xFFFF9BC4), Color(0xFFE22F78)),
  people('👥', 'contacts people team', Color(0xFFA9B6C9), Color(0xFF56657E)),
  calendar('📅', 'calendar date day', Color(0xFFFF8F8A), Color(0xFFE8323C)),
  clock('⏱️', 'clock time', Color(0xFFFFB45E), Color(0xFFF26A0F)),
  idea('💡', 'idea light bulb', Color(0xFFFFDE59), Color(0xFFF2A400)),
  goal('🎯', 'goal target aim', Color(0xFFFF8AA0), Color(0xFFDB2150)),
  home('🏠', 'home house', Color(0xFF7BD8FF), Color(0xFF1577E6)),
  work('💼', 'work job office', Color(0xFFD9A77B), Color(0xFF8F5527)),
  shopping('🛍️', 'shopping bag buy', Color(0xFFFFB07A), Color(0xFFEA5A1F)),
  health('❤️', 'health heart love', Color(0xFFFF8C9C), Color(0xFFF0284A)),
  photo('🖼️', 'photo picture', Color(0xFF8FE3E8), Color(0xFF1897A8)),
  music('🎵', 'music song', Color(0xFFFF8FD0), Color(0xFFC92BB0)),
  star('⭐', 'star favourite', Color(0xFFFFD45E), Color(0xFFEF9400)),
  secret('🔒', 'lock secret private', Color(0xFF9AA0AE), Color(0xFF3F4452)),
  idCard('🪪', 'document card identity', Color(0xFF8AB4FF), Color(0xFF3563D6));

  const PageSymbol(this.emoji, this.words, this.light, this.deep);

  static const _mark = 'symbol:';

  final String emoji;

  /// What it can be found by.
  final String words;
  final Color light;
  final Color deep;

  String get id => '$_mark$name';

  static PageSymbol? of(String icon) {
    if (!icon.startsWith(_mark)) return null;
    final name = icon.substring(_mark.length);
    for (final symbol in values) {
      if (symbol.name == name) return symbol;
    }
    // From a later version of the app
    return PageSymbol.idCard;
  }

  /// What the templates had before the app drew its own.
  static const _before = {
    'To-do list': ('✅', todo),
    'Journal': ('📔', journal),
    'Meeting notes': ('📝', meeting),
    'Class notes': ('🎓', lesson),
    'Travel plan': ('✈️', travel),
    'Recipe': ('🍲', recipe),
    'Tasks': ('📋', board),
    'Expenses': ('💰', money),
    'Habits': ('🌱', habit),
    'Reading list': ('📚', reading),
    'Contacts': ('👥', people),
  };

  /// The symbol for a page that was made from a template with an emoji, or [icon] as it is.
  static String upgrade(String icon, String title) => switch (_before[title]) {
    (final old, final symbol) when old == icon => symbol.id,
    _ => icon,
  };

  /// The icon of a note. Without one, or with one that notes had before, it is a symbol.
  static String ofNote(String? icon) => switch (icon) {
    null || '' || '💡' => idea.id,
    '📅' => calendar.id,
    '⏱️' => clock.id,
    _ => icon,
  };

  /// [icon] in a form that every app can show.
  static String asText(String icon) => of(icon)?.emoji ?? icon;
}

class SymbolTilePainter extends CustomPainter {
  const SymbolTilePainter(this.symbol);

  final PageSymbol symbol;

  @override
  bool shouldRepaint(SymbolTilePainter oldDelegate) =>
      oldDelegate.symbol != symbol;

  @override
  void paint(Canvas canvas, Size size) {
    // Everything below is on a tile of 100 by 100.
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100);
    const tile = Rect.fromLTWH(0, 0, 100, 100);
    final shape = RSuperellipse.fromRectAndRadius(
      tile,
      const Radius.circular(29),
    );
    final isFine = size.shortestSide >= 26;
    canvas
      ..drawRSuperellipse(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: const Alignment(-.35, -1),
            end: const Alignment(.35, 1),
            colors: [symbol.light, symbol.deep],
          ).createShader(tile),
      )
      ..save()
      ..clipRSuperellipse(shape)
      ..drawCircle(
        const Offset(26, -6),
        82,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  Colors.white.withValues(alpha: .34),
                  Colors.white.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCircle(center: const Offset(26, -6), radius: 82),
              ),
      );
    _draw(_Ink(canvas, symbol, isFine: isFine));
    canvas.restore();
    if (isFine) {
      canvas.drawRSuperellipse(
        shape.deflate(.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = LinearGradient(
            begin: const Alignment(-.6, -1),
            end: const Alignment(.6, 1),
            colors: [
              for (final alpha in [.62, .12, .03, .22])
                Colors.white.withValues(alpha: alpha),
            ],
            stops: const [0, .35, .7, 1],
          ).createShader(tile),
      );
    }
    canvas.restore();
  }

  void _draw(_Ink ink) {
    switch (symbol) {
      case PageSymbol.todo:
        ink
          ..back(_circle(58, 45, 25))
          ..front(_circle(45, 54, 25))
          ..line([
            const Offset(34.5, 55),
            const Offset(42, 62.5),
            const Offset(56, 46.5),
          ], 6.2);
      case PageSymbol.journal:
        ink
          ..back(_box(33, 23, 74, 73, 8))
          ..front(_box(26, 27, 67, 77, 8))
          ..fill(
            Path()
              ..moveTo(50, 27)
              ..lineTo(59.5, 27)
              ..lineTo(59.5, 47)
              ..lineTo(54.75, 42.6)
              ..lineTo(50, 47)
              ..close(),
          )
          ..line([const Offset(35, 58), const Offset(58, 58)], 4)
          ..line([const Offset(35, 66.5), const Offset(50, 66.5)], 4);
      case PageSymbol.meeting:
        ink
          ..back(_bubble(const Rect.fromLTRB(41, 23, 79, 53), isLeft: false))
          ..front(_bubble(const Rect.fromLTRB(21, 36, 66, 69), isLeft: true));
        for (final x in [32.5, 43.5, 54.5]) {
          ink.fill(_circle(x, 52.5, 3.5));
        }
      case PageSymbol.lesson:
        ink
          ..back(
            Path()
              ..moveTo(32, 50)
              ..lineTo(32, 64)
              ..cubicTo(37, 74, 63, 74, 68, 64)
              ..lineTo(68, 50)
              ..lineTo(50, 59)
              ..close(),
          )
          ..front(
            _soft([
              const Offset(50, 25),
              const Offset(86, 43),
              const Offset(50, 61),
              const Offset(14, 43),
            ], 4),
          )
          ..white([const Offset(78, 47), const Offset(78, 62)], 3.6)
          ..front(_circle(78, 65.5, 4.2));
      case PageSymbol.travel:
        ink
          ..back(_circle(43, 57, 24))
          ..front(_turned(_plane(), 45, const Offset(53, 43)));
      case PageSymbol.recipe:
        ink
          ..back(
            Path()
              ..addOval(
                Rect.fromCircle(center: const Offset(50, 36), radius: 16),
              )
              ..addOval(
                Rect.fromCircle(center: const Offset(33.5, 43), radius: 13.5),
              )
              ..addOval(
                Rect.fromCircle(center: const Offset(66.5, 43), radius: 13.5),
              ),
          )
          ..front(
            Path()
              ..moveTo(29, 47)
              ..cubicTo(38, 54, 44, 49, 50, 45)
              ..cubicTo(56, 49, 62, 54, 71, 47)
              ..lineTo(68, 72)
              ..quadraticBezierTo(67.5, 77, 62.5, 77)
              ..lineTo(37.5, 77)
              ..quadraticBezierTo(32.5, 77, 32, 72)
              ..close(),
          )
          ..line([const Offset(38, 67.5), const Offset(62, 67.5)], 4);
      case PageSymbol.board:
        ink
          ..back(_box(41.5, 26, 58.5, 62, 6.5))
          ..back(_box(62.5, 26, 79.5, 48, 6.5))
          ..front(_box(20.5, 26, 37.5, 76, 6.5))
          ..line([const Offset(26.5, 35), const Offset(31.5, 35)], 4)
          ..line([const Offset(26.5, 44), const Offset(31.5, 44)], 4)
          ..line([const Offset(26.5, 53), const Offset(31.5, 53)], 4);
      case PageSymbol.money:
        ink
          ..back(_turned(_box(29, 24, 69, 50, 5), -9, const Offset(49, 37)))
          ..front(_box(21, 37, 77, 75, 9))
          ..fill(_box(59, 49, 80, 63, 7))
          ..white([const Offset(67, 56), const Offset(67.01, 56)], 5.4);
      case PageSymbol.habit:
        ink
          ..white([const Offset(50, 78), const Offset(50, 52)], 5.2)
          ..back(
            Path()
              ..moveTo(50, 60)
              ..cubicTo(50, 42, 62, 33, 79, 34)
              ..cubicTo(80, 51, 69, 62, 50, 60)
              ..close(),
          )
          ..front(
            Path()
              ..moveTo(50, 53)
              ..cubicTo(51, 34, 38, 23, 19, 25)
              ..cubicTo(19, 43, 30, 56, 50, 53)
              ..close(),
          );
      case PageSymbol.reading:
        ink
          ..back(
            Path()
              ..moveTo(52, 33)
              ..cubicTo(60, 26, 71, 25, 78, 27.5)
              ..quadraticBezierTo(80, 28.3, 80, 31)
              ..lineTo(80, 66)
              ..quadraticBezierTo(80, 69.4, 76.6, 68.6)
              ..cubicTo(68, 66.6, 59, 68, 52, 74)
              ..close(),
          )
          ..front(
            Path()
              ..moveTo(48, 33)
              ..cubicTo(40, 26, 29, 25, 22, 27.5)
              ..quadraticBezierTo(20, 28.3, 20, 31)
              ..lineTo(20, 66)
              ..quadraticBezierTo(20, 69.4, 23.4, 68.6)
              ..cubicTo(32, 66.6, 41, 68, 48, 74)
              ..close(),
          )
          ..line([const Offset(27.5, 39), const Offset(40, 41.6)], 3.6)
          ..line([const Offset(27.5, 48), const Offset(40, 50.6)], 3.6)
          ..line([const Offset(27.5, 57), const Offset(35, 58.4)], 3.6);
      case PageSymbol.people:
        ink
          ..back(_person(const Offset(66, 37), .84))
          ..front(_person(const Offset(41, 36), 1));
      case PageSymbol.calendar:
        ink
          ..white([const Offset(37, 21), const Offset(37, 30)], 4.6)
          ..white([const Offset(63, 21), const Offset(63, 30)], 4.6)
          ..back(_box(23, 26, 77, 50, 9))
          ..front(
            Path()..addRRect(
              RRect.fromLTRBAndCorners(
                23,
                40,
                77,
                77,
                bottomLeft: const Radius.circular(9),
                bottomRight: const Radius.circular(9),
                topLeft: const Radius.circular(3),
                topRight: const Radius.circular(3),
              ),
            ),
          );
        for (final (x, y) in [
          (35.0, 51.5),
          (50.0, 51.5),
          (65.0, 51.5),
          (35.0, 65.0),
          (50.0, 65.0), //
        ]) {
          ink.fill(_circle(x, y, 3.7));
        }
      case PageSymbol.clock:
        ink
          ..back(_circle(50, 51, 30))
          ..front(_circle(50, 51, 23))
          ..line([
            const Offset(50, 37.5),
            const Offset(50, 51),
            const Offset(59, 57),
          ], 5);
      case PageSymbol.idea:
        ink
          ..front(
            Path()
              ..moveTo(41, 64)
              ..cubicTo(41, 55, 30, 53, 30, 40)
              ..cubicTo(30, 28, 39, 20, 50, 20)
              ..cubicTo(61, 20, 70, 28, 70, 40)
              ..cubicTo(70, 53, 59, 55, 59, 64)
              ..close(),
          )
          ..back(_box(41, 67.5, 59, 73.5, 3))
          ..back(_box(44.5, 76, 55.5, 81, 2.5))
          ..line([const Offset(50, 60), const Offset(50, 47)], 3.8)
          ..line([
            const Offset(43.5, 41),
            const Offset(50, 47),
            const Offset(56.5, 41),
          ], 3.8);
      case PageSymbol.goal:
        ink
          ..back(_circle(48, 53, 28))
          ..front(_circle(48, 53, 18))
          ..fill(_circle(48, 53, 7.5))
          ..white([const Offset(48, 53), const Offset(70, 31)], 4.6)
          ..front(
            _soft([
              const Offset(67, 34),
              const Offset(67, 26),
              const Offset(76, 17),
              const Offset(77, 24),
              const Offset(84, 25),
              const Offset(75, 34),
            ], 1.6),
          );
      case PageSymbol.home:
        ink
          ..back(_box(30, 43, 70, 76, 7))
          ..front(
            _soft([
              const Offset(50, 21),
              const Offset(82, 50),
              const Offset(69, 50),
              const Offset(69, 54),
              const Offset(31, 54),
              const Offset(31, 50),
              const Offset(18, 50),
            ], 4),
          )
          ..white([const Offset(50, 67), const Offset(50, 74)], 11);
      case PageSymbol.work:
        ink
          ..white([
            const Offset(39, 36), const Offset(39, 27), //
            const Offset(61, 27), const Offset(61, 36),
          ], 4.8)
          ..back(_box(20, 34, 80, 74, 9))
          ..front(
            Path()..addRRect(
              RRect.fromLTRBAndCorners(
                20,
                34,
                80,
                56,
                topLeft: const Radius.circular(9),
                topRight: const Radius.circular(9),
                bottomLeft: const Radius.circular(5),
                bottomRight: const Radius.circular(5),
              ),
            ),
          )
          ..fill(_box(45.5, 50, 54.5, 61, 3));
      case PageSymbol.shopping:
        ink
          ..back(
            _soft([
              const Offset(34, 31),
              const Offset(80, 31),
              const Offset(77, 70),
              const Offset(34, 70),
            ], 7),
          )
          ..front(
            Path()
              ..moveTo(27, 39)
              ..quadraticBezierTo(23.4, 39, 23, 43)
              ..lineTo(20.6, 71)
              ..quadraticBezierTo(20.2, 78, 27, 78)
              ..lineTo(61, 78)
              ..quadraticBezierTo(67.8, 78, 67.4, 71)
              ..lineTo(65, 43)
              ..quadraticBezierTo(64.6, 39, 61, 39)
              ..close(),
          )
          ..curve(
            Path()
              ..moveTo(33.5, 48)
              ..cubicTo(33.5, 62, 54.5, 62, 54.5, 48),
            4.4,
          );
      case PageSymbol.health:
        ink
          ..back(
            _turned(_heart(const Offset(60, 43), 21), 10, const Offset(60, 43)),
          )
          ..front(_heart(const Offset(46, 53), 27));
      case PageSymbol.photo:
        ink
          ..back(_box(29, 22, 81, 64, 8))
          ..front(_box(19, 32, 71, 76, 8))
          ..fill(_circle(33, 45.5, 5))
          ..fill(
            _soft([
              const Offset(25, 70),
              const Offset(38, 55),
              const Offset(45, 62),
              const Offset(54, 49),
              const Offset(65.5, 70),
            ], 2.4),
          );
      case PageSymbol.music:
        ink
          ..back(
            _turned(
              _ellipse(const Offset(64.5, 63.5), 10, 7.6),
              -18,
              const Offset(64.5, 63.5),
            ),
          )
          ..front(
            Path()
              ..moveTo(39, 32)
              ..quadraticBezierTo(39, 28.6, 42.3, 27.8)
              ..lineTo(70, 21.6)
              ..quadraticBezierTo(74, 20.8, 74, 25)
              ..lineTo(74, 36)
              ..lineTo(39, 44)
              ..close(),
          )
          ..white([const Offset(41.6, 36), const Offset(41.6, 70)], 5.2)
          ..white([const Offset(71.4, 30), const Offset(71.4, 62)], 5.2)
          ..front(
            _turned(
              _ellipse(const Offset(34.5, 71), 10, 7.6),
              -18,
              const Offset(34.5, 71),
            ),
          );
      case PageSymbol.star:
        ink
          ..back(_star(const Offset(61, 42), 23))
          ..front(_star(const Offset(45, 54), 29));
      case PageSymbol.secret:
        ink
          ..seen(
            Path()
              ..moveTo(36, 50)
              ..lineTo(36, 38)
              ..cubicTo(36, 19, 64, 19, 64, 38)
              ..lineTo(64, 50),
            7,
          )
          ..front(_box(26, 45, 74, 79, 10))
          ..fill(_circle(50, 59, 4.6))
          ..line([const Offset(50, 60), const Offset(50, 67.5)], 4);
      case PageSymbol.idCard:
        ink
          ..back(_box(26, 23, 83, 61, 8))
          ..front(_box(17, 33, 74, 73, 8))
          ..fill(_circle(31, 48, 5.6))
          ..fill(
            Path()
              ..moveTo(21.5, 64.5)
              ..cubicTo(22, 53.5, 40, 53.5, 40.5, 64.5)
              ..close(),
          )
          ..line([const Offset(48.5, 46.5), const Offset(65, 46.5)], 4)
          ..line([const Offset(48.5, 56), const Offset(59.5, 56)], 4);
    }
  }

  static Path _circle(double x, double y, double radius) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));

  static Path _ellipse(Offset at, double x, double y) =>
      Path()..addOval(Rect.fromCenter(center: at, width: 2 * x, height: 2 * y));

  static Path _box(double l, double t, double r, double b, double radius) =>
      Path()..addRSuperellipse(
        RSuperellipse.fromLTRBR(l, t, r, b, Radius.circular(radius)),
      );

  static Path _turned(Path path, double degrees, Offset around) =>
      path.transform(
        (Matrix4.translationValues(around.dx, around.dy, 0)
              ..rotateZ(degrees * math.pi / 180)
              ..multiply(Matrix4.translationValues(-around.dx, -around.dy, 0)))
            .storage,
      );

  /// A shape with corners that are a little round.
  static Path _soft(List<Offset> corners, double radius) {
    final path = Path();
    for (var i = 0; i < corners.length; i++) {
      final at = corners[i];
      final before = corners[(i - 1 + corners.length) % corners.length];
      final after = corners[(i + 1) % corners.length];
      Offset towards(Offset other) {
        final way = other - at;
        return at + way * math.min(.5, radius / way.distance);
      }

      final from = towards(before);
      final to = towards(after);
      if (i == 0) {
        path.moveTo(from.dx, from.dy);
      } else {
        path.lineTo(from.dx, from.dy);
      }
      path.quadraticBezierTo(at.dx, at.dy, to.dx, to.dy);
    }
    return path..close();
  }

  static Path _bubble(Rect box, {required bool isLeft}) {
    final foot = isLeft ? box.left + 13 : box.right - 13;
    final side = isLeft ? -1.0 : 1.0;
    return Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(box, const Radius.circular(12))),
      _soft([
        Offset(foot - 6, box.bottom - 4),
        Offset(foot + 6, box.bottom - 4),
        Offset(foot + side * 7, box.bottom + 9),
      ], 1.8),
    );
  }

  static Path _person(Offset head, double scale) => Path()
    ..addOval(Rect.fromCircle(center: head, radius: 11.5 * scale))
    ..moveTo(head.dx - 21 * scale, head.dy + 38 * scale)
    ..cubicTo(
      head.dx - 21 * scale,
      head.dy + 8 * scale,
      head.dx + 21 * scale,
      head.dy + 8 * scale,
      head.dx + 21 * scale,
      head.dy + 38 * scale,
    )
    ..quadraticBezierTo(
      head.dx + 21 * scale,
      head.dy + 41 * scale,
      head.dx + 18 * scale,
      head.dy + 41 * scale,
    )
    ..lineTo(head.dx - 18 * scale, head.dy + 41 * scale)
    ..quadraticBezierTo(
      head.dx - 21 * scale,
      head.dy + 41 * scale,
      head.dx - 21 * scale,
      head.dy + 38 * scale,
    )
    ..close();

  static Path _heart(Offset at, double half) {
    final (x, y) = (at.dx, at.dy);
    return Path()
      ..moveTo(x, y + half * .92)
      ..cubicTo(
        x - half * .5,
        y + half * .55,
        x - half,
        y + half * .12,
        x - half,
        y - half * .32,
      )
      ..cubicTo(
        x - half,
        y - half * .74,
        x - half * .7,
        y - half * .94,
        x - half * .47,
        y - half * .94,
      )
      ..cubicTo(
        x - half * .24,
        y - half * .94,
        x - half * .08,
        y - half * .8,
        x,
        y - half * .62,
      )
      ..cubicTo(
        x + half * .08,
        y - half * .8,
        x + half * .24,
        y - half * .94,
        x + half * .47,
        y - half * .94,
      )
      ..cubicTo(
        x + half * .7,
        y - half * .94,
        x + half,
        y - half * .74,
        x + half,
        y - half * .32,
      )
      ..cubicTo(
        x + half,
        y + half * .12,
        x + half * .5,
        y + half * .55,
        x,
        y + half * .92,
      )
      ..close();
  }

  static Path _star(Offset at, double radius) => _soft([
    for (var i = 0; i < 10; i++)
      at +
          Offset.fromDirection(
            -math.pi / 2 + i * math.pi / 5,
            i.isEven ? radius : radius * .5,
          ),
  ], radius * .13);

  /// Seen from above, flying up, with its middle at (53, 43).
  static Path _plane() {
    const x = 53.0, y = 43.0;
    final half = [
      const Offset(4.6, -20),
      const Offset(4.6, -7),
      const Offset(29, 9),
      const Offset(29, 15.5),
      const Offset(4.6, 8),
      const Offset(3.6, 20),
      const Offset(11, 26),
      const Offset(11, 30.5),
      const Offset(0, 27),
    ];
    return Path.combine(
      PathOperation.union,
      _soft([
        for (final point in half) point + const Offset(x, y),
        for (final point in half.reversed.skip(1))
          Offset(-point.dx, point.dy) + const Offset(x, y),
      ], 1.8),
      Path()..addOval(
        Rect.fromCenter(
          center: const Offset(x, y - 19),
          width: 9.2,
          height: 24,
        ),
      ),
    );
  }
}

class _Ink {
  const _Ink(this.canvas, this.symbol, {required this.isFine});

  final Canvas canvas;
  final PageSymbol symbol;
  final bool isFine;

  static const _tile = Rect.fromLTWH(0, 18, 100, 64);

  /// The layer that light comes through.
  Paint get _behind => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withValues(alpha: .66),
        Colors.white.withValues(alpha: .40),
      ],
    ).createShader(_tile);

  Paint get _bright => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white, Color.lerp(Colors.white, symbol.light, .20)!],
    ).createShader(_tile);

  Paint get _dark =>
      Paint()..color = Color.lerp(symbol.deep, symbol.light, .12)!;

  void _shadow(Path path, [double? width]) {
    if (!isFine) return;
    final paint = Paint()
      ..color = Color.lerp(
        symbol.deep,
        Colors.black,
        .35,
      )!.withValues(alpha: .34)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2);
    if (width != null) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
    }
    canvas.drawPath(path.shift(const Offset(0, 2.6)), paint);
  }

  static Path _along(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  static void _asLine(Paint paint, double width) => paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void back(Path path) => canvas.drawPath(path, _behind);

  void seen(Path path, double width) =>
      canvas.drawPath(path, _behind.._as(width));

  void front(Path path) {
    _shadow(path);
    canvas.drawPath(path, _bright);
  }

  void white(List<Offset> points, double width) {
    final paint = _bright;
    _asLine(paint, width);
    canvas.drawPath(_along(points), paint);
  }

  /// In the colour of the tile, on the bright layer.
  void fill(Path path) => canvas.drawPath(path, _dark);

  void line(List<Offset> points, double width) => curve(_along(points), width);

  void curve(Path path, double width) {
    final paint = _dark;
    _asLine(paint, width);
    canvas.drawPath(path, paint);
  }
}

extension on Paint {
  void _as(double width) => _Ink._asLine(this, width);
}
