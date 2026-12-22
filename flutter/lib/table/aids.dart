// Display aids shared by the game and the replay (lib/waits.ts, lib/danger.ts,
// lib/dealin.ts, UkeirePanel.tsx): tiles you can see, your waits and furiten, other
// players' waits and the tiles they could ron (铳牌), and the deal-in risk (铳率).
// The waits come from the backend (/api/ukeire, /api/ron_waits); the rest is local.
import 'dart:convert';

import '../app/app_state.dart';
import 'state.dart';
import 'tiles.dart';

String deaka(String t) => isAka(t) ? t.substring(0, 2) : t;

/// The tile names of a meld (the called tile and a kakan's fourth included).
List<String> meldNames(TableState st, Meld m) => [
      for (final id in m.ids) st.tileName[id]!,
      if (m.called >= 0) st.tileName[m.called]!,
      if (m.added >= 0) st.tileName[m.added]!,
    ];

/// Tiles seen outside anyone's concealed hand, per kind: rivers (called tiles are in
/// the melds), melds (any kan shows all four), dora indicators.
List<int> visibleCounts(TableState st) {
  final c = List.filled(34, 0);
  void add(String t) {
    if (t != '?') c[kind(t)]++;
  }

  for (final s in st.seats) {
    for (final r in s.river) {
      if (!r.called) add(st.tileName[r.id]!);
    }
    for (final m in s.melds) {
      final names = meldNames(st, m);
      if (m.type == 'chi' || m.type == 'pon') {
        names.forEach(add);
      } else if (names.isNotEmpty && names.first != '?') {
        c[kind(names.first)] += 4;
      }
    }
  }
  st.doraMarkers.forEach(add);
  return [for (final n in c) n > 4 ? 4 : n];
}

class Wait {
  const Wait(this.tile, this.left);
  final String tile;
  final int left; // copies you can't see
}

/// Furiten of a waiting hand: a wait in your own river (舍张), or let pass since your
/// last discard (同巡) or since your riichi (立直后). The newest discard counts only once
/// it has been let pass: until the next draw you may still ron it.
bool isFuriten(TableState st, int me, Iterable<String> waits) {
  final want = {for (final w in waits) kind(w)};
  final seat = st.seats[me];
  if (seat.river.any((r) => want.contains(kind(st.tileName[r.id]!)))) return true;
  final lastOwn = seat.river.isEmpty ? -1 : seat.river.last.seq;
  final since = seat.riichiAccepted && seat.riichiSeq >= 0 ? (lastOwn < seat.riichiSeq ? lastOwn : seat.riichiSeq) : lastOwn;
  final onOffer = st.turn == -1 && st.lastDiscarder >= 0 ? st.discardSeq - 1 : -1;
  for (var i = 0; i < 4; i++) {
    if (i == me) continue;
    for (final r in st.seats[i].river) {
      if (r.seq > since && r.seq != onOffer && want.contains(kind(st.tileName[r.id]!))) return true;
    }
  }
  return false;
}

/// Discarding `discard` leaves you tenpai on `waits`: furiten at once (a wait is in your river)?
bool furitenAfter(TableState st, int me, String discard, List<Wait> waits) {
  final river = {for (final r in st.seats[me].river) kind(st.tileName[r.id]!), kind(discard)};
  return waits.any((w) => river.contains(kind(w.tile)));
}

// -- 铳率: deal-in risk from public information ------------------------------------------------
//
//   risk(tile vs opponent) = P(opponent tenpai) × P(deal in | tenpai, tile category)
//
// An estimate for ranking danger, not an exact probability (docs/ARCHITECTURE.md, deal-in risk).

class OpponentDanger {
  OpponentDanger(this.seat, this.rel, this.tenpai, this.riichi, this.risk);
  final int seat, rel; // rel: 3 = 上家 (left), 2 = 对家, 1 = 下家 (right)
  final double tenpai;
  final bool riichi;
  final List<double> risk; // by kind, 0..1
}

/// Display order and colours: 上家, 对家, 下家.
const dangerSides = [(rel: 3, label: '上家', color: 0xFF3D93DC), (rel: 2, label: '对家', color: 0xFFC98420), (rel: 1, label: '下家', color: 0xFFD9579A)];
const dangerTrack = 0xFF10201A;
const riskFull = 0.14; // a bar this long is full

const _oneSideOpen = [5.5, 7.5, 8.5];
const _oneSideBlocked = [1.8, 3.3, 4.5];
const _honorByUnseen = [0.0, 1.2, 3.0, 7.0, 8.0];

