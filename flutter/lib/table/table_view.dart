// The table, drawn by one CustomPainter: cloth, rim, centre console and every tile.
// Tiles are sprites that glide from place to place (long moves lift off the cloth and
// arc over the others); the face art is the web frontend's SVGs, rasterised once.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'layout.dart';
import 'state.dart';
import 'tiles.dart';

const emerald = Color(0xFF34D399);
const amber = Color(0xFFFBBF24);
const font = 'Microsoft YaHei UI';
const fontFallback = ['Microsoft YaHei', 'PingFang SC', 'Noto Sans SC'];

/// Face art per tile, rasterised from frontend/public/tiles/*.svg.
class Faces {
  final images = <String, ui.Image>{};
  ui.Image? grain;

  static Future<Faces> load(String dir) async {
    final f = Faces();
    for (final t in allTiles) {
      final info = await vg.loadPicture(SvgFileLoader(File('$dir/${faceFile(t)}.svg')), null);
      const iw = 240, ih = 320;
      final rec = ui.PictureRecorder();
      Canvas(rec)
        ..scale(iw / info.size.width, ih / info.size.height)
        ..drawPicture(info.picture);
      f.images[t] = await rec.endRecording().toImage(iw, ih);
      info.picture.dispose();
    }
    f.grain = await _noise(256);
    return f;
  }

  // cloth grain: random grey speckles, tiled over the felt at low opacity
  static Future<ui.Image> _noise(int n) {
    final rnd = math.Random(7);
    final px = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final v = rnd.nextInt(256);
      px[i * 4] = v;
      px[i * 4 + 1] = v;
      px[i * 4 + 2] = v;
      px[i * 4 + 3] = 255;
    }
    final done = ui.ImmutableBuffer.fromUint8List(px).then((buf) async {
      final desc = ui.ImageDescriptor.raw(buf, width: n, height: n, pixelFormat: ui.PixelFormat.rgba8888);
      final codec = await desc.instantiateCodec();
      return (await codec.getNextFrame()).image;
    });
    return done;
  }
}

/// A tile on its way from one place to another.
class Sprite {
  Sprite(this.name, Place p, this.t0)
      : from = p,
        to = p;
  final String name;
  Place from, to;
  double t0, dur = 0, delay = 0, arc = 0;
  bool spawn = false;

  double progress(double now) => dur <= 0 ? 1 : ((now - t0 - delay) / dur).clamp(0.0, 1.0);
  bool busy(double now) => progress(now) < 1;

  Place at(double now) {
    final t = progress(now);
    if (t >= 1) return to;
    final e = 1 - math.pow(1 - t, 3).toDouble(); // ease out
    var da = (to.angle - from.angle) % (2 * math.pi);
    if (da > math.pi) da -= 2 * math.pi;
    return Place(
      Offset.lerp(from.p, to.p, e)!,
      from.angle + da * e,
      t < 0.5 ? from.look : to.look,
      from.scale + (to.scale - from.scale) * e,
    );
  }

  double lift(double now) => arc * math.sin(math.pi * progress(now));

  void moveTo(Place p, double now, {double delay = 0}) {
    from = at(now);
    to = p;
    t0 = now;
    this.delay = delay;
    final d = (to.p - from.p).distance;
    dur = d < 2.5 ? 0.24 : 0.42;
    arc = d < 2.5 ? 0 : math.min(1.0, 0.35 + d * 0.05);
    spawn = false;
  }

  void drop(double now, double delay) {
    from = Place(to.p - const Offset(0, 1.2), to.angle, to.look, to.scale * 1.15);
    t0 = now;
    this.delay = delay;
    dur = 0.3;
    arc = 0;
    spawn = true;
  }
}

class TablePainter extends CustomPainter {
  TablePainter({required this.st, required this.sprites, required this.faces, required this.now, required Listenable repaint})
      : super(repaint: repaint);
  final TableState Function() st;
  final Map<int, Sprite> sprites;
  final Faces faces;
  final double Function() now;

  late double px;

