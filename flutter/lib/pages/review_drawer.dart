// 复盘摘要 (ReviewDrawer.tsx): a drawer beside the table with the agreement, the bad
// moves and every decision where you differed from the AI; a row jumps to that step.
// Also the marks on the replay's progress bar.
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/theme.dart';
import '../table/describe.dart';
import '../ui/tile_widget.dart';

/// 「打 [tile]」 or the call's name.
class MoveLabel extends StatelessWidget {
  const MoveLabel(this.label, {super.key, this.color, this.tile = 16});
  final String label;
  final Color? color;
  final double tile;
  @override
  Widget build(BuildContext context) {
    final call = callName(label);
    final st = TextStyle(fontSize: 12.5, color: color);
    if (call != null) return Text(call, style: st);
    return Row(mainAxisSize: MainAxisSize.min, children: [Text('打', style: st), const SizedBox(width: 3), TileWidget(label, width: tile)]);
  }
}

enum _Order { loss, time, bad }

class ReviewDrawer extends StatefulWidget {
  const ReviewDrawer({super.key, required this.review, required this.events, required this.index, required this.onJump, required this.onClose});
  final Review review;
  final List<Map<String, dynamic>> events;
  final int index;
  final ValueChanged<int> onJump;
  final VoidCallback onClose;

  @override
  State<ReviewDrawer> createState() => _ReviewDrawerState();
}

class _ReviewDrawerState extends State<ReviewDrawer> {
  var _order = _Order.loss;
  final _current = GlobalKey();

  @override
  void didUpdateWidget(ReviewDrawer old) {
    super.didUpdateWidget(old);
    // keep the current step's row in view while stepping through the replay
    if (old.index != widget.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _current.currentContext;
        if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 150));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.review;
    final s = r.summary;
    final rows = [
      for (final d in r.decisions)
        if (!d.match && (_order != _Order.bad || d.bad)) (d: d, at: whereIn(widget.events, d.index, r.human)),
    ];
    if (_order != _Order.time) rows.sort((a, b) => b.d.gap.compareTo(a.d.gap));

    Widget stat(String label, Widget value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 11, color: C.w(0.5))),
              value,
            ]),
          ),
        );
    const big = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, fontFeatures: tabular);

    return Container(
      width: 340,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xF206100B),
        boxShadow: [BoxShadow(color: C.b(0.45), blurRadius: 32, offset: const Offset(-14, 0))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('复盘摘要', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const Spacer(),
          IconButton(onPressed: widget.onClose, icon: Icon(Icons.close, size: 18, color: C.w(0.6)), tooltip: '收起', visualDensity: VisualDensity.compact),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          stat(
            '一致率',
            Text.rich(TextSpan(children: [
              TextSpan(text: s.rate == null ? '—' : '${(s.rate! * 100).toStringAsFixed(1)}%', style: big.copyWith(color: C.emerald300)),
              TextSpan(text: ' ${s.matches}/${s.decisions}', style: TextStyle(fontSize: 11, color: C.w(0.45))),
            ])),
          ),
          const SizedBox(width: 8),
          stat('恶手', Text('${s.bad}', style: big.copyWith(color: s.bad > 0 ? C.rose : C.emerald300))),
          const SizedBox(width: 8),
          stat('不一致', Text('${s.decisions - s.matches}', style: big)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final (o, name) in const [(_Order.loss, '按损失'), (_Order.time, '按顺序'), (_Order.bad, '只看恶手')]) ...[
            _Chip(label: name, on: _order == o, onTap: () => setState(() => _order = o)),
            const SizedBox(width: 6),
          ],
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text('没有和 AI 不一致的地方', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.w(0.45))),
                )
              : ListView(children: [
                  for (final row in rows)
                    _Row(
                      key: row.d.index == widget.index ? _current : null,
                      at: row.at,
                      d: row.d,
                      current: row.d.index == widget.index,
                      onTap: () => widget.onJump(row.d.index),
                    ),
                ]),
        ),
        const SizedBox(height: 8),
        Text('数字是 Q 差：你的选择比 AI 首选差多少（AI 的价值估计之差，不是点数）。红色是恶手。',
            style: TextStyle(fontSize: 11, height: 1.4, color: C.w(0.4))),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.w(0.2) : C.w(0.05),
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Text(label, style: TextStyle(fontSize: 12, color: on ? C.white : C.w(0.55))),
          ),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.at, required this.d, required this.current, required this.onTap});
  final String at;
  final ReviewDecision d;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: current ? C.emerald500.withValues(alpha: 0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          hoverColor: C.w(0.1),
          child: Container(
            decoration: current ? const BoxDecoration(border: Border(left: BorderSide(color: C.emerald, width: 2))) : null,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              SizedBox(width: 92, child: Text(at, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.w(0.55)))),
              Text('你 ', style: const TextStyle(fontSize: 12.5)),
              MoveLabel(d.actual),
              Text('  →  ', style: TextStyle(fontSize: 12.5, color: C.w(0.3))),
              const Text('AI ', style: TextStyle(fontSize: 12.5, color: Color(0xFFFDE68A))),
              MoveLabel(d.best, color: const Color(0xFFFDE68A)),
              const Spacer(),
              Text('−${d.gap.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12.5, color: d.bad ? C.rose : C.amber, fontFeatures: tabular)),
            ]),
          ),
        ),
      );
}
