// Where every tile goes, as a Place per tile id, computed from the state alone. The
// view animates each tile to its place, so any change (a discard, a call, a step back)
// moves the same way. Units: a tile is 1 wide; the table centre is (0, 0), the viewer
// sits at +y. Each seat is laid out in its own frame (the player at +y, their right at
// +x), turned a quarter per seat. (Same layout as godot/scripts/layout.gd, in 2D.)
import 'dart:math' as math;
import 'dart:ui';

import 'state.dart';

enum Look {
  up, // lying face up
  down, // lying face down
  own, // the viewer's own hand: standing, seen from the front
  edge, // someone else's closed hand: standing, seen from above
}

class Place {
  const Place(this.p, this.angle, this.look, [this.scale = 1.0]);
  final Offset p;
  final double angle; // radians, clockwise on screen; 0 = the glyph's top points up
  final Look look;
  final double scale;
}

const w = 1.0, h = 1.36, t = 0.78, gap = 0.035;
const consoleHalf = 3.3;
const riverZ = 4.0;
const handZ = 10.3;
const meldRight = 11.3;
const drawnGap = 0.4;
const doraScale = 0.5;
const doraZ = 0.2;
const own = 1.22; // the viewer's hand is drawn larger
const feltHalf = 12.4;
const rim = 1.5;

/// Rotate a point of seat `rel`'s frame onto the table.
Offset toTable(int rel, Offset local) {
  final th = -rel * math.pi / 2;
  final c = math.cos(th), s = math.sin(th);
  return Offset(local.dx * c - local.dy * s, local.dx * s + local.dy * c);
}

double seatAngle(int rel) => -rel * math.pi / 2;

Offset doraPos(int i) => Offset((i - 2) * (w * doraScale + 0.05), doraZ);

Map<int, Place> compute(TableState st, bool openHands) {
  final out = <int, Place>{};
  for (var i = 0; i < st.dora.length; i++) {
    out[st.dora[i]] = Place(doraPos(i), 0, Look.up, doraScale);
  }
  for (var seat = 0; seat < 4; seat++) {
    final rel = (seat - st.human + 4) % 4;
    void put(int id, double x, double z, double angle, Look look, [double scale = 1]) =>
        out[id] = Place(toTable(rel, Offset(x, z)), angle + seatAngle(rel), look, scale);
    final s = st.seats[seat];

    // river: rows of six, the third row takes the rest; riichi tile sideways
    final shown = s.river.where((r) => !r.called).toList();
    var x = 0.0;
    var row = -1;
    for (var i = 0; i < shown.length; i++) {
      final r = shown[i];
      final nrow = math.min(i ~/ 6, 2);
      if (nrow != row) {
        row = nrow;
        x = -3 * (w + gap);
      }
      final z = riverZ + row * (h + gap) + h / 2;
      if (r.riichi) {
        put(r.id, x + h / 2, z + (h - w) / 2, -math.pi / 2, Look.up);
        x += h + gap;
      } else {
        put(r.id, x + w / 2, z, 0, Look.up);
        x += w + gap;
      }
    }

    // melds from the right corner leftwards; the called tile points at whom it came from
    var right = meldRight;
    for (final m in s.melds) {
      final items = [for (final id in m.ids) (id: id, side: false, down: false)];
      if (m.type == 'ankan' && items.length == 4) {
        items[0] = (id: items[0].id, side: false, down: true);
        items[3] = (id: items[3].id, side: false, down: true);
      } else if (m.called >= 0) {
        final at = {3: 0, 2: 1, 1: items.length}[m.rel]!;
        items.insert(at, (id: m.called, side: true, down: false));
      }
      var width = -gap;
      for (final it in items) {
        width += (it.side ? h : w) + gap;
      }
      var mx = right - width;
      for (final it in items) {
        if (it.side) {
          final z = handZ + (h - w) / 2; // flush with the near edge
          put(it.id, mx + h / 2, z, -math.pi / 2, Look.up);
          if (m.added >= 0) put(m.added, mx + h / 2, z - w - gap, -math.pi / 2, Look.up);
          mx += h + gap;
        } else {
          put(it.id, mx + w / 2, handZ, 0, it.down ? Look.down : Look.up);
          mx += w + gap;
        }
      }
      right -= width + 0.3;
    }
    final meldsW = meldRight - right;

    // hand (and the drawn tile a little apart)
    final look = s.revealed || (rel != 0 && openHands)
        ? Look.up
        : rel == 0
            ? Look.own
            : Look.edge;
    final k = look == Look.own ? own : 1.0;
    final n = s.hand.length;
    final width = n * (w * k + gap) + (s.drawn >= 0 ? drawnGap + w * k : 0);
    var x0 = -width / 2 - 0.6;
    final limit = meldRight - meldsW - 0.5;
    if (x0 + width > limit) x0 = limit - width;
    final z = look == Look.own ? handZ + 0.25 : handZ;
    for (var i = 0; i < n; i++) {
      put(s.hand[i], x0 + i * (w * k + gap) + w * k / 2, z, 0, look, k);
    }
    if (s.drawn >= 0) put(s.drawn, x0 + n * (w * k + gap) + drawnGap + w * k / 2, z, 0, look, k);
  }
  return out;
}
