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

// The front row (game screen): your hand and melds large, along the cloth's near edge,
// which runs `frontExtra` further toward you to make room; the hand starts at `handLeft`
// and stays there (a draw or a discard does not shift it), the melds sit at the right.
const ownBig = 1.85, ownMeld = 1.35;
const frontExtra = 4.1;
const handLeft = -12.3; // 13 tiles centred, the draw to their right
const frontBottom = feltHalf + frontExtra - 0.95; // where the tiles' bottoms line up (room below for the AI's numbers and 铳率 bars)
// With the front row the side players' hands and melds sit this much toward you, leaving
// the top corners clear for the player across's card.
const sideShift = 1.6;

/// How far a tile's side shows beside its face, in tile widths: below it when the tile lies on
/// the cloth, above it for your standing hand (its top side; see sideAbove, paintTile).
double sideDepth(Look look) => look == Look.own ? 0.4 : 0.16;

bool sideAbove(Look look) => look == Look.own;

/// Rotate a point of seat `rel`'s frame onto the table.
Offset toTable(int rel, Offset local) {
  final th = -rel * math.pi / 2;
  final c = math.cos(th), s = math.sin(th);
  return Offset(local.dx * c - local.dy * s, local.dx * s + local.dy * c);
}

double seatAngle(int rel) => -rel * math.pi / 2;

Offset doraPos(int i) => Offset((i - 2) * (w * doraScale + 0.05), doraZ);

/// `doraOnTable`: the indicators lie on the console (off: a panel beside the table shows them).
/// `front`: lay your hand and melds out as the front row; the value is the cloth's half width.
Map<int, Place> compute(TableState st, bool openHands, {bool doraOnTable = true, double? front}) {
  final out = <int, Place>{};
  for (var i = 0; doraOnTable && i < st.dora.length; i++) {
    out[st.dora[i]] = Place(doraPos(i), 0, Look.up, doraScale);
  }
  for (var seat = 0; seat < 4; seat++) {
    final rel = (seat - st.human + 4) % 4;
    void put(int id, double x, double z, double angle, Look look, [double scale = 1]) =>
        out[id] = Place(toTable(rel, Offset(x, z)), angle + seatAngle(rel), look, scale);
    // a side player's hand and melds, moved toward the viewer (front row only)
    final along = front != null && rel.isOdd ? sideShift * toTable(rel, const Offset(1, 0)).dy.sign : 0.0;
    void putRow(int id, double x, double z, double angle, Look look, [double scale = 1]) => put(id, x + along, z, angle, look, scale);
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

    if (rel == 0 && front != null) {
      _frontRow(s, front, put);
      continue;
    }

    // hand and melds as one row centred on the seat's axis (as in 0.3.0): the hand, room for a
    // draw (always kept, so drawing moves nothing), then the melds, the first one rightmost
    final look = s.revealed || (rel != 0 && openHands)
        ? Look.up
        : rel == 0
            ? Look.own
            : Look.edge;
    final k = look == Look.own ? own : 1.0;
    final seatRow = _row(s, k);
    final step = w * k + gap;
    final z = look == Look.own ? handZ + 0.25 + sideDepth(look) * k : handZ;
    for (var i = 0; i < s.hand.length; i++) {
      putRow(s.hand[i], seatRow.x0 + i * step + w * k / 2, z, 0, look, k);
    }
    if (s.drawn >= 0) putRow(s.drawn, seatRow.x0 + s.hand.length * step + drawnGap + w * k / 2, z, 0, look, k);
    var right = seatRow.x0 + seatRow.width;
    for (final m in s.melds) {
      final items = _meldItems(m);
      final width = _meldWidth(items, 1);
      var mx = right - width;
      for (final it in items) {
        if (it.side) {
          final z = handZ + (h - w) / 2; // flush with the near edge
          putRow(it.id, mx + h / 2, z, -math.pi / 2, Look.up);
          if (m.added >= 0) putRow(m.added, mx + h / 2, z - w - gap, -math.pi / 2, Look.up);
          mx += h + gap;
        } else {
          putRow(it.id, mx + w / 2, handZ, 0, it.down ? Look.down : Look.up);
          mx += w + gap;
        }
      }
      right -= width + _meldSpace;
    }
  }
  return out;
}

const _meldSpace = 0.3, _handToMelds = 0.6;

double _meldWidth(List<({int id, bool side, bool down})> items, double k) {
  var width = -gap;
  for (final it in items) {
    width += (it.side ? h : w) * k + gap;
  }
  return width;
}

/// A seat's row outside the front row: where the hand starts and the whole row's width.
({double x0, double width}) _row(Seat s, double k) {
  final hand = s.hand.length * (w * k + gap) + drawnGap + w * k;
  var melds = 0.0;
  for (final m in s.melds) {
    melds += _meldWidth(_meldItems(m), 1) + _meldSpace;
  }
  final width = hand + (s.melds.isEmpty ? 0 : _handToMelds + melds - _meldSpace);
  return (x0: -width / 2, width: width);
}

/// Where another player's hand starts, along their side (their frame; for the player across
/// it shows at the right end on screen): their card goes just beyond it.
double handStart(Seat s) => _row(s, 1).x0;

typedef _Put = void Function(int id, double x, double z, double angle, Look look, [double scale]);

/// Melds as above with the called tile turned toward whom it came from.
List<({int id, bool side, bool down})> _meldItems(Meld m) {
  final items = [for (final id in m.ids) (id: id, side: false, down: false)];
  if (m.type == 'ankan' && items.length == 4) {
    items[0] = (id: items[0].id, side: false, down: true);
    items[3] = (id: items[3].id, side: false, down: true);
  } else if (m.called >= 0) {
    final at = {3: 0, 2: 1, 1: items.length}[m.rel]!;
    items.insert(at, (id: m.called, side: true, down: false));
  }
  return items;
}

void _frontRow(Seat s, double halfW, _Put put) {
  const km = ownMeld, k = ownBig;
  // melds from the right leftwards, bottoms on the line; an added kan tile on top of the sideways one
  var right = math.min(26.0, halfW - 1.2);
  for (final m in s.melds) {
    final items = _meldItems(m);
    var width = -gap;
    for (final it in items) {
      width += (it.side ? h : w) * km + gap;
    }
    var mx = right - width;
    for (final it in items) {
      if (it.side) {
        final z = frontBottom - sideDepth(Look.up) * km - w * km / 2;
        put(it.id, mx + h * km / 2, z, -math.pi / 2, Look.up, km);
        if (m.added >= 0) put(m.added, mx + h * km / 2, z - w * km - gap, -math.pi / 2, Look.up, km);
        mx += h * km + gap;
      } else {
        final look = it.down ? Look.down : Look.up;
        put(it.id, mx + w * km / 2, frontBottom - sideDepth(look) * km - h * km / 2, 0, look, km);
        mx += w * km + gap;
      }
    }
    right -= width + 0.4 * km;
  }
  // the hand from its left end; room for a draw is always kept, so drawing moves nothing
  final look = s.revealed ? Look.up : Look.own;
  final step = w * k + gap;
  final n = s.hand.length;
  final full = n * step + drawnGap * k + w * k;
  var x0 = handLeft;
  if (x0 + full > right - 0.6) x0 = right - 0.6 - full;
  final z = frontBottom - (sideAbove(look) ? 0 : sideDepth(look) * k) - h * k / 2;
  for (var i = 0; i < n; i++) {
    put(s.hand[i], x0 + i * step + w * k / 2, z, 0, look, k);
  }
  if (s.drawn >= 0) put(s.drawn, x0 + n * step + drawnGap * k + w * k / 2, z, 0, look, k);
}
