import 'package:dbui_components/dbui_components.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:material_ui/material_ui.dart';

/// A folder in the app colour. The one for what is important is yellow, with a star.
class FolderGlyph extends StatelessWidget {
  const FolderGlyph({super.key, required this.type, this.width = 46});

  final CollectionType type;
  final double width;

  static const _important = Color(0xFFFFB20A);

  @override
  Widget build(BuildContext context) {
    final isImportant = type == CollectionType.favorites;
    final height = width * .83;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _FolderPainter(
          isImportant ? _important : context.componentColors.primary,
        ),
        child: isImportant
            ? Padding(
                padding: EdgeInsets.only(top: height * .3),
                child: Icon(
                  Icons.star_rounded,
                  size: width * .4,
                  color: Colors.white,
                ),
              )
            : null,
      ),
    );
  }
}

class _FolderPainter extends CustomPainter {
  const _FolderPainter(this.color);

  final Color color;

  /// The picture is drawn on a sheet of 48 by 40.
  static final _back = Path()
    ..moveTo(2, 9)
    ..quadraticBezierTo(2, 3, 8, 3)
    ..lineTo(17, 3)
    ..cubicTo(19.4, 3, 20.6, 3.7, 22, 5.2)
    ..lineTo(23.6, 6.9)
    ..cubicTo(24.6, 7.9, 25.6, 8.4, 27.2, 8.4)
    ..lineTo(40, 8.4)
    ..quadraticBezierTo(46, 8.4, 46, 14.4)
    ..lineTo(46, 31)
    ..quadraticBezierTo(46, 37, 40, 37)
    ..lineTo(8, 37)
    ..quadraticBezierTo(2, 37, 2, 31)
    ..close();
  static final _front = RRect.fromLTRBR(
    2,
    13.4,
    46,
    37,
    const Radius.circular(6),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 48, size.height / 40)
      ..drawPath(_back, Paint()..color = Color.lerp(color, Colors.black, .2)!)
      ..drawRRect(
        _front.shift(const Offset(0, -.9)),
        Paint()..color = Colors.black.withValues(alpha: .13),
      )
      ..drawRRect(
        _front,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(color, Colors.white, .32)!, color],
          ).createShader(_front.outerRect),
      );
  }

  @override
  bool shouldRepaint(_FolderPainter oldDelegate) => oldDelegate.color != color;
}