List<int> _seenBy(TableState st, int me) {
  final c = visibleCounts(st);
  for (final t in st.concealed(me)) {
    if (t != '?') c[kind(t)]++;
  }
  return [for (final n in c) n > 4 ? 4 : n];
}

double _tenpaiProb(TableState st, int seat) {
  final s = st.seats[seat];
  if (s.riichiSeq >= 0 || s.riichiAccepted) return 1;
  final calls = s.melds.where((m) => m.type != 'ankan').length;
  final turn = s.river.length;
  if (calls == 0) return (0.02 + (turn - 5) * 0.045).clamp(0.02, 0.6);
  final base = const [0.25, 0.5, 0.75, 0.92][(calls > 4 ? 4 : calls) - 1];
  return (base * (0.6 + 0.04 * turn)).clamp(0, 0.95);
}

/// Kinds the opponent cannot ron: their own discards, and anything after their riichi.
Set<int> _genbutsu(TableState st, int seat) {
  final s = st.seats[seat];
  final safe = {for (final r in s.river) kind(st.tileName[r.id]!)};
  if (s.riichiSeq >= 0) {
    for (final o in st.seats) {
      for (final r in o.river) {
        if (r.seq > s.riichiSeq) safe.add(kind(st.tileName[r.id]!));
      }
    }
  }
  return safe;
}

double _rate(int k, Set<int> safe, List<int> visible) {
  if (safe.contains(k)) return 0;
  if (k >= 27) return _honorByUnseen[4 - visible[k]] / 100;
  final n = k % 9 + 1;
  final base = k - (n - 1);
  int at(int m) => base + m - 1;
  bool wall(int m) => visible[at(m)] >= 4;
  final bool? low = n <= 6 ? !(safe.contains(at(n + 3)) || wall(n + 1) || wall(n + 2)) : null;
  final bool? high = n >= 4 ? !(safe.contains(at(n - 3)) || wall(n - 1) || wall(n - 2)) : null;
  double rate;
  if (low == null || high == null) {
    final edge = (n < 10 - n ? n : 10 - n) - 1;
    rate = (low ?? high)! ? _oneSideOpen[edge] : _oneSideBlocked[edge];
  } else {
    final open = (low ? 1 : 0) + (high ? 1 : 0);
    rate = open == 2 ? 12.5 : (open == 1 ? (n == 5 ? 8.5 : 8.0) : (n == 5 ? 4.5 : 4.0));
  }
  if (visible[k] >= 3) rate *= 0.7; // one copy left: shanpon impossible, tanki unlikely
  return rate / 100;
}

List<OpponentDanger> computeDanger(TableState st, int me) {
  if (!st.started || st.seats[me].hand.isEmpty) return const [];
  final visible = _seenBy(st, me);
  return [
    for (final side in dangerSides)
      () {
        final seat = (me + side.rel) % 4;
        final tenpai = _tenpaiProb(st, seat);
        final safe = _genbutsu(st, seat);
        return OpponentDanger(seat, side.rel, tenpai, st.seats[seat].riichiSeq >= 0,
            [for (var k = 0; k < 34; k++) tenpai * _rate(k, safe, visible)]);
      }(),
  ];
}

/// Risks of one tile, in dangerSides order.
List<double> tileRisks(List<OpponentDanger> danger, String tile) => [for (final d in danger) d.risk[kind(deaka(tile))]];

// -- backend: waits and ukeire --------------------------------------------------------------

class UkeireOption {
  UkeireOption(Map j)
      : discard = j['discard'] as String?,
        shanten = (j['shanten'] as num).toInt(),
        tiles = [for (final t in j['tiles']) Wait(t['tile'], (t['left'] as num).toInt())],
        total = (j['total'] as num).toInt();
  final String? discard;
  final int shanten, total;
  final List<Wait> tiles;
}

class Ukeire {
  Ukeire(Map j)
      : discard = j['discard'] == true,
        options = [for (final o in j['options']) UkeireOption(o)];
  final bool discard;
  final List<UkeireOption> options;
}

/// Backend answers, cached by their request (the same hand asks once).
class AidCache {
  static final _ukeire = <String, Future<Ukeire>>{};
  static final _ron = <String, Future<List<({List<String> waits, List<String> ron})>>>{};

  static Future<Ukeire> ukeire(List<String> hand, List<int> visible) {
    final key = jsonEncode([hand, visible]);
    if (_ukeire.length > 300) _ukeire.clear();
    return _ukeire[key] ??= App.api.post('/api/ukeire', {'hand': hand, 'visible': visible}).then((r) => Ukeire(r));
  }

