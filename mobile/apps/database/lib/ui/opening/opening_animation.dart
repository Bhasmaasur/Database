import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:database/ui/components/system_bars.dart';
import 'package:database/ui/opening/logo_drawing.dart';
import 'package:material_ui/material_ui.dart';

/// Fans out the sheets of the logo when the app is opened, unlocks them, and lets the front one
/// become the app.
///
/// It begins on the plain colour that Android shows while the app starts, so there is no jump.
class OpeningAnimation extends StatefulWidget {
  final Widget child;

  /// The animation waits for this, by default until the app can be seen.
  final Future<void>? ready;

  const OpeningAnimation({super.key, required this.child, this.ready});

  static const duration = Duration(milliseconds: 1700);

  static final _shown = Completer<void>();

  /// Completes when the app is visible for the first time.
  static Future<void> get shown => _shown.future;

  @override
  State<OpeningAnimation> createState() => _OpeningAnimationState();
}

class _OpeningAnimationState extends State<OpeningAnimation>
    with SingleTickerProviderStateMixin {
  /// The app is still loading behind this, so some frames are late. The animation waits for them
  /// rather than leave a part out, but not for longer than this in all.
  static const _longestStep = Duration(milliseconds: 34);
  static const _patience = Duration(seconds: 4);

  /// The longest that Android's own start screen should still cover the app.
  static const _startScreenTime = Duration(milliseconds: 700);

  /// From 0 to 1.
  final _time = ValueNotifier<double>(0);
  late final _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  bool _isDone = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    await (widget.ready ?? _untilVisible());
    if (!mounted) return;
    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _time.value = LogoOpening.complete;
    }
    unawaited(_ticker.start());
  }

  static Future<void> _untilVisible() async {
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    try {
      await const MethodChannel(
        'app.database.vault/start_screen',
      ).invokeMethod<void>('waitUntilGone').timeout(_startScreenTime);
    } catch (_) {
      // Then there was none, or it is gone by now.
    }
  }

  void _onTick(Duration elapsed) {
    var step = elapsed - _last;
    _last = elapsed;
    if (step > _longestStep && elapsed < _patience) step = _longestStep;
    _time.value = min(
      1,
      _time.value +
          step.inMicroseconds / OpeningAnimation.duration.inMicroseconds,
    );
    if (_time.value >= LogoOpening.reveal &&
        !OpeningAnimation._shown.isCompleted) {
      OpeningAnimation._shown.complete();
    }
    if (_time.value >= 1) {
      _ticker.stop();
      setState(() => _isDone = true);
    }
  }

  void _skip() => _time.value = max(_time.value, LogoOpening.reveal);

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_isDone)
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBarsOn(context, const Color(0xFF0057F0), isDark: true),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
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
  static final complete = _at(960);
  static final reveal = _at(1240);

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

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    final unit = min(size.shortestSide * .47, 215.0) / LogoDrawing.height;
    final places = [
      for (final (i, place) in LogoDrawing.places.indexed)
        SheetPlace.between(
          _together,
          place,
          _step(250 + 45 * i, 760 + 45 * i, _land),
        ),
    ];
    final visible = _step(0, 180, Curves.easeOut);
    final lock = LogoDrawing.lock(opened: _step(1090, 1240, _land));
    // Lands on the sheet as if it was put there.
    final locked = _step(560, 860, _land);

    final toScreen = Matrix4.identity()
      ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
      ..scaleByDouble(
        unit * (.82 + .18 * _step(0, 480, _land)),
        unit * (.82 + .18 * _step(0, 480, _land)),
        1,
        1,
      )
      ..translateByDouble(-LogoDrawing.middle.dx, -LogoDrawing.middle.dy, 0, 1);

    void paintGround() {
      canvas.drawRect(screen, Paint()..color = logoGround);
      final light = _step(0, 420, Curves.easeOut);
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
        opacity: _step(230, 330),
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
    final grown = _step(1240, 1700, const Cubic(.45, 0, .12, 1));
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
        front.turn * pi / 180 * (1 - _step(1240, 1460, Curves.easeInOut)),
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
      opacity: 1 - _step(1240, 1420),
      shadow: 1 - _step(1240, 1360),
    );
    canvas
      ..restore()
      ..save()
      ..transform(place.storage);

    // It turns from paper into the app.
    final paper = 1 - _step(1340, 1620, Curves.easeInOut);
    if (paper > 0) {
      canvas.drawPath(
        LogoDrawing.softBox(box, corner),
        Paint()
          ..shader = LogoDrawing.paper(box)
          ..color = Color.fromRGBO(0, 0, 0, paper),
      );
    }
    final ink = 1 - _step(1240, 1440, Curves.easeOut);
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
