// Table state rebuilt from mjai events, with an id for every physical tile, so the
// view can move the very same tile from the hand to the river or into a meld. Ids
// are handed out in event order: replaying the same prefix of a log gives the same
// ids, so seeking backwards still matches the tiles up. (Same model as godot/scripts/state.gd.)
import 'dart:math' as math;

import 'tiles.dart';

class RiverTile {
  RiverTile(this.id, this.riichi, this.tsumogiri, [this.seq = 0]);
  final int id;
  final int seq; // order of the discard in the hand (all seats), for furiten
  final bool riichi; // the riichi declaration, shown sideways
  final bool tsumogiri; // discarded straight after drawing it
  bool called = false; // taken into someone's meld
}

class Meld {
  Meld(this.type, this.ids, this.called, this.rel);
  String type;
  final List<int> ids; // from the caller's hand
  final int called; // the called tile, -1 for ankan
  final int rel; // who it came from: 1 = next (right), 2 = opposite, 3 = previous (left)
  int added = -1; // kakan: the fourth tile
}

class Seat {
  final hand = <int>[]; // display order (sorted)
  int drawn = -1;
  final river = <RiverTile>[];
  final melds = <Meld>[];
  bool riichiPending = false;
  bool riichiAccepted = false;
  int riichiSeq = -1; // seq of the riichi discard
  bool stick = false; // riichi stick on the table
  bool revealed = false; // hand laid open (won, or tenpai at a draw)
}

class TableState {
  List<String> names = ['', '', '', ''];
  List<String> players = ['human', 'ai1', 'ai2', 'ai3']; // voices / avatars per seat
  String length = 'hanchan';
  int human = 0;
  bool started = false;

  /// Keep your hand sorted (off: draws go to the right, you arrange it yourself).
  bool sortOwn = true;
  int discardSeq = 0;

  /// The tile id the player clicked to discard (which copy leaves the hand); used once.
  int? pick;
  int lastDiscarder = -1; // the newest discard's seat while it is on offer (turn == -1)
  String bakaze = 'E';
  int kyoku = 1, honba = 0, kyotaku = 0, oya = 0, tilesLeft = 70, turn = -1;
  List<int> scores = [25000, 25000, 25000, 25000];
  final tileName = <int, String>{};
  final dora = <int>[];
  List<Seat> seats = List.generate(4, (_) => Seat());
  final horas = <Map<String, dynamic>>[];
  Map<String, dynamic>? ryukyoku;
  List<int>? finalScores;
  int _nextId = 0;

  int _newTile(String t) {
    tileName[_nextId] = t;
    return _nextId++;
  }

  /// Sorted by tile; hidden tiles ('?') go last and keep their order.
  void _sort(List<int> hand) {
    int key(int id) => tileName[id] == '?' ? 1000 : order(tileName[id]!);
    final idx = {for (final (i, id) in hand.indexed) id: i};
    hand.sort((a, b) => key(a) != key(b) ? key(a) - key(b) : idx[a]! - idx[b]!);
  }

  void _settle(Seat s) {
    if (s.drawn >= 0) {
      s.hand.add(s.drawn);
      s.drawn = -1;
    }
    if (sortOwn || s != seats[human]) _sort(s.hand);
  }

  static final _rnd = math.Random();

  int _take(Seat s, String t) {
    final i = s.hand.lastIndexWhere((id) => tileName[id] == t);
    if (i >= 0) return s.hand.removeAt(i);
    if (s.drawn >= 0 && tileName[s.drawn] == t) {
      final id = s.drawn;
      s.drawn = -1;
      return id;
    }
    // a hidden hand (live game): one of its unknown tiles turns out to be this one
    final hidden = [for (var k = 0; k < s.hand.length; k++) if (tileName[s.hand[k]] == '?') k];
    if (hidden.isNotEmpty) {
      final id = s.hand.removeAt(hidden[_rnd.nextInt(hidden.length)]);
      tileName[id] = t;
      return id;
    }
    if (s.drawn >= 0 && tileName[s.drawn] == '?') {
      final id = s.drawn;
      s.drawn = -1;
      tileName[id] = t;
      return id;
    }
    return _newTile(t); // not in the hand: a log we can't follow, show it anyway
  }

  /// Name a hidden hand's tiles (a win or tenpai shown): the concealed tiles become `tiles`.
  void _reveal(Seat s, List tiles, {String? drawn}) {
    if (drawn != null && s.drawn >= 0) tileName[s.drawn] = drawn;
    final ids = [...s.hand, if (drawn == null && s.drawn >= 0) s.drawn];
    if (ids.length != tiles.length || !ids.any((id) => tileName[id] == '?')) return;
    for (var k = 0; k < ids.length; k++) {
      tileName[ids[k]] = '${tiles[k]}';
    }
    _sort(s.hand);
  }

  /// Tile names of a seat's concealed tiles (hand and draw).
  List<String> concealed(int seat) => [for (final id in [...seats[seat].hand, if (seats[seat].drawn >= 0) seats[seat].drawn]) tileName[id]!];

  /// The dora indicators' names.
  List<String> get doraMarkers => [for (final id in dora) tileName[id]!];

