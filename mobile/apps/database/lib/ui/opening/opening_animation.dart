import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:database/ui/components/system_bars.dart';
import 'package:database/ui/opening/logo_drawing.dart';
import 'package:material_ui/material_ui.dart';

/// Runs once per foreground launch. A null child means the vault is loading.
class OpeningAnimation extends StatefulWidget {
  const OpeningAnimation({
    super.key,
    required this.child,
    required this.onShown,
  });

  final Widget? child;
  final VoidCallback onShown;
  static const duration = Duration(milliseconds: 750);

  @override
  State<OpeningAnimation> createState() => _OpeningAnimationState();
}

class _OpeningAnimationState extends State<OpeningAnimation>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: OpeningAnimation.duration,
    animationBehavior: AnimationBehavior.preserve,
  );

  bool _started = false;
  bool _skip = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _skip = true;
    _advance();
  }

  @override
  void didUpdateWidget(OpeningAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child == null && widget.child != null) _advance();
  }

  void _advance() {
    if (_done) return;
    if (_skip) {
      _time.value = LogoOpening.complete;
      if (widget.child != null) _finish();
      return;
    }
    if (!_started) {
      _started = true;
      _time.animateTo(LogoOpening.complete).then((_) => _advance());
    } else if (!_time.isAnimating && widget.child != null) {
      // On slow starts the complete logo rests here without ticking.
      _time.forward().then((_) => _finish());
    }
  }

  void _finish() {
    if (!mounted || _done) return;
    setState(() => _done = true);
    // Keep biometric prompts behind the first unobscured frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown();
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: !_done,
        child: widget.child ?? const SizedBox.expand(),
      ),
      if (!_done)
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBarsOn(context, const Color(0xFF0057F0), isDark: true),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _skip = true;
              _advance();
            },
            excludeFromSemantics: true,
            child: RepaintBoundary(
              child: CustomPaint(painter: LogoOpening(_time)),
            ),
          ),
        ),
    ],
  );
}

/// The pictures of the opening, for a time from 0 to 1.
class LogoOpening extends CustomPainter {
  /// When the logo is complete, and when the app begins to show in its front sheet.
  static final complete = _at(420);
  static final reveal = _at(540);

  final ValueListenable<double> time;

  LogoOpening(this.time) : super(repaint: time);

  static double _at(num milliseconds) =>
      milliseconds / OpeningAnimation.duration.inMilliseconds;

  /// How far a movement is that lasts from [from] to [to] milliseconds.
  double _step(num from, num to, [Curve curve = Curves.linear]) =>
      curve.transform(
        ((time.value - _at(from)) / (_at(to) - _at(from))).clamp(0.0, 1.0),
      );

  /// Goes a little too far and comes back.
  static const _land = Cubic(.2, 1.3, .4, 1);

  /// They begin as one sheet that stands straight.
  static const _together = SheetPlace(LogoDrawing.middle, 0);

  static final _closedLock = LogoDrawing.lock();
  static final _openLock = LogoDrawing.lock(opened: 1);

