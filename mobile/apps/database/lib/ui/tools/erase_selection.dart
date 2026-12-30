import 'dart:math' as math;

import 'package:flutter/widgets.dart';

Offset _turn(Offset d, double a) => Offset(
  d.dx * math.cos(a) - d.dy * math.sin(a),
  d.dx * math.sin(a) + d.dy * math.cos(a),
);

const _corners = [Offset(-1, -1), Offset(1, -1), Offset(1, 1), Offset(-1, 1)];
double _degrees(double d) => ((d + 180) % 360) - 180;

/// Centre and unrotated dimensions are relative to the displayed page.
/// Positive rotation is clockwise in physical page space, never unit-square space.
class EraseRegion {
  static const restore = 10;
  const EraseRegion(this.page, this.mode, this.box, [
    this.angle = 0,
    this.sourcePage = 0,
  ]);
  final int sourcePage;
  final int page;
  final int mode;
  final Rect box;
  final double angle;
  double get radians => angle * math.pi / 180;
  bool visible(int index) => page < 0 || page == index;
  List<num> get wire => [
    page,
    mode,
    box.center.dx,
    box.center.dy,
    box.width,
    box.height,
    angle,
    if (page < 0 && mode == 2) sourcePage,
  ];

  Rect placed(Rect pageRect) => Rect.fromCenter(
    center:
        pageRect.topLeft +
        Offset(box.center.dx * pageRect.width, box.center.dy * pageRect.height),
    width: box.width * pageRect.width,
    height: box.height * pageRect.height,
  );
  Offset corner(Rect rect, int index) {
    final sign = _corners[index];
    return rect.center +
        _turn(
          Offset(sign.dx * rect.width / 2, sign.dy * rect.height / 2),
          radians,
        );
  }

  Offset handle(Rect rect, Rect sheet) {
    final v = _turn(Offset(0, rect.height / 2 + 31), radians);
    final top = rect.center - v;
    return !sheet.deflate(9).contains(top) &&
            sheet.deflate(9).contains(rect.center + v)
        ? rect.center + v
        : top;
  }

  EraseRegion fit(Rect sheet, Rect rect, double degrees) {
    final a = degrees * math.pi / 180;
    final x = math.cos(a).abs(), y = math.sin(a).abs();
    final w = rect.width * x + rect.height * y,
        h = rect.width * y + rect.height * x;
    final scale = math.min(1.0, math.min(sheet.width / w, sheet.height / h));
    final dx = math.min(sheet.width, w * scale) * .5,
        dy = math.min(sheet.height, h * scale) * .5;
    final centre = rect.center - sheet.topLeft;
    final cx =
        (centre.dx - sheet.width / 2).clamp(
          -sheet.width / 2 + dx,
          sheet.width / 2 - dx,
        ) +
        sheet.width / 2;
    final cy =
        (centre.dy - sheet.height / 2).clamp(
          -sheet.height / 2 + dy,
          sheet.height / 2 - dy,
        ) +
        sheet.height / 2;
    return EraseRegion(
      page,
      mode,
      Rect.fromCenter(
        center: Offset(cx / sheet.width, cy / sheet.height),
        width: rect.width * scale / sheet.width,
        height: rect.height * scale / sheet.height,
      ),
      _degrees(degrees),
      sourcePage,
    );
  }
}

/// A gesture is one undo step. A second finger cancels it before zoom starts.
class EraseSelection {
  final regions = <EraseRegion>[];
  final _undo = <(int, EraseRegion?, EraseRegion?)>[];
  int? selected;
  int mode = 2;
  bool repeat = false;
  bool get canUndo => _undo.isNotEmpty;
  EraseRegion? get active => selected == null ? null : regions[selected!];
  EraseRegion? draft;
  Rect? _sheet;
  Offset? _down;
  EraseRegion? _original;
  int? _prior;
  int _drag = -1; // -1 move, 0..3 corner, 4 rotate
  int _page = 0;

  void _select(int? i) {
    selected = i;
    if (i != null) {
      mode = regions[i].mode;
      repeat = regions[i].page < 0;
    }
  }

  void changePage(int page) {
    cancel();
    _page = page;
    if (active?.visible(page) != true) _select(null);
  }

  void _record(int i, EraseRegion? old, EraseRegion? next) {
    if (old == next) return;
    _undo.add((i, old, next));
    if (_undo.length > 100) _undo.removeAt(0);
  }

  void undo() {
    cancel();
    if (_undo.isEmpty) return;
    final (i, before, after) = _undo.removeLast();
    if (before == null) {
      regions.removeAt(i);
      _select(null);
    } else {
      if (after == null) {
        regions.insert(i, before);
      } else {
        regions[i] = before;
      }
      _select(before.visible(_page) ? i : null);
    }
  }

  void remove() {
    final i = selected;
    if (i == null) return;
    _record(i, regions.removeAt(i), null);
    _select(null);
  }

  void _replace(EraseRegion next) {
    final i = selected!;
    _record(i, regions[i], next);
    regions[i] = next;
    _select(i);
  }

  void setMode(int value) {
    mode = value;
    final r = active;
    if (r != null && value != r.mode) {
      _replace(EraseRegion(r.page, value, r.box, r.angle, r.sourcePage));
    }
  }

  void setRepeat(bool value) {
    repeat = value;
    final r = active;
    if (r != null && value != (r.page < 0)) {
      _replace(EraseRegion(value ? -1 : _page, r.mode, r.box, r.angle, _page));
    }
  }

