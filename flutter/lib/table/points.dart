// 点差: the smallest hand that lets you overtake another player, by ron off them (直击), ron
// off someone else (出和) or tsumo, honba and riichi deposits included. Scoring as in the
// engine: no kiriage mangan (30 fu 4 han = 7700), honba 300 per ron / 100 per payer on
// tsumo, deposits to the winner.

class _Hand {
  const _Hand(this.label, this.fu, this.base, this.ron);
  final String label;
  final int fu; // 0 for limit hands
  final int base; // basic points: fu × 2^(han+2), or the limit
  final bool ron; // can be won by ron (20 fu hands are tsumo-only pinfu)
}

int _ceil100(int x) => (x + 99) ~/ 100 * 100;

final List<_Hand> _hands = () {
  final out = <_Hand>[];
  for (var han = 1; han <= 4; han++) {
    final fus = han == 1 ? [30, 40, 50, 60, 70, 80, 90, 100, 110] : [20, 25, 30, 40, 50, 60, 70, 80, 90, 100, 110];
    for (final fu in fus) {
      final base = fu * (1 << (han + 2));
      if (base >= 2000) continue; // a mangan, listed below
      out.add(_Hand('$fu符$han番', fu, base, fu != 20));
    }
  }
  for (final (label, base) in const [('满贯', 2000), ('跳满', 3000), ('倍满', 4000), ('三倍满', 6000), ('役满', 8000)]) {
    out.add(_Hand(label, 0, base, true));
  }
  return out;
}();

int _fuRank(_Hand h) => h.fu == 25 ? 1000 : h.fu;

enum WinWay { direct, other, tsumo }

const winWayNames = {WinWay.direct: '直击', WinWay.other: '出和', WinWay.tsumo: '自摸'};

/// How my score minus the target's changes when I win `h` that way.
int _swing(_Hand h, WinWay way, bool dealer, bool targetDealer, int honba, int kyotaku) {
  final pot = 1000 * kyotaku;
  if (way != WinWay.tsumo) {
    final ron = _ceil100(h.base * (dealer ? 6 : 4)) + 300 * honba;
    return ron + pot + (way == WinWay.direct ? ron : 0);
  }
  final fromDealer = _ceil100(h.base * 2);
  final fromChild = _ceil100(h.base * (dealer ? 2 : 1));
  final total = dealer ? 3 * fromChild : fromDealer + 2 * fromChild;
  final share = dealer || !targetDealer ? fromChild : fromDealer;
  return total + 300 * honba + pot + share + 100 * honba;
}

class Comeback {
  Comeback(this.seat, this.gap, [this.need]);
  final int seat;
  final int gap; // my score minus theirs
  /// The smallest hand to overtake per way (null: even a yakuman is not enough); null when ahead.
  final Map<WinWay, String?>? need;
}

/// For each other seat: the gap, and what it takes to overtake them. Ties go to the seat
/// closer to the first dealer (seat 0), as the engine ranks.
List<Comeback> comebacks(List<int> scores, int me, int oya, int honba, int kyotaku) {
  final out = <Comeback>[];
  for (var seat = 0; seat < 4; seat++) {
    if (seat == me) continue;
    final gap = scores[me] - scores[seat];
    bool passes(int d) => d > 0 || (d == 0 && me < seat);
    if (passes(gap)) {
      out.add(Comeback(seat, gap));
      continue;
    }
    final need = <WinWay, String?>{};
    for (final way in WinWay.values) {
      int sw(_Hand h) => _swing(h, way, me == oya, seat == oya, honba, kyotaku);
      final fits = _hands.where((h) => (way == WinWay.tsumo || h.ron) && passes(gap + sw(h))).toList()
        // the cheapest hand that is enough; equal points: lower fu (50符2番 rather than
        // 100符1番), 25 fu (七对子 only) last
        ..sort((a, b) {
          final d = sw(a) - sw(b);
          return d != 0 ? d : _fuRank(a) - _fuRank(b);
        });
      need[way] = fits.isEmpty ? null : fits.first.label;
    }
    out.add(Comeback(seat, gap, need));
  }
  return out;
}