  static Future<List<({List<String> waits, List<String> ron})>> ronWaits(String bakaze, List<Map<String, dynamic>> seats) {
    final key = jsonEncode([bakaze, seats]);
    if (_ron.length > 300) _ron.clear();
    return _ron[key] ??= App.api.post('/api/ron_waits', {'bakaze': bakaze, 'seats': seats}).then((r) => [
          for (final s in r['seats']) (waits: [for (final t in s['waits']) '$t'], ron: [for (final t in s['ron']) '$t']),
        ]);
  }
}

/// Your waits: after each tenpai discard (your turn) and of the hand itself (waiting).
class OwnWaits {
  OwnWaits(this.byDiscard, this.hand);
  final Map<int, List<Wait>> byDiscard; // by the discard's kind
  final List<Wait>? hand;
}

/// Your waits, or null when not computable (hidden tiles, a call's discard pending).
Future<OwnWaits?> ownWaits(TableState st, int me) async {
  final concealed = st.concealed(me);
  if (concealed.isEmpty || concealed.length % 3 == 0 || concealed.contains('?')) return null;
  final r = await AidCache.ukeire(concealed, List.filled(34, 0));
  final seen = visibleCounts(st);
  for (final t in concealed) {
    seen[kind(t)]++;
  }
  List<Wait> left(List<Wait> ws) => [for (final w in ws) Wait(w.tile, (4 - seen[kind(w.tile)]).clamp(0, 4))];
  final byDiscard = <int, List<Wait>>{};
  List<Wait>? hand;
  for (final o in r.options) {
    if (o.shanten != 0) continue;
    if (o.discard == null) {
      hand = left(o.tiles);
    } else {
      byDiscard[kind(o.discard!)] = left(o.tiles);
    }
  }
  return OwnWaits(byDiscard, hand);
}

/// Another player's waits (replay, 别家听牌).
class SeatWaits {
  SeatWaits(this.waits, this.noRon, this.furiten);
  final List<Wait> waits;
  final Set<int> noRon; // waits without a yaku
  final bool furiten;
}

class RonInfo {
  RonInfo(this.dealIn, this.seats);
  final List<Set<int>> dealIn; // per seat: kinds in its hand someone else could ron (铳牌)
  final List<SeatWaits?> seats;
}

/// Every player's waits and the 铳牌 (needs every hand: the replay's open table).
Future<RonInfo?> ronInfo(TableState st) async {
  const winds = ['E', 'S', 'W', 'N'];
  final seats = <Map<String, dynamic>>[];
  for (var i = 0; i < 4; i++) {
    final s = st.seats[i];
    final hand = [for (final id in s.hand) st.tileName[id]!, if (!s.riichiAccepted && s.drawn >= 0) st.tileName[s.drawn]!];
    if (hand.contains('?')) return null;
    seats.add({
      'hand': hand,
      'melds': [
        for (final m in s.melds)
          {
            'type': m.type,
            'tiles': m.type == 'chi' || m.type == 'pon' ? meldNames(st, m) : List.filled(4, deaka(meldNames(st, m).first)),
          },
      ],
      'riichi': s.riichiAccepted,
      'wind': winds[(i - st.oya + 4) % 4],
    });
  }
  final r = await AidCache.ronWaits(st.bakaze, seats);
  final seen = visibleCounts(st);
  final waits = <SeatWaits?>[];
  for (var i = 0; i < 4; i++) {
    final w = r[i];
    if (w.waits.isEmpty) {
      waits.add(null);
      continue;
    }
    final own = List.filled(34, 0);
    for (final t in seats[i]['hand'] as List<String>) {
      own[kind(t)]++;
    }
    final ron = {for (final t in w.ron) kind(t)};
    waits.add(SeatWaits(
      [for (final t in w.waits) Wait(t, (4 - seen[kind(t)] - own[kind(t)]).clamp(0, 4))],
      {for (final t in w.waits) if (!ron.contains(kind(t))) kind(t)},
      isFuriten(st, i, w.waits),
    ));
  }
  final threats = [for (var i = 0; i < 4; i++) waits[i] != null && !waits[i]!.furiten ? {for (final t in r[i].ron) kind(t)} : <int>{}];
  return RonInfo([for (var h = 0; h < 4; h++) {for (var i = 0; i < 4; i++) if (i != h) ...threats[i]}], waits);
}
