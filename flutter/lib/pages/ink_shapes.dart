// The ink behind each call button: every call is a stroke of its own.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

class InkShape extends CustomPainter {
  const InkShape(this.label, this.tone, this.hover, this.scale);
  final double scale; // drawn for 1
  final String label;
  final List<Color> tone; // light, middle, deep
  final bool hover;

  Color get deep => tone[2];
  Color get mid => tone[1];
  double get a => hover ? 0.98 : 0.84;

  @override
  bool shouldRepaint(InkShape o) => o.hover != hover || o.scale != scale || o.label != label || o.tone != tone;

  @override
  void paint(Canvas c, Size size) {
    c.scale(scale);
    final s = size / scale;
    // the characters' middle (tiles may follow them)
    final n = label.length, em = n == 1 || label == '立直' || label == '自摸' || label == '荣和' ? 43.0 : 32.0;
    final o = Offset(20 + n * em / 2, s.height / 2);
    _strokes(c, s, o);
  }

  // -- tools ------------------------------------------------------------------------------

  void _fill(Canvas c, Path p, Color color, {double alpha = 1, bool glow = true}) {
    if (glow) {
      c.drawPath(p, Paint()
        ..color = (hover ? mid : color).withValues(alpha: hover ? 0.6 : 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, hover ? 10 : 5));
    }
    final b = p.getBounds();
    c.drawPath(p, Paint()..shader = ui.Gradient.linear(b.topLeft, b.bottomRight, [Color.lerp(color, mid, 0.35)!.withValues(alpha: a * alpha), color.withValues(alpha: a * alpha)]));
  }

  /// A stroke of the brush along [path]: pressed in, drawn out, dry at its end.
  void _brush(Canvas c, Path path, double w, Color color, {double dry = 0.35, double start = 0.55, double end = 0.5, int seed = 1, double alpha = 1, bool glow = true}) {
    final rnd = math.Random(seed);
    for (final m in path.computeMetrics()) {
      const n = 48;
      final l = <Offset>[], r = <Offset>[];
      final body = 1 - dry * 0.7;
      double width(double t) => w / 2 * (t < 0.18 ? start + (1 - start) * math.sin(t / 0.18 * math.pi / 2) : 1 - (1 - end) * math.pow((t - 0.18) / 0.82, 1.5));
      for (var i = 0; i <= n; i++) {
        final t = i / n * body;
        final g = m.getTangentForOffset(t * m.length)!;
        final nrm = Offset(-g.vector.dy, g.vector.dx);
        final hw = width(t);
        l.add(g.position + nrm * (hw * (1 - rnd.nextDouble() * 0.07)));
        r.add(g.position - nrm * (hw * (1 - rnd.nextDouble() * 0.07)));
      }
      _fill(c, Path()..addPolygon([...l, ...r.reversed], true), color, alpha: alpha, glow: glow);
      if (dry <= 0) continue;
      final k = math.max(4, (w / 3).round());
      for (var i = 0; i < k; i++) {
        final v = (i + 0.5) / k * 2 - 1, from = body - 0.05, to = body + (1 - body) * (0.25 + 0.75 * rnd.nextDouble());
        final p = Path();
        for (var j = 0; j <= 10; j++) {
          final t = from + (to - from) * j / 10, g = m.getTangentForOffset(t * m.length)!;
          final q = g.position + Offset(-g.vector.dy, g.vector.dx) * (width(t) * v * 0.94);
          j == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
        }
        c.drawPath(p, Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w / k * (0.45 + 0.5 * rnd.nextDouble())
          ..color = color.withValues(alpha: a * alpha * 0.85));
      }
    }
  }

  void _drops(Canvas c, List<(double, double, double)> at, Offset o, Color color) {
    for (final (x, y, r) in at) {
      c.drawCircle(o + Offset(x, y), r, Paint()..color = color.withValues(alpha: a * 0.9));
    }
  }

