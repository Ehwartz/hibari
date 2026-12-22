// One tile, painted: contact shadow, the body's side (ivory over the coloured back), the
// polished face with its engraved art. Used by the table and by TileWidget. The light
// comes from the top of the screen whatever way the tile is turned.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app/skin.dart';

// porcelain: cool white, a clear reflection
const _faceColors = [Color(0xFFFFFFFF), Color(0xFFFAFAF8), Color(0xFFE9E8E6)];
const _side = Color(0xFFF1EEE8), _sideLow = Color(0xFFCFC9BE);
const _shine = 0.75;

/// Where the ivory ends and the coloured back begins, along the side.
const _seam = 0.58;

/// Paints a tile whose face is `size`, centred at `at` and turned by `angle`; `d` is how far
/// its side shows: below the face (a tile lying on the table), or with `above` over it (a tile
/// standing before you, its top side). `u`: the size of one tile unit in pixels (shadows, hairlines).
/// `art` paints the engraved picture into the rect it is given (null: hidden or face down).
void paintTile(
  Canvas c, {
  required Offset at,
  required Size size,
  required double angle,
  required double d,
  required double u,
  bool above = false,
  bool back = false,
  bool edge = false,
  bool shadow = true,
  double lift = 0,
  void Function(Canvas c, Rect r)? art,
}) {
  final skin = Skin.now;
  final tw = size.width, th = size.height;
  final r = Radius.circular((edge ? 0.12 : 0.145) * tw);
  final rect = Rect.fromCenter(center: Offset.zero, width: tw, height: th);
  final rr = RRect.fromRectAndRadius(rect, r);

  void turned(Offset by, void Function() draw) {
    c.save();
    c.translate(at.dx + by.dx, at.dy + by.dy);
    c.rotate(angle);
    draw();
    c.restore();
  }

  if (shadow) {
    turned(Offset(0.03 * u, (above ? 0 : d) + 0.05 * u + lift * 0.5 * u), () {
      c.drawRRect(
        rr,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, (skin.light ? 0.3 : 0.42) * (1 - 0.4 * lift))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (0.05 + 0.14 * lift) * u),
      );
    });
    turned(Offset(0.08 * u + lift * 0.25 * u, (above ? 0 : d) + 0.2 * u + lift * 0.9 * u), () {
      c.drawRRect(
        rr,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, skin.light ? 0.16 : 0.26)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (0.16 + 0.24 * lift) * u),
      );
    });
  }

  final (backLit, backDark) = skin.back;
  Color shade(Color a, double k) => Color.lerp(a, const Color(0xFF000000), k)!;

  // One layer of the tile's body: the outline `q` (in the tile's frame) swept `by` pixels down
  // the screen (up when negative). Every layer keeps its rounded corners, so the joints
  // between them curve like the face's edge. `near` is its colour at the face, `far` at the end.
  final quarter = angle / (math.pi / 2);
  final straight = (quarter - quarter.round()).abs() < 0.001;
  void sweep(RRect q, double by, Color near, Color far) {
    if (straight) {
      final m = q.center;
      final at0 = at + Offset(m.dx * math.cos(angle) - m.dy * math.sin(angle), m.dx * math.sin(angle) + m.dy * math.cos(angle));
      final odd = quarter.round().isOdd;
      final b = Rect.fromCenter(center: at0, width: odd ? q.height : q.width, height: odd ? q.width : q.height);
      final hull = by > 0 ? Rect.fromLTRB(b.left, b.top, b.right, b.bottom + by) : Rect.fromLTRB(b.left, b.top + by, b.right, b.bottom);
      final from = by > 0 ? b.bottom - q.tlRadiusX * 0.6 : b.top + q.tlRadiusX * 0.6, to = by > 0 ? hull.bottom : hull.top;
      c.drawRRect(RRect.fromRectAndRadius(hull, q.tlRadius), Paint()..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), [near, Color.lerp(near, far, 0.7)!, far], const [0, 0.82, 1]));
    } else {
      final n = math.max(2, by.abs().ceil());
      for (var i = n; i > 0; i--) {
        turned(Offset(0, by * i / n), () => c.drawRRect(q, Paint()..color = Color.lerp(near, far, i / n)!));
      }
    }
  }

  // a standing tile from above: the ivory part of its cross-section (the rest is the back)
  final ivory = RRect.fromRectAndRadius(Rect.fromLTRB(rect.left, rect.top + th * 0.42, rect.right, rect.bottom), r);
  if (d > 0) {
    if (edge) {
      sweep(rr, d, shade(backDark, 0.08), shade(backDark, 0.35));
      sweep(ivory, d, _sideLow, shade(_sideLow, 0.25));
    } else if (above) {
      // the top side faces the light: bright, darker only where it meets the face
      final (n1, f1) = back ? (Color.lerp(backLit, backDark, 0.7)!, backLit) : (_sideLow, const Color(0xFFFBF9F5));
      final (n2, f2) = back ? (_sideLow, const Color(0xFFFBF9F5)) : (backDark, Color.lerp(backLit, const Color(0xFFFFFFFF), 0.18)!);
      sweep(rr, -d, n2, f2);
      sweep(rr, -d * _seam, n1, f1);
    } else {
      final (n1, f1) = back ? (Color.lerp(backLit, backDark, 0.4)!, backDark) : (_side, _sideLow);
      final (n2, f2) = back ? (_side, _sideLow) : (backLit, backDark);
      sweep(rr, d, n2, shade(f2, 0.12));
      sweep(rr, d * _seam, n1, shade(f1, 0.1));
    }
  }

  turned(Offset.zero, () {
    // screen-up in the tile's own frame
    final up = Offset(-math.sin(angle), -math.cos(angle));
    final reach = up.dx.abs() * tw / 2 + up.dy.abs() * th / 2;
    final hi = up * reach, lo = -up * reach;

    if (edge) {
      // a standing tile from above: its back toward the centre, its face toward its owner
      c.drawRRect(rr, Paint()..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [backLit, backDark], const [0, 0.5]));
      c.drawRRect(ivory, Paint()..shader = ui.Gradient.linear(ivory.outerRect.topCenter, ivory.outerRect.bottomCenter, [_sideLow, _faceColors[0], _side], const [0, 0.25, 1]));
      c.drawRRect(
        rr.deflate(0.4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = const Color(0x40FFFFFF),
      );
      return;
    }

    // the reflection: a slanted band across the upper part. Most of it lies under the art, so
    // the print keeps its colour; a trace over it, like a glaze.
    void reflection(double k) {
      final shine = (back ? _shine * 0.35 : _shine) * k;
      final slant = Offset(up.dy, -up.dx) * (reach * 0.35);
      c.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            hi + slant,
            lo - slant,
            [
              Color.fromRGBO(255, 255, 255, shine * 0.55),
              Color.fromRGBO(255, 255, 255, shine * 0.28),
              const Color(0x00FFFFFF),
              const Color(0x00FFFFFF),
              Color.fromRGBO(255, 255, 255, shine * 0.22),
              const Color(0x00FFFFFF),
            ],
            const [0, 0.24, 0.36, 0.58, 0.72, 0.86],
          ),
      );
    }

    c.save();
    c.clipRRect(rr);
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(hi, lo, back ? [Color.lerp(backLit, const Color(0xFFFFFFFF), 0.12)!, backLit, Color.lerp(backLit, backDark, 0.75)!] : _faceColors, const [
          0,
          0.45,
          1,
        ]),
    );
    reflection(0.8);
    if (back) {
      final ink = Paint()..color = const Color(0x4DFFFFFF);
      c.drawRRect(
        rr.deflate(0.11 * tw),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.022 * tw
          ..color = const Color(0x4DFFFFFF),
      );
      c.save();
      c.scale(0.5 * tw);
      c.drawPath(larkPath, ink);
      c.restore();
    } else if (art != null) {
      art(c, Rect.fromCenter(center: Offset.zero, width: tw * 0.94, height: tw * 0.94 * 4 / 3));
    }

    // the edge rounds off: light gathers along the upper rim, shade along the lower one
    final bw = 0.085 * tw;
    c.drawRRect(
      rr.shift(lo * (bw * 0.55 / reach)).inflate(bw * 0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bw
        ..color = Color.fromRGBO(255, 255, 255, back ? 0.35 : 0.9)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, bw * 0.35),
    );
    c.drawRRect(
      rr.shift(hi * (bw * 0.6 / reach)).inflate(bw * 0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bw
        ..color = (back ? backDark : _sideLow).withValues(alpha: back ? 0.6 : 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, bw * 0.45),
    );

    reflection(0.3);
    c.restore();
    c.drawRRect(
      rr.deflate(0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..shader = ui.Gradient.linear(hi, lo, [const Color(0xCCFFFFFF), Color.fromRGBO(120, 110, 90, back ? 0 : 0.28)]),
    );
  });
}