  void rotate(double angle, Size size) {
    final r = active;
    if (r == null || !angle.isFinite) return;
    final page = Offset.zero & size;
    _replace(r.fit(page, r.placed(page), angle));
  }

  void down(Offset point, Rect sheet) {
    cancel();
    _prior = selected;
    _down = point;
    _sheet = sheet;
    _drag = -1;
    final r = active;
    if (r != null) {
      final rect = r.placed(sheet);
      if ((r.handle(rect, sheet) - point).distance <= 18) {
        _drag = 4;
      } else {
        double nearest = math.min(16, math.max(6, rect.width * .32));
        for (var k = 0; k < 4; k++) {
          final distance = (r.corner(rect, k) - point).distance;
          if (distance < nearest) {
            _drag = k;
            nearest = distance;
          }
        }
      }
      if (_drag >= 0) {
        _original = r;
        return;
      }
    }
    for (int i = regions.length - 1; i >= 0; i--) {
      final candidate = regions[i];
      if (!candidate.visible(_page)) continue;
      final rect = candidate.placed(sheet);
      final local = _turn(point - rect.center, -candidate.radians);
      if (local.dx.abs() <= rect.width / 2 + 3 &&
          local.dy.abs() <= rect.height / 2 + 3) {
        _original = candidate;
        _select(i);
        return;
      }
    }
    _select(null);
  }

  void move(Offset point) {
    final start = _down;
    if (start == null) return;
    final sheet = _sheet!;
    final original = _original;
    if (original == null) {
      Offset unit(Offset p) => Offset(
        ((p.dx - sheet.left) / sheet.width).clamp(0, 1),
        ((p.dy - sheet.top) / sheet.height).clamp(0, 1),
      );
      final rect = Rect.fromPoints(unit(start), unit(point));
      draft = EraseRegion(repeat ? -1 : _page, mode, rect, 0, _page);
      return;
    }
    final rect = original.placed(sheet);
    Rect next = rect;
    var angle = original.angle;
    if (_drag == 4) {
      final delta =
          (point - rect.center).direction - (start - rect.center).direction;
      angle = (angle + delta * 180 / math.pi).roundToDouble();
    } else if (_drag >= 0) {
      final sign = _corners[_drag];
      final d = _turn(point - start, -original.radians);
      final w = math.max(
        math.min(6.0, rect.width),
        rect.width + sign.dx * d.dx,
      );
      final h = math.max(
        math.min(6.0, rect.height),
        rect.height + sign.dy * d.dy,
      );
      final offset = Offset(
        sign.dx * (w - rect.width) / 2,
        sign.dy * (h - rect.height) / 2,
      );
      next = Rect.fromCenter(
        center: rect.center + _turn(offset, original.radians),
        width: w,
        height: h,
      );
    } else {
      next = rect.shift(point - start);
    }
    regions[selected!] = original.fit(sheet, next, angle);
  }

  void finish() {
    if (_down == null) return;
    final r = draft;
    if (r != null &&
        r.box.width * _sheet!.width >= 3 &&
        r.box.height * _sheet!.height >= 2) {
      _record(regions.length, null, r);
      regions.add(r);
      _select(regions.length - 1);
    } else if (_original != null) {
      _record(selected!, _original, active);
    }
    _clear();
  }

  void cancel() {
    if (_down == null) return;
    if (_original != null) regions[selected!] = _original!;
    _select(_prior);
    _clear();
  }

  void _clear() {
    draft = null;
    _down = null;
    _original = null;
    _sheet = null;
  }
}

class ErasePainter extends CustomPainter {
  ErasePainter(this.sheet, this.selection, this.page);
  final Rect sheet;
  final EraseSelection selection;
  final int page;
  @override
  void paint(Canvas canvas, Size size) {
    void draw(EraseRegion r, bool selected) {
      final rect = r.placed(sheet);
      final ink = switch (r.mode) {
        EraseRegion.restore => const Color(0xff00866a),
        1 => const Color(0xff8852df),
        _ => const Color(0xff007aff),
      };
      final outline = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7;
      final white = Paint()..color = const Color(0xffffffff);
      canvas.save();
      canvas.clipRect(sheet);
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(r.radians);
      final local = Rect.fromCenter(
        center: Offset.zero,
        width: rect.width,
        height: rect.height,
      );
      canvas.drawRect(
        local,
        Paint()..color = ink.withValues(alpha: selected ? 0.16 : 0.10),
      );
      canvas.drawRect(local, outline);
      canvas.restore();
      if (!selected) return;
      final handle = r.handle(rect, sheet);
      final stem = (handle - rect.center) / (rect.height / 2 + 31);
      canvas.drawLine(handle, rect.center + stem * (rect.height / 2), outline);
      for (var i = 0; i < 4; i++) {
        final p = r.corner(rect, i);
        canvas.drawCircle(p, 5, white);
        canvas.drawCircle(p, 5, outline);
      }
      canvas.drawCircle(handle, 12, white);
      canvas.drawCircle(handle, 12, outline);
      canvas.drawArc(
        Rect.fromCircle(center: handle, radius: 6),
        -1,
        4.85,
        false,
        outline,
      );
      final tip = handle + const Offset(3, -5);
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx + 1, tip.dy + 4)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx + 5, tip.dy),
        outline,
      );
    }

    for (final r in selection.regions) {
      if (r.visible(page) && r != selection.active) draw(r, false);
    }
    if (selection.active case final r?) draw(r, true);
    if (selection.draft case final r?) draw(r, false);
  }

  @override
  bool shouldRepaint(ErasePainter oldDelegate) => true;
}
