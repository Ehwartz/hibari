// Table state rebuilt from mjai events, with an id for every physical tile, so the
// view can move the very same tile from the hand to the river or into a meld. Ids
// are handed out in event order: replaying the same prefix of a log gives the same
// ids, so seeking backwards still matches the tiles up. (Same model as godot/scripts/state.gd.)
import 'tiles.dart';

class RiverTile {
  RiverTile(this.id, this.riichi, this.tsumogiri);
  final int id;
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
  bool stick = false; // riichi stick on the table
  bool revealed = false; // hand laid open (won, or tenpai at a draw)
}

class TableState {
  List<String> names = ['', '', '', ''];
  int human = 0;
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

  void _sort(List<int> hand) => hand.sort((a, b) => order(tileName[a]!) - order(tileName[b]!));

  void _settle(Seat s) {
    if (s.drawn >= 0) {
      s.hand.add(s.drawn);
      s.drawn = -1;
    }
    _sort(s.hand);
  }

  int _take(Seat s, String t) {
    final i = s.hand.indexWhere((id) => tileName[id] == t);
    if (i >= 0) return s.hand.removeAt(i);
    if (s.drawn >= 0 && tileName[s.drawn] == t) {
      final id = s.drawn;
      s.drawn = -1;
      return id;
    }
    return _newTile(t); // not in the hand: a log we can't follow, show it anyway
  }

  int seatWind(int seat) => (seat - oya + 4) % 4;

  void apply(Map<String, dynamic> ev) {
    final a = (ev['actor'] as num?)?.toInt() ?? 0;
    switch (ev['type']) {
      case 'start_game':
        names = List<String>.from(ev['names']);
        human = ((ev['human'] ?? ev['id'] ?? 0) as num).toInt();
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
        horas.clear();
        ryukyoku = null;
      case 'tsumo':
        final s = seats[a];
        _settle(s);
        s.drawn = _newTile(ev['pai']);
        tilesLeft--;
        turn = a;
      case 'dahai':
        final s = seats[a];
        int id;
        if (ev['tsumogiri'] == true && s.drawn >= 0) {
          id = s.drawn;
          s.drawn = -1;
        } else {
          id = _take(s, ev['pai']);
        }
        _settle(s);
        s.river.add(RiverTile(id, s.riichiPending, ev['tsumogiri'] == true));
        s.riichiPending = false;
        turn = -1;
      case 'chi' || 'pon' || 'daiminkan':
        final target = (ev['target'] as num).toInt();
        final r = seats[target].river.last..called = true;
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
      case 'hora':
        for (var i = 0; i < 4; i++) {
          scores[i] += (ev['deltas'][i] as num).toInt();
          seats[i].stick = false; // the deposits go to the winner
        }
        kyotaku = 0;
        seats[a].revealed = true;
        horas.add(ev);
        turn = -1;
      case 'ryukyoku':
        final tenpai = (ev['tenpai'] as List?) ?? const [];
        for (var i = 0; i < 4; i++) {
          scores[i] += (ev['deltas'][i] as num).toInt();
          if (i < tenpai.length && tenpai[i] == true) seats[i].revealed = true;
        }
        ryukyoku = ev;
        turn = -1;
      case 'end_game':
        finalScores = [for (final v in (ev['scores'] ?? scores)) (v as num).toInt()];
    }
  }
}