  Path _line(Offset p, Offset q) => Path()
    ..moveTo(p.dx, p.dy)
    ..lineTo(q.dx, q.dy);

  Path _curve(Offset p, Offset k, Offset q) => Path()
    ..moveTo(p.dx, p.dy)
    ..quadraticBezierTo(k.dx, k.dy, q.dx, q.dy);

  Path _poly(Offset o, int n, double Function(int) r, double turn) => Path()..addPolygon([for (var i = 0; i < n; i++) o + Offset.fromDirection(turn + i * 2 * math.pi / n, r(i))], true);

  void _strokes(Canvas c, Size s, Offset o) {
    final w = s.width, h = s.height;
    switch (label) {
      case '吃': // a hook, opening to the tiles it takes
        _brush(c, Path()..addArc(Rect.fromCenter(center: o, width: 66, height: 54), -math.pi * 0.28, -math.pi * 1.45), 17, deep, dry: 0.3, seed: 3);
      case '碰': // two strokes that meet
        _brush(c, _curve(Offset(o.dx - 36, 2), o + const Offset(4, -6), Offset(o.dx + 36, h - 2)), 19, deep, seed: 4);
        _brush(c, _curve(Offset(o.dx + 34, 0), o + const Offset(4, 0), Offset(o.dx - 36, h)), 19, Color.lerp(deep, mid, 0.4)!, seed: 5, alpha: 0.85);
      case '杠': // four strokes side by side
        for (var i = 0; i < 4; i++) {
          _brush(c, _line(Offset(o.dx - 27 + i * 18 + 4, -4.0 + (i.isOdd ? 4 : 0)), Offset(o.dx - 27 + i * 18 - 4, h + (i.isOdd ? 4 : 0))), 13, i.isOdd ? Color.lerp(deep, mid, 0.35)! : deep, dry: 0.3, seed: 6 + i, glow: i == 0);
        }
      case '立直': // one long straight line, as the stick is laid
        _brush(c, _line(Offset(-8, o.dy + 12), Offset(w + 16, o.dy + 2)), 21, deep, dry: 0.4, start: 0.8, end: 0.8, seed: 11);
        _drops(c, const [(-58, -16, 2.4), (-50, -21, 1.4), (62, 22, 1.8)], o, deep);
      case '自摸': // a full circle in one breath
        _brush(c, Path()..addArc(Rect.fromCenter(center: o, width: 96, height: 60), math.pi * 0.62, math.pi * 1.93), 14, deep, dry: 0.35, start: 0.9, seed: 12);
        c.drawOval(Rect.fromCenter(center: o, width: 84, height: 48), Paint()..color = deep.withValues(alpha: 0.28));
      case '荣和': // ink thrown down
        final rnd = math.Random(21);
        final pts = _poly(o, 44, (i) => i.isOdd ? 27 + rnd.nextDouble() * 4 : 31 + math.pow(rnd.nextDouble(), 2) * 15, 0.1);
        c.save();
        c.translate(o.dx, o.dy);
        c.scale(1.55, 0.86);
        c.translate(-o.dx, -o.dy);
        _fill(c, pts, deep);
        c.restore();
        _drops(c, const [(-70, -18, 3), (-64, 20, 2), (72, -20, 2.6), (66, 23, 3.2), (78, -8, 1.5), (30, -36, 2)], o, deep);
      case '跳过' || '取消': // a light flick
        _brush(c, _curve(Offset(2, o.dy + 14), Offset(w * 0.5, o.dy + 20), Offset(w + 4, o.dy - 10)), 11, const Color(0xFF111827), start: 0.9, end: 0.2, seed: 15);
      default: // nine dabs
        for (var i = 0; i < 9; i++) {
          _brush(c, _line(Offset(8 + (w - 22) * i / 8 + 4, 4), Offset(8 + (w - 22) * i / 8 - 2, h - 2)), 10, const Color(0xFF111827), dry: 0.3, seed: 30 + i, glow: false, alpha: i.isOdd ? 0.7 : 0.95);
        }
    }
  }
}
