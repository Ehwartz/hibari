import 'package:flutter_test/flutter_test.dart';
import 'package:hibari/table/points.dart';

void main() {
  test('8000 behind as a child: the cheapest hand per way', () {
    // seat 0 (me, child) 25000, seat 1 33000; dealer seat 2
    final r = comebacks([25000, 33000, 21000, 21000], 0, 2, 0, 0);
    final c = r.firstWhere((c) => c.seat == 1);
    expect(c.gap, -8000);
    // ron off them closes the gap twice: ron > 4000 -> 70符2番 (4500) is the smallest
    expect(c.need![WinWay.direct], '70符2番');
    // ron off someone else: 满贯 is exactly 8000, a tie that seat 0 wins
    expect(c.need![WinWay.other], '满贯');
    // tsumo off a child target: 1600/3200 = 6400, plus their 1600 = 8000, again a tie;
    // 100符2番 and 25符4番 swing the same, lower fu first and 25 fu last
    expect(c.need![WinWay.tsumo], '50符3番');
  });

  test('ahead or tied (seat order breaks ties)', () {
    final r = comebacks([25000, 25000, 30000, 20000], 0, 0, 0, 0);
    expect(r.firstWhere((c) => c.seat == 1).need, isNull); // tie, seat 0 ranks first
    expect(r.firstWhere((c) => c.seat == 3).gap, 5000);
    final behind = comebacks([25000, 25000, 30000, 20000], 1, 0, 0, 0).firstWhere((c) => c.seat == 0);
    expect(behind.need, isNotNull); // tie, but seat 1 ranks after seat 0
  });

  test('even a yakuman is not enough', () {
    final r = comebacks([1000, 99000, 0, 0], 0, 1, 0, 0);
    expect(r.firstWhere((c) => c.seat == 1).need![WinWay.other], isNull);
  });
}