  @override
  void paint(Canvas c, Size size) {
    final side = math.min(size.width, size.height) * 0.97;
    px = side / (2 * (feltHalf + rim));
    c.save();
    c.translate(size.width / 2, size.height / 2 + 0.2 * px);
    _table(c);
    _console(c);
    final s = st();
    for (var i = s.dora.length; i < 5; i++) {
      _tile(c, Place(doraPos(i), 0, Look.down, doraScale), '1m');
    }
    final t = now();
    final list = sprites.values.toList()
      ..sort((a, b) {
        final la = a.lift(t) > 0.01 ? 1 : 0, lb = b.lift(t) > 0.01 ? 1 : 0;
        if (la != lb) return la - lb;
        return a.at(t).p.dy.compareTo(b.at(t).p.dy);
      });
    for (final sp in list) {
      if (sp.spawn && t < sp.t0 + sp.delay) continue;
      _tile(c, sp.at(t), sp.name, lift: sp.lift(t), opacity: sp.spawn ? sp.progress(t) : 1);
    }
    c.restore();
  }

  // -- the table ----------------------------------------------------------------------

  void _table(Canvas c) {
    final outer = (feltHalf + rim) * px;
    final inner = feltHalf * px;
    final rimR = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: outer), Radius.circular(0.9 * px));
    c.drawRRect(rimR.shift(Offset(0, 0.5 * px)), Paint()
      ..color = const Color(0xCC000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 * px));
    c.drawRRect(rimR, Paint()
      ..shader = ui.Gradient.linear(Offset(-outer, -outer), Offset(outer, outer),
          [const Color(0xFF6B4A33), const Color(0xFF3A281B), const Color(0xFF2A1A10), const Color(0xFF4A3322)], [0, 0.35, 0.7, 1]));
    // a highlight along the rim's top edge
    c.drawRRect(rimR.deflate(0.08 * px), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.08 * px
      ..color = const Color(0x22FFFFFF));
    final felt = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: inner), Radius.circular(0.35 * px));
    c.drawRRect(felt, Paint()
      ..shader = ui.Gradient.radial(Offset(0, -1.5 * px), inner * 1.45, [const Color(0xFF2F7A58), const Color(0xFF1C5A40), const Color(0xFF0F3424)], [0, 0.55, 1]));
    final grain = faces.grain;
    if (grain != null) {
      c.save();
      c.clipRRect(felt);
      c.drawRect(felt.outerRect, Paint()
        ..shader = ImageShader(grain, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
        ..blendMode = BlendMode.overlay
        ..color = const Color(0x14FFFFFF));
      c.restore();
    }
    // the groove where cloth meets wood
    c.save();
    c.clipRRect(felt);
    c.drawRRect(felt.inflate(0.3 * px), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6 * px
      ..color = const Color(0x99000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.35 * px));
    c.restore();
  }

  void _console(Canvas c) {
    final s = st();
    final half = consoleHalf * px;
    final box = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: half), Radius.circular(0.3 * px));
    c.drawRRect(box.shift(Offset(0, 0.25 * px)), Paint()
      ..color = const Color(0xAA000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.5 * px));
    c.drawRRect(box, Paint()
      ..shader = ui.Gradient.linear(Offset(0, -half), Offset(0, half), [const Color(0xFF1B2823), const Color(0xFF0A110E)]));
    c.drawRRect(box.deflate(0.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x24FFFFFF));
    for (var seat = 0; seat < 4; seat++) {
      final rel = (seat - s.human + 4) % 4;
      c.save();
      c.rotate(seatAngle(rel));
      final on = seat == s.turn;
      final strip = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(0, (consoleHalf - 0.28) * px), width: 4.4 * px, height: 0.09 * px), Radius.circular(0.05 * px));
      if (on) {
        c.drawRRect(strip, Paint()
          ..color = emerald.withValues(alpha: 0.8)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.25 * px));
      }
      c.drawRRect(strip, Paint()..color = on ? emerald : const Color(0xFF22322C));
      _text(c, '${windName[s.seatWind(seat)]}  ${s.scores[seat]}', Offset(0, (consoleHalf - 0.8) * px), 0.52 * px,
          seat == s.oya ? amber : const Color(0xE6FFFFFF), bold: true);
      if (s.seats[seat].stick) {
        final y = (consoleHalf - 1.42) * px;
        final stick = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, y), width: 2.6 * px, height: 0.2 * px), Radius.circular(0.08 * px));
        c.drawRRect(stick.shift(Offset(0, 0.06 * px)), Paint()
          ..color = const Color(0x88000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.06 * px));
        c.drawRRect(stick, Paint()..color = const Color(0xFFF4F1EA));
        c.drawCircle(Offset(0, y), 0.065 * px, Paint()..color = const Color(0xFFD0302C));
      }
      c.restore();
    }
    _text(c, '${windName['ESWN'.indexOf(s.bakaze)]} ${s.kyoku} 局', Offset(0, -0.9 * px), 0.62 * px, const Color(0xFFFFFFFF), bold: true);
    _text(c, '${s.honba} 本场 · 供托 ${s.kyotaku} · 余 ${s.tilesLeft}', Offset(0, 1.05 * px), 0.3 * px, const Color(0xB3FFFFFF));
  }

  void _text(Canvas c, String text, Offset center, double size, Color color, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: font, fontFamilyFallback: fontFallback, fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  // -- a tile ---------------------------------------------------------------------------

  /// Layers, back to front: the shadow on the cloth, the orange back and the ivory
  /// side (offset downwards on screen: we look from the viewer's side), then the face.
  /// A lifted tile is larger and higher, its shadow wider and further away.
  void _tile(Canvas c, Place pl, String name, {double lift = 0, double opacity = 1}) {
    final k = pl.scale * (1 + 0.14 * lift);
    final edge = pl.look == Look.edge;
    final tw = w * px * k;
    final th = (edge ? t * 0.9 : h) * px * k;
    final d = (pl.look == Look.own ? 0.4 : 0.16) * px * k;
    final r = Radius.circular(0.13 * tw);
    final rect = Rect.fromCenter(center: Offset.zero, width: tw, height: th);
    final base = Offset(pl.p.dx * px, pl.p.dy * px);
    final up = Offset(0, -lift * 0.9 * px);
    if (opacity < 1) c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));

    void layer(Offset at, void Function() draw) {
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(pl.angle);
      draw();
      c.restore();
    }

    final rr = RRect.fromRectAndRadius(rect, r);
    layer(base + Offset(0.06 * px + lift * 0.3 * px, 0.22 * px + lift * 0.8 * px), () {
      c.drawRRect(rr.inflate(0.02 * px), Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.42 - 0.15 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.1 * px + lift * 0.25 * px));
    });
    final down = pl.look == Look.down;
    layer(base + up + Offset(0, d), () => c.drawRRect(rr, Paint()..color = down ? const Color(0xFFE2D3AD) : const Color(0xFFB9661C)));
    layer(base + up + Offset(0, d * 0.55), () => c.drawRRect(rr, Paint()..color = down ? const Color(0xFFB9661C) : const Color(0xFFE2D3AD)));
    layer(base + up, () {
      if (edge) {
        // a standing tile from above: its back (toward the centre) orange, its face ivory
        c.drawRRect(rr, Paint()..color = const Color(0xFFF4EEDD));
        c.save();
        c.clipRect(Rect.fromLTRB(rect.left, rect.top, rect.right, rect.top + th * 0.38));
        c.drawRRect(rr, Paint()..color = const Color(0xFFD9822B));
        c.restore();
      } else if (down) {
        c.drawRRect(rr, Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [const Color(0xFFEBA155), const Color(0xFFC8711F)]));
        c.drawRRect(rr.deflate(0.12 * tw), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.03 * tw
          ..color = const Color(0x40FFF6E5));
      } else {
        c.drawRRect(rr, Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [const Color(0xFFFFFDF7), const Color(0xFFFBF6EA), const Color(0xFFEEE4CC)], [0, 0.5, 1]));
        final img = faces.images[name];
        if (img != null) {
          final fr = Rect.fromCenter(center: Offset.zero, width: tw * 0.98, height: tw * 0.98 * 4 / 3);
          c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), fr, Paint()..filterQuality = FilterQuality.medium);
        }
      }
      // a soft highlight on the upper edge
      c.drawRRect(rr.deflate(0.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [const Color(0x66FFFFFF), const Color(0x00FFFFFF)]));
    });
    if (opacity < 1) c.restore();
  }

  @override
  bool shouldRepaint(covariant TablePainter old) => true;
}
