import 'dart:math' as math;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/gestures.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:material_ui/material_ui.dart';

/// One page to work on. A finger draws, or whatever the tool does, and two fingers zoom.
///
/// Places are fractions of the page from its upper left corner.
class PageCanvas extends StatefulWidget {
  const PageCanvas({
    super.key,
    required this.images,
    required this.page,
    this.foreground,
    this.onCanvasDown,
    this.onDown,
    this.onMove,
    this.onUp,
    this.onCancel,
    this.onTap,
    this.onSwipe,
    this.bottom = 0,
  });

  final PageImages images;
  final int page;

  /// Drawn over the page, which is at the given place then.
  final Widget Function(BuildContext context, Rect page)? foreground;

  /// Null if a finger only moves the page.
  final void Function(Offset place)? onDown;

  /// Optional raw viewport coordinates for handles outside the page edge.
  /// With this callback, onMove also receives viewport coordinates.
  final void Function(Offset point, Rect bounds)? onCanvasDown;
  final void Function(Offset place)? onMove;
  final VoidCallback? onUp;

  /// A second finger came, so that the first one was not meant to draw.
  final VoidCallback? onCancel;
  final void Function(Offset place)? onTap;

  /// To the next page, or the one before.
  final void Function(int by)? onSwipe;

  /// Space that is covered by something.
  final double bottom;

  @override
  State<PageCanvas> createState() => _PageCanvasState();
}

class _PageCanvasState extends State<PageCanvas> {
  static const _margin = 16.0;

  final _fingers = <int, Offset>{};
  double _scale = 1;
  Offset _shift = Offset.zero;

  // Where two fingers were at first
  double _firstDistance = 1;
  double _firstScale = 1;
  Offset _anchor = Offset.zero;

  Offset? _down;
  bool _isDrawing = false;
  bool _hasMoved = false;
  double _sharpness = 1;
  Size _space = Size.zero;

  @override
  void didUpdateWidget(PageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      _scale = 1;
      _sharpness = 1;
      _shift = Offset.zero;
    }
  }

  Rect _fitted() {
    final size = widget.images.document.pages[widget.page];
    final free = Size(
      math.max(1, _space.width - 2 * _margin),
      math.max(1, _space.height - 2 * _margin - widget.bottom),
    );
    final scale = math.min(free.width / size.width, free.height / size.height);
    return Rect.fromCenter(
      center: Offset(_space.width / 2, _margin + free.height / 2),
      width: size.width * scale,
      height: size.height * scale,
    );
  }

  Rect _placed() {
    final fitted = _fitted();
    return Rect.fromCenter(
      center: fitted.center + _shift,
      width: fitted.width * _scale,
      height: fitted.height * _scale,
    );
  }

  Offset _onPage(Offset place) {
    final page = _placed();
    return Offset(
      ((place.dx - page.left) / page.width).clamp(0, 1),
      ((place.dy - page.top) / page.height).clamp(0, 1),
    );
  }

  /// Keeps the page in sight.
  void _limit() {
    final fitted = _fitted();
    final x = math.max(
      0.0,
      (fitted.width * _scale - (_space.width - 2 * _margin)) / 2,
    );
    final y = math.max(
      0.0,
      (fitted.height * _scale - (_space.height - 2 * _margin - widget.bottom)) /
          2,
    );
    _shift = Offset(_shift.dx.clamp(-x, x), _shift.dy.clamp(-y, y));
  }

  void _pinch() {
    final [a, b] = _fingers.values.take(2).toList();
    _firstDistance = math.max(1, (a - b).distance);
    _firstScale = _scale;
    final page = _placed();
    final middle = (a + b) / 2;
    _anchor = (middle - page.center) / _scale;
  }

  void _onDown(PointerDownEvent event) {
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length == 1) {
      _down = event.localPosition;
      _hasMoved = false;
      if (widget.onCanvasDown != null) {
        _isDrawing = true;
        widget.onCanvasDown!(event.localPosition, _placed());
      } else if (widget.onDown != null) {
        _isDrawing = true;
        widget.onDown!(_onPage(event.localPosition));
      }
    } else if (_fingers.length == 2) {
      if (_isDrawing) widget.onCancel?.call();
      _isDrawing = false;
      _down = null;
      _pinch();
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.localPosition;
    if (_down case final down?
        when (event.localPosition - down).distance > kTouchSlop) {
      _hasMoved = true;
    }
    if (_fingers.length >= 2) {
      final [a, b] = _fingers.values.take(2).toList();
      setState(() {
        _scale = (_firstScale * (a - b).distance / _firstDistance).clamp(1, 8);
        final middle = (a + b) / 2;
        _shift = middle - _anchor * _scale - _fitted().center;
        _limit();
      });
    } else if (_isDrawing) {
      widget.onMove?.call(
        widget.onCanvasDown == null
            ? _onPage(event.localPosition)
            : event.localPosition,
      );
    } else if (_scale > 1) {
      setState(() {
        _shift += event.localDelta;
        _limit();
      });
    }
  }

  void _onUp(PointerEvent event) {
    if (_fingers.remove(event.pointer) == null) return;
    if (_fingers.isNotEmpty) {
      if (_fingers.length >= 2) _pinch();
      return;
    }
    final down = _down;
    _down = null;
    if (_isDrawing) {
      _isDrawing = false;
      event is PointerCancelEvent
          ? widget.onCancel?.call()
          : widget.onUp?.call();
    } else if (down != null && _scale == 1 && _hasMoved) {
      final moved = event.localPosition - down;
      if (moved.dx.abs() > 50 && moved.dx.abs() > moved.dy.abs() * 1.4) {
        widget.onSwipe?.call(moved.dx < 0 ? 1 : -1);
      }
    }
    if (down != null && !_hasMoved && event is PointerUpEvent) {
      widget.onTap?.call(_onPage(event.localPosition));
    }
    // Drawn again once it stays like this
    final sharpness = _scale > 1.3 ? _scale.ceilToDouble() : 1.0;
    if (sharpness != _sharpness) setState(() => _sharpness = sharpness);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _space = constraints.biggest;
      final page = _placed();
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: page,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        boxShadow: Shadows.floating,
                      ),
                      child: PagePicture(
                        images: widget.images,
                        page: widget.page,
                        // The space it has is larger already.
                        sharpness: _sharpness / _scale,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.foreground != null) widget.foreground!(context, page),
          ],
        ),
      );
    },
  );
}

/// Which page is shown, with ways to the others.
class PagePager extends StatelessWidget {
  const PagePager({
    super.key,
    required this.page,
    required this.count,
    required this.onChanged,
    this.onAll,
  });

  final int page;
  final int count;
  final void Function(int page) onChanged;

  /// Shows all pages to choose from.
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    Widget button(String tooltip, List<List<dynamic>> icon, int to) =>
        IconButton(
          tooltip: tooltip,
          onPressed: to < 0 || to >= count ? null : () => onChanged(to),
          icon: HugeIcon(
            icon: icon,
            size: 20,
            strokeWidth: 2.2,
            color: to < 0 || to >= count
                ? colors.textLightest
                : colors.textBase,
          ),
        );
    return GlassSurface(
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(
              'Previous page',
              HugeIcons.strokeRoundedArrowLeft01,
              page - 1,
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${page + 1} / $count',
                  style: TextStyles.miniBold.copyWith(color: colors.textBase),
                ),
              ),
            ),
            button('Next page', HugeIcons.strokeRoundedArrowRight01, page + 1),
          ],
        ),
      ),
    );
  }
}
