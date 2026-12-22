// The table, drawn by one CustomPainter: cloth, rim, centre console and every tile.
// Tiles are sprites that glide from place to place (long moves lift off the cloth and
// arc over the others); the face art is the bundled SVGs, rasterised once.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'aids.dart';
import 'layout.dart';
import 'state.dart';
import 'tiles.dart';

const emerald = Color(0xFF34D399);
const amber = Color(0xFFFBBF24);
const font = 'Microsoft YaHei UI';
const fontFallback = ['Microsoft YaHei', 'PingFang SC', 'Noto Sans SC'];

/// Face art per tile, rasterised from the bundled assets/tiles/*.svg.
class Faces {
  final images = <String, ui.Image>{};
  ui.Image? grain;

  static Future<Faces> load() async {
    final f = Faces();
    for (final t in allTiles) {
      final info = await vg.loadPicture(SvgAssetLoader('assets/tiles/${faceFile(t)}.svg'), null);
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
  String name; // a hidden tile ('?') gets its name when it shows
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

/// A note on a tile of your hand (review): the AI's number for discarding it, whether
/// it is the AI's choice, whether it is what you discarded.
class TileNote {
  const TileNote({this.text, this.best = false, this.actual = false});
  final String? text;
  final bool best, actual;
}

/// A call shouted at the table ("碰", "立直", "荣和"), fading after a moment.
class Callout {
  const Callout(this.seat, this.text, this.key);
  final int seat;
  final String text;
  final int key; // a new key restarts the animation
}

/// What the page adds to the bare table.
class TableDecor {
  const TableDecor({
    this.notes = const {},
    this.dim = const {},
    this.felt = const (Color(0xFF2A6B4F), Color(0xFF143A2B)),
    this.feltImage,
    this.glow = const {},
    this.waitEdge = const {},
    this.dealIn = const {},
    this.risks = const {},
    this.ownWaits,
    this.ownFuriten = false,
    this.tileWaits = const {},
    this.seatWaits = const [],
    this.sameKind,
    this.wideFelt = false,
    this.doraPanel = false,
    this.front = false,
  });
  final bool front; // your hand and melds large along the near edge (layout.dart, front row)
  final bool doraPanel; // the dora indicators are shown in a panel, not on the console
  final bool wideFelt; // the cloth stretches across the whole width (the tiles stay where they are)
  final Map<int, TileNote> notes; // tile id -> note
  final Set<int> dim; // tile ids drawn darker (tsumogiri, not discardable)
  final (Color, Color) felt; // centre, edge
  final ui.Image? feltImage;
  final Set<int> glow; // amber glow: the AI's suggested discard
  final Set<int> waitEdge; // a green edge: discarding it leaves you tenpai
  final Set<int> dealIn; // a red mark: someone could ron this tile (铳牌)
  final Map<int, List<double>> risks; // 铳率 bars under your tiles (dangerSides order)
  final List<Wait>? ownWaits; // your waits while waiting: a box above your hand
  final bool ownFuriten;
  final Map<int, (List<Wait>, bool)> tileWaits; // hand tile -> (waits after discarding it, furiten)
  final List<SeatWaits?> seatWaits; // replay: other players' waits
  final int? sameKind; // 同牌高亮: tiles of this kind are tinted

  TableDecor copyWith({(Color, Color)? felt, ui.Image? feltImage}) => TableDecor(
        notes: notes,
        dim: dim,
        felt: felt ?? this.felt,
        feltImage: feltImage,
        glow: glow,
        waitEdge: waitEdge,
        dealIn: dealIn,
        risks: risks,
        ownWaits: ownWaits,
        ownFuriten: ownFuriten,
        tileWaits: tileWaits,
        seatWaits: seatWaits,
        sameKind: sameKind,
        wideFelt: wideFelt,
        doraPanel: doraPanel,
        front: front,
      );
}

/// Where the table sits in a box of `size`: tile units -> pixels.
/// With the front row the cloth reaches `frontExtra` further down and the whole sits higher.
({double px, Offset origin}) tableGeometry(Size size, [TableDecor decor = const TableDecor()]) {
  final extra = decor.front ? frontExtra : 0.0;
  final px = math.min(size.width / (2 * (feltHalf + rim)), size.height / (2 * (feltHalf + rim) + extra)) * 0.97;
  return (px: px, origin: Offset(size.width / 2, size.height / 2 - extra / 2 * px + 0.2 * px));
}

/// Half the cloth's width in tile units: square, or out to the window's sides.
double feltHalfWidth(Size size, TableDecor decor) {
  final px = tableGeometry(size, decor).px;
  return decor.wideFelt ? math.max(feltHalf, (size.width / 2 - 14) / px - rim) : feltHalf;
}

class TablePainter extends CustomPainter {
  TablePainter({
    required this.st,
    required this.sprites,
    required this.faces,
    required this.now,
    required Listenable repaint,
    this.decor = const TableDecor(),
    this.hover,
    this.drag,
    this.gaps = false,
  }) : super(repaint: repaint);
  final bool gaps; // mouse on the console: the others' scores as the gap to yours
  final int? hover; // your tile under the mouse: lifted
  final ({int id, double x, int insert})? drag; // your tile being dragged (x in tile units), and where it would go
  final TableState Function() st;
  final Map<int, Sprite> sprites;
  final Faces faces;
  final double Function() now;
  final TableDecor decor;

  late double px;
  double _halfW = feltHalf;

  @override
  void paint(Canvas c, Size size) {
    final g = tableGeometry(size, decor);
    px = g.px;
    _halfW = feltHalfWidth(size, decor);
    c.save();
    c.translate(g.origin.dx, g.origin.dy);
    _table(c);
    _console(c);
    final s = st();
    for (var i = s.dora.length; !decor.doraPanel && i < 5; i++) {
      _tile(c, Place(doraPos(i), 0, Look.down, doraScale), '1m');
    }
    final t = now();
    final ids = {for (final e in sprites.entries) e.value: e.key};
    final dragging = drag;
    // A fixed drawing order: the tile being dragged and lifted tiles on top, then back to front,
    // left to right, by id. Neighbours overlap (side, shadow), and List.sort is not stable: with
    // the row alone, tiles of one row swapped order from frame to frame and their seams flickered
    // while others moved.
    final list = sprites.values.toList()
      ..sort((a, b) {
        final da = dragging != null && ids[a] == dragging.id ? 1 : 0, db = dragging != null && ids[b] == dragging.id ? 1 : 0;
        if (da != db) return da - db;
        final la = a.lift(t) > 0.01 ? 1 : 0, lb = b.lift(t) > 0.01 ? 1 : 0;
        if (la != lb) return la - lb;
        final pa = a.at(t).p, pb = b.at(t).p;
        final dy = pa.dy.compareTo(pb.dy);
        if (dy != 0) return dy;
        final dx = pa.dx.compareTo(pb.dx);
        if (dx != 0) return dx;
        return ids[a]!.compareTo(ids[b]!);
      });
    final same = decor.sameKind;
    for (final sp in list) {
      if (sp.spawn && t < sp.t0 + sp.delay) continue;
      final id = ids[sp]!;
      var pl = sp.at(t);
      if (dragging != null && id == dragging.id) {
        pl = Place(Offset(dragging.x, pl.p.dy - 0.5), pl.angle, pl.look, pl.scale);
      } else if (id == hover && !sp.busy(t)) {
        pl = Place(pl.p - const Offset(0, 0.32), pl.angle, pl.look, pl.scale);
      }
      final face = pl.look == Look.up || pl.look == Look.own;
      _tile(c, pl, sp.name, lift: sp.lift(t), opacity: sp.spawn ? sp.progress(t) : 1, dim: decor.dim.contains(id));
      if (sp.busy(t)) continue;
      if (face && same != null && sp.name != '?' && kind(sp.name) == same) _tint(c, pl, const Color(0x4DFBBF24));
      if (decor.glow.contains(id)) _outline(c, pl, amber, glow: true);
      if (decor.waitEdge.contains(id)) _outline(c, pl, emerald, under: true);
      if (decor.dealIn.contains(id)) _dealInMark(c, pl);
      final note = decor.notes[id];
      if (note != null) _note(c, pl, note);
      final risk = decor.risks[id];
      if (risk != null) _riskBars(c, pl, risk);
    }
    if (dragging != null) _insertMarker(c, s, dragging.insert);
    _ownWaitsBox(c, s);
    if (hover != null && decor.tileWaits[hover] != null) _hoverWaits(c, hover!, decor.tileWaits[hover]!);
    _seatWaits(c, s);
    c.restore();
  }

  // -- the table ----------------------------------------------------------------------

  void _table(Canvas c) {
    final outer = (feltHalf + rim) * px;
    final inner = feltHalf * px;
    final low = (decor.front ? frontExtra : 0) * px; // the cloth's near edge reaches further
    final outerW = (_halfW + rim) * px, innerW = _halfW * px;
    final rimR = RRect.fromRectAndRadius(Rect.fromLTRB(-outerW, -outer, outerW, outer + low), Radius.circular(0.9 * px));
    c.drawRRect(rimR.shift(Offset(0, 0.5 * px)), Paint()
      ..color = const Color(0xCC000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 * px));
    c.drawRRect(rimR, Paint()
      ..shader = ui.Gradient.linear(Offset(-outerW, -outer), Offset(outerW, outer),
          [const Color(0xFF6B4A33), const Color(0xFF3A281B), const Color(0xFF2A1A10), const Color(0xFF4A3322)], [0, 0.35, 0.7, 1]));
    // a highlight along the rim's top edge
    c.drawRRect(rimR.deflate(0.08 * px), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.08 * px
      ..color = const Color(0x22FFFFFF));
    final felt = RRect.fromRectAndRadius(Rect.fromLTRB(-innerW, -inner, innerW, inner + low), Radius.circular(0.35 * px));
    final (centre, edgeC) = decor.felt;
    c.drawRRect(felt, Paint()
      ..shader = ui.Gradient.radial(Offset(0, -1.5 * px), math.max(inner, innerW) * 1.45,
          [Color.lerp(centre, const Color(0xFFFFFFFF), 0.04)!, Color.lerp(centre, edgeC, 0.45)!, edgeC], [0, 0.55, 1]));
    final img = decor.feltImage;
    if (img != null) {
      // the picture covers the cloth (cropped to a square), a little darkened so tiles stand out
      final iw = img.width.toDouble(), ih = img.height.toDouble();
      // cropped to the cloth's shape
      final aspect = innerW / (inner + low / 2);
      final sw = math.min(iw, ih * aspect), sh = sw / aspect;
      c.save();
      c.clipRRect(felt);
      c.drawImageRect(img, Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh), felt.outerRect, Paint()..filterQuality = FilterQuality.medium);
      c.drawRect(felt.outerRect, Paint()
        ..shader = ui.Gradient.radial(Offset.zero, inner * 1.4, [const Color(0x33000000), const Color(0x99000000)]));
      c.restore();
    }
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
      final d = s.scores[seat] - s.scores[s.human];
      final gap = gaps && seat != s.human;
      _text(c, '${windName[s.seatWind(seat)]}  ${gap ? '${d > 0 ? '+' : ''}$d' : s.scores[seat]}', Offset(0, (consoleHalf - 0.8) * px),
          0.52 * px, gap ? (d > 0 ? const Color(0xFFFDA4AF) : const Color(0xFF6EE7B7)) : (seat == s.oya ? amber : const Color(0xE6FFFFFF)),
          bold: true);
      _text(c, _clip(s.names[seat], 14), Offset(0, (consoleHalf + 0.36) * px), 0.32 * px,
          seat == s.human ? const Color(0xFF6EE7B7) : const Color(0xB3FFFFFF));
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
    if (!decor.doraPanel) {
      _text(c, '${s.honba} 本场 · 供托 ${s.kyotaku} · 余 ${s.tilesLeft}', Offset(0, 1.05 * px), 0.3 * px, const Color(0xB3FFFFFF));
      return;
    }
    // honba (100-point stick) and deposits (1000-point stick) with their counts, the wall left
    for (final (i, (n, thousand)) in [(s.honba, false), (s.kyotaku, true)].indexed) {
      final x = (i == 0 ? -1.05 : 1.05) * px, y = 0.35 * px;
      final stick = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x - 0.35 * px, y), width: 1.3 * px, height: 0.16 * px), Radius.circular(0.08 * px));
      c.drawRRect(stick, Paint()..color = const Color(0xFFF4F1EA));
      if (thousand) {
        c.drawCircle(Offset(x - 0.35 * px, y), 0.05 * px, Paint()..color = const Color(0xFFD0302C));
      } else {
        for (final dx in [-0.4, -0.3, 0.3, 0.4]) {
          c.drawCircle(Offset(x - 0.35 * px + dx * px, y), 0.03 * px, Paint()..color = const Color(0xFF1F2937));
        }
      }
      _text(c, '×$n', Offset(x + 0.62 * px, y), 0.36 * px, const Color(0xCCFFFFFF), bold: true);
    }
    final pill = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, 1.35 * px), width: 2.0 * px, height: 0.62 * px), Radius.circular(0.31 * px));
    c.drawRRect(pill, Paint()..color = const Color(0x3334D399));
    _text(c, '余 ${s.tilesLeft}', Offset(0, 1.35 * px), 0.36 * px, const Color(0xFF6EE7B7), bold: true);
  }

  Rect _rectOf(Place pl) {
    final k = pl.scale;
    return Rect.fromCenter(center: Offset(pl.p.dx * px, pl.p.dy * px), width: w * px * k, height: h * px * k);
  }

  void _tint(Canvas c, Place pl, Color color) {
    final r = _rectOf(pl);
    c.save();
    c.translate(r.center.dx, r.center.dy);
    c.rotate(pl.angle);
    final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), Radius.circular(0.13 * r.width));
    c.drawRRect(rr, Paint()..color = color);
    c.restore();
  }

  void _outline(Canvas c, Place pl, Color color, {bool glow = false, bool under = false}) {
    final r = _rectOf(pl);
    if (under) {
      // a bar under the tile
      final bar = RRect.fromRectAndRadius(Rect.fromLTWH(r.left + 0.12 * px, _below(pl) + 0.05 * px, r.width - 0.24 * px, 0.1 * px), Radius.circular(0.05 * px));
      c.drawRRect(bar, Paint()
        ..color = color.withValues(alpha: 0.7)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.08 * px));
      c.drawRRect(bar, Paint()..color = color);
      return;
    }
    final rr = RRect.fromRectAndRadius(r.inflate(0.04 * px), Radius.circular(0.16 * r.width));
    if (glow) {
      c.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.2 * px
        ..color = color.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.15 * px));
    }
    c.drawRRect(rr, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.06 * px
      ..color = color);
  }

  /// 铳牌: a small red dot in the tile's upper corner.
  void _dealInMark(Canvas c, Place pl) {
    final r = _rectOf(pl);
    c.save();
    c.translate(r.center.dx, r.center.dy);
    c.rotate(pl.angle);
    final at = Offset(r.width / 2 - 0.16 * px, -r.height / 2 + 0.16 * px);
    c.drawCircle(at, 0.14 * px, Paint()..color = const Color(0xFFFFFFFF));
    c.drawCircle(at, 0.1 * px, Paint()..color = const Color(0xFFE11D48));
    c.restore();
  }

  /// The bottom of a tile as seen: its face and the side showing below it.
  double _below(Place pl) => _rectOf(pl).bottom + sideDepth(pl.look) * px * pl.scale;

  /// 铳率: one bar per opponent under your tile, as long as the risk (full at riskFull).
  void _riskBars(Canvas c, Place pl, List<double> risk) {
    final r = _rectOf(pl);
    final top = _below(pl) + 0.1 * px;
    final bh = 0.075 * px, gap = 0.04 * px;
    final box = Rect.fromLTWH(r.left + 0.04 * px, top, r.width - 0.08 * px, risk.length * (bh + gap) + gap);
    c.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(0.04 * px)), Paint()..color = const Color(dangerTrack));
    for (var j = 0; j < risk.length; j++) {
      final len = (risk[j] / riskFull).clamp(0.0, 1.0) * (box.width - 2 * gap);
      if (len <= 0) continue;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(box.left + gap, box.top + gap + j * (bh + gap), len, bh), Radius.circular(bh / 2)),
          Paint()..color = Color(dangerSides[j].color));
    }
  }

  void _insertMarker(Canvas c, TableState s, int insert) {
    final seat = s.seats[s.human];
    final ids = seat.hand;
    if (ids.isEmpty) return;
    final sp = sprites[insert < ids.length ? ids[insert] : ids.last];
    if (sp == null) return;
    final r = _rectOf(sp.to);
    final x = insert < ids.length ? r.left - 0.04 * px : r.right + 0.04 * px;
    c.drawRRect(RRect.fromLTRBR(x - 0.05 * px, r.top, x + 0.05 * px, r.bottom, Radius.circular(0.05 * px)), Paint()..color = const Color(0xFFFCD34D));
  }

  /// A row of small tiles with the copies left, in a dark box (green ring; red when furiten).
  void _waitsBox(Canvas c, Offset anchor, List<Wait> waits, {bool furiten = false, String? label, bool alignLeft = false, Set<int> dim = const {}}) {
    const tw = 0.62;
    final n = waits.length;
    final labelW = label == null ? 0.0 : 0.62;
    final bw = (0.3 + labelW + n * (tw + 0.12) + 0.18) * px;
    final bh = 1.5 * px;
    final left = alignLeft ? anchor.dx : anchor.dx - bw / 2;
    final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, anchor.dy - bh, bw, bh), Radius.circular(0.18 * px));
    c.drawRRect(box.shift(Offset(0, 0.08 * px)), Paint()
      ..color = const Color(0x99000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.25 * px));
    c.drawRRect(box, Paint()..color = const Color(0xF208140F));
    c.drawRRect(box, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (furiten ? 0.07 : 0.045) * px
      ..color = furiten ? const Color(0xFFE11D48) : emerald.withValues(alpha: 0.6));
    var x = left + 0.3 * px;
    if (label != null) {
      _text(c, label, Offset(x + 0.22 * px, box.center.dy), 0.36 * px, furiten ? const Color(0xFFFDA4AF) : const Color(0xFF6EE7B7), bold: true);
      x += labelW * px;
    }
    for (final wt in waits) {
      final cx = x + tw * px / 2;
      final faded = dim.contains(kind(wt.tile)) || wt.left == 0;
      _tile(c, Place(Offset(cx / px, (box.top + 0.62 * px) / px), 0, Look.up, tw), wt.tile, opacity: faded ? 0.45 : 1);
      _text(c, '×${wt.left}', Offset(cx, box.bottom - 0.24 * px), 0.27 * px, wt.left <= 1 ? const Color(0xFFFDA4AF) : const Color(0xB3FFFFFF));
      x += (tw + 0.12) * px;
    }
  }

  void _ownWaitsBox(Canvas c, TableState s) {
    final waits = decor.ownWaits;
    final seat = s.seats[s.human];
    if (seat.hand.isEmpty) return;
    final first = sprites[seat.hand.first];
    if (first == null) return;
    final r = _rectOf(first.to);
    if (waits != null && waits.isNotEmpty) {
      _waitsBox(c, Offset(r.left, r.top - 0.55 * px), waits, furiten: decor.ownFuriten, label: decor.ownFuriten ? '振' : '听', alignLeft: true);
    }
  }

  void _hoverWaits(Canvas c, int id, (List<Wait>, bool) w) {
    final sp = sprites[id];
    if (sp == null || w.$1.isEmpty) return;
    final r = _rectOf(sp.to);
    _waitsBox(c, Offset(r.center.dx, r.top - 0.75 * px), w.$1, furiten: w.$2, label: w.$2 ? '振' : '听');
  }

  void _seatWaits(Canvas c, TableState s) {
    for (var seat = 0; seat < decor.seatWaits.length && seat < 4; seat++) {
      final w = decor.seatWaits[seat];
      if (w == null || seat == s.human) continue;
      final rel = (seat - s.human + 4) % 4;
      final anchor = toTable(rel, const Offset(7.6, 8.4)) * px;
      _waitsBox(c, anchor + Offset(0, 0.75 * px), w.waits, furiten: w.furiten, label: w.furiten ? '振' : '听', dim: w.noRon);
    }
  }

  static String _clip(String s, int n) => s.runes.length <= n ? s : '${String.fromCharCodes(s.runes.take(n - 1))}…';

  /// Under a tile of your hand: the AI's number; the AI's choice outlined in amber,
  /// what you discarded tagged 「你」.
  void _note(Canvas c, Place pl, TileNote n) {
    final k = pl.scale;
    final tw = w * px * k, th = h * px * k;
    final centre = Offset(pl.p.dx * px, pl.p.dy * px);
    final rect = Rect.fromCenter(center: centre, width: tw, height: th);
    if (n.best) {
      final rr = RRect.fromRectAndRadius(rect.inflate(0.04 * px), Radius.circular(0.16 * tw));
      c.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.16 * px
        ..color = amber.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.12 * px));
      c.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.06 * px
        ..color = amber);
    }
    if (n.actual) {
      final tag = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(centre.dx, rect.top - 0.32 * px), width: 0.62 * px, height: 0.42 * px), Radius.circular(0.1 * px));
      c.drawRRect(tag, Paint()..color = const Color(0xFFFFFFFF));
      _text(c, '你', tag.center, 0.28 * px, const Color(0xFF000000), bold: true);
    }
    if (n.text != null) {
      // larger under the larger front-row tiles
      final size = 0.34 * px * math.max(1.0, pl.scale * 0.72);
      _text(c, n.text!, Offset(centre.dx, _below(pl) + 0.1 * px + size / 2), size,
          n.best ? amber : const Color(0xD9FFFFFF), bold: n.best);
    }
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
  void _tile(Canvas c, Place pl, String name, {double lift = 0, double opacity = 1, bool dim = false}) {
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
      if (dim) c.drawRRect(rr, Paint()..color = const Color(0x66000000));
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