  @override
  void paint(Canvas canvas, Size size) {
    if (time.value >= 1 || size.isEmpty) return;
    final screen = Offset.zero & size;
    final unit = min(size.shortestSide * .47, 215.0) / LogoDrawing.height;
    final places = [
      for (final (i, place) in LogoDrawing.places.indexed)
        SheetPlace.between(
          _together,
          place,
          _step(65 + 20 * i, 325 + 20 * i, _land),
        ),
    ];
    final visible = _step(0, 100, Curves.easeOut);
    final opening = _step(445, 540, _land);
    final lock = opening == 0
        ? _closedLock
        : opening == 1
        ? _openLock
        : LogoDrawing.lock(opened: opening);
    // Lands on the sheet as if it was put there.
    final locked = _step(175, 370, _land);

    final toScreen = Matrix4.identity()
      ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
      ..scaleByDouble(
        unit * (.82 + .18 * _step(0, 230, _land)),
        unit * (.82 + .18 * _step(0, 230, _land)),
        1,
        1,
      )
      ..translateByDouble(-LogoDrawing.middle.dx, -LogoDrawing.middle.dy, 0, 1);

    void paintGround() {
      final light = _step(0, 200, Curves.easeOut);
      if (light < 1) canvas.drawRect(screen, Paint()..color = logoGround);
      if (light <= 0) return;
      canvas.drawRect(
        screen,
        Paint()
          ..shader = LogoDrawing.ground(screen)
          ..color = Color.fromRGBO(0, 0, 0, light),
      );
    }

    if (time.value < reveal) {
      paintGround();
      canvas
        ..save()
        ..transform(toScreen.storage);
      LogoDrawing.paintBehind(
        canvas,
        places,
        opacity: _step(65, 145),
        shadow: visible,
      );
      LogoDrawing.paintFront(
        canvas,
        places.first,
        lock: lock.transform(
          Matrix4.diagonal3Values(locked, locked, 1).storage,
        ),
        opacity: visible,
      );
      canvas.restore();
      return;
    }

    // The front sheet stands up straight and grows until it is the screen.
    final grown = _step(540, 750, const Cubic(.45, 0, .12, 1));
    final front = places.first;
    final box = Rect.lerp(
      Rect.fromCenter(
        center: Offset.zero,
        width: LogoDrawing.sheetSize.width * unit,
        height: LogoDrawing.sheetSize.height * unit,
      ),
      Rect.fromCenter(
        center: Offset.zero,
        width: size.width + 2 * _over,
        height: size.height + 2 * _over,
      ),
      grown,
    )!;
    final corner =
        LogoDrawing.sheetCorner * unit * (1 - grown) + _lastCorner * grown;
    final place = Matrix4.identity()
      ..translateByDouble(
        size.width / 2 +
            (front.middle.dx - LogoDrawing.middle.dx) * unit * (1 - grown),
        size.height / 2 +
            (front.middle.dy - LogoDrawing.middle.dy) * unit * (1 - grown),
        0,
        1,
      )
      ..rotateZ(
        front.turn * pi / 180 * (1 - _step(540, 645, Curves.easeInOut)),
      );

    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(screen)
          // A little less than the sheet, or there would be a line between it and the ground.
          ..addPath(
            LogoDrawing.softBox(box.deflate(1.5), max(corner - 1.5, 0)),
            Offset.zero,
            matrix4: place.storage,
          ),
      );
    paintGround();
    canvas.transform(toScreen.storage);
    LogoDrawing.paintBehind(
      canvas,
      places,
      opacity: 1 - _step(540, 625),
      shadow: 1 - _step(540, 600),
    );
    canvas
      ..restore()
      ..save()
      ..transform(place.storage);

    // It turns from paper into the app.
    final paper = 1 - _step(580, 724, Curves.easeInOut);
    if (paper > 0) {
      canvas.drawPath(
        LogoDrawing.softBox(box, corner),
        Paint()
          ..shader = LogoDrawing.paper(box)
          ..color = Color.fromRGBO(0, 0, 0, paper),
      );
    }
    final ink = 1 - _step(540, 635, Curves.easeOut);
    if (ink > 0) {
      final grownLock = unit * (1 + .9 * grown);
      canvas
        ..scale(grownLock)
        ..drawPath(
          lock,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: LogoDrawing.inLock,
            ).createShader(const Rect.fromLTRB(-126, -152, 126, 152))
            ..color = Color.fromRGBO(0, 0, 0, ink),
        );
    }
    canvas.restore();
  }

  /// The sheet ends a little outside of the screen, so that its round corners cannot be seen.
  static const _over = 16.0;
  static const _lastCorner = 36.0;

  @override
  bool shouldRepaint(LogoOpening oldDelegate) => oldDelegate.time != time;
}
