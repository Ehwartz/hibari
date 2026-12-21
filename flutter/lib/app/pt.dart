// pt of a game for one seat, mirroring backend storage.game_point (frontend/src/lib/pt.ts).
import 'api.dart';

const _uma = [20, 10, -10, -20];

/// 1-based rank of `seat` (ties: the lower seat ranks first).
int rankOf(List<int> scores, int seat) {
  final order = [0, 1, 2, 3]..sort((a, b) => scores[b] != scores[a] ? scores[b] - scores[a] : a - b);
  return order.indexOf(seat) + 1;
}

double gamePoint(List<int> scores, int seat, String length, Settings? s) {
  final rank = rankOf(scores, seat);
  if (s?.ptMode == 'tenhou') {
    final dan = s!.ptDan.clamp(1, 10);
    final table = length == 'tonpuu' ? [60, 30, 0, -(10 * dan + 10)] : [90, 45, 0, -(15 * dan + 15)];
    return table[rank - 1].toDouble();
  }
  return (((scores[seat] - 30000) / 1000 + _uma[rank - 1] + (rank == 1 ? 20 : 0)) * 10).round() / 10;
}