  int seatWind(int seat) => (seat - oya + 4) % 4;

  void apply(Map<String, dynamic> ev) {
    final a = (ev['actor'] as num?)?.toInt() ?? 0;
    switch (ev['type']) {
      case 'start_game':
        names = List<String>.from(ev['names']);
        human = ((ev['human'] ?? ev['id'] ?? 0) as num).toInt();
        if (ev['players'] is List) players = List<String>.from(ev['players']);
        length = '${ev['length'] ?? 'hanchan'}';
      case 'start_kyoku':
        bakaze = ev['bakaze'];
        kyoku = ev['kyoku'];
        honba = ev['honba'];
        kyotaku = ev['kyotaku'];
        oya = ev['oya'];
        scores = [for (final v in ev['scores']) (v as num).toInt()];
        tileName.clear();
        seats = List.generate(4, (i) {
          final s = Seat();
          for (final t in ev['tehais'][i]) {
            s.hand.add(_newTile(t));
          }
          _sort(s.hand);
          return s;
        });
        dora
          ..clear()
          ..add(_newTile(ev['dora_marker']));
        tilesLeft = 70;
        turn = oya;
        started = true;
        lastDiscarder = -1;
        horas.clear();
        ryukyoku = null;
      case 'tsumo':
        final s = seats[a];
        _settle(s);
        s.drawn = _newTile(ev['pai']);
        tilesLeft--;
        turn = a;
        lastDiscarder = -1;
      case 'dahai':
        final s = seats[a];
        int id;
        if (ev['tsumogiri'] == true && s.drawn >= 0) {
          id = s.drawn;
          s.drawn = -1;
          tileName[id] = ev['pai']; // a hidden draw shows itself
        } else if (pick != null && s.hand.contains(pick) && tileName[pick] == ev['pai']) {
          id = pick!; // the copy the player clicked
          s.hand.remove(id);
        } else {
          id = _take(s, ev['pai']);
        }
        _settle(s);
        if (s.riichiPending) s.riichiSeq = discardSeq;
        pick = null;
        s.river.add(RiverTile(id, s.riichiPending, ev['tsumogiri'] == true, discardSeq++));
        s.riichiPending = false;
        turn = -1;
        lastDiscarder = a;
      case 'chi' || 'pon' || 'daiminkan':
        final target = (ev['target'] as num).toInt();
        final r = seats[target].river.last..called = true;
        lastDiscarder = -1;
        final s = seats[a];
        _settle(s);
        final ids = [for (final t in ev['consumed']) _take(s, t)];
        s.melds.add(Meld(ev['type'], ids, r.id, (target - a + 4) % 4));
        turn = a;
      case 'ankan':
        final s = seats[a];
        _settle(s);
        s.melds.add(Meld('ankan', [for (final t in ev['consumed']) _take(s, t)], -1, 0));
      case 'kakan':
        final s = seats[a];
        _settle(s);
        for (final m in s.melds) {
          if (m.type == 'pon' && kind(tileName[m.called]!) == kind(ev['pai'])) {
            m.type = 'kakan';
            m.added = _take(s, ev['pai']);
            break;
          }
        }
      case 'dora':
        dora.add(_newTile(ev['dora_marker']));
      case 'reach':
        seats[a].riichiPending = true;
      case 'reach_accepted':
        kyotaku++;
        scores[a] -= 1000;
        seats[a].stick = true;
        seats[a].riichiAccepted = true;
      case 'hora':
        for (var i = 0; i < 4; i++) {
          scores[i] += (ev['deltas'][i] as num).toInt();
          seats[i].stick = false; // the deposits go to the winner
        }
        kyotaku = 0;
        final tsumo = ev['actor'] == ev['target'];
        if (ev['tehai'] is List) _reveal(seats[a], ev['tehai'], drawn: tsumo ? ev['pai'] : null);
        seats[a].revealed = true;
        horas.add(ev);
        turn = -1;
      case 'ryukyoku':
        final tenpai = (ev['tenpai'] as List?) ?? const [];
        final tehais = (ev['tehais'] as List?) ?? const [];
        for (var i = 0; i < 4; i++) {
          scores[i] += (ev['deltas'][i] as num).toInt();
          if (i < tenpai.length && tenpai[i] == true) {
            if (i < tehais.length && tehais[i] is List) _reveal(seats[i], tehais[i]);
            seats[i].revealed = true;
          }
        }
        ryukyoku = ev;
        turn = -1;
      case 'end_game':
        finalScores = [for (final v in (ev['scores'] ?? scores)) (v as num).toInt()];
    }
  }
}

/// An event as `seat` saw it live: other hands and other players' draws hidden.
Map<String, dynamic> maskEvent(Map<String, dynamic> ev, int seat) => switch (ev['type']) {
      'start_kyoku' => {
          ...ev,
          'tehais': [
            for (final (i, h) in (ev['tehais'] as List).indexed) i == seat ? h : [for (final _ in h as List) '?'],
          ],
        },
      'tsumo' when ev['actor'] != seat => {...ev, 'pai': '?'},
      _ => ev,
    };
