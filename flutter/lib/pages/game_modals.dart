// The game page's overlays (Overlays.tsx): auto-play switches, the call buttons, the
// hand's opening banner, the result and end screens, the quit dialog.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/prefs.dart';
import '../app/pt.dart';
import '../app/theme.dart';
import '../pages/settings_page.dart' show ptRuleText;
import '../table/aids.dart' show meldNames;
import '../table/state.dart';
import '../table/tiles.dart';
import '../ui/tile_widget.dart';

// -- auto-play (left side) ---------------------------------------------------------------------

class AutoPanel extends StatelessWidget {
  const AutoPanel({super.key});

  static const _items = [
    (Aid.autoSort, '关闭后不自动排序：留下的摸牌放在最右边，可以拖动手牌自己整理'),
    (Aid.autoWin, '能荣和 / 自摸时自动和牌'),
    (Aid.noCalls, '别人打牌时自动跳过吃、碰、明杠（不会跳过荣和）'),
    (Aid.autoTsumogiri, '每次摸牌后自动打出（不立直、不暗杠；能自摸时不会自动打出）'),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Prefs.changed,
        builder: (context, _, _) => Container(
          width: 140,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: C.b(0.35), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            for (final (aid, tip) in _items)
              Tooltip(
                message: tip,
                child: InkWell(
                  onTap: () => aid.on = !aid.on,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Row(children: [
                      Text(aid.label, style: TextStyle(fontSize: 13, color: C.w(0.85))),
                      const Spacer(),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 32,
                        height: 18,
                        padding: const EdgeInsets.all(2),
                        alignment: aid.on ? Alignment.centerRight : Alignment.centerLeft,
                        decoration: BoxDecoration(color: aid.on ? C.emerald500 : C.w(0.2), borderRadius: BorderRadius.circular(99)),
                        child: Container(width: 14, height: 14, decoration: const BoxDecoration(color: C.white, shape: BoxShape.circle)),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      );
}

// -- call buttons -----------------------------------------------------------------------------

const _toneWin = [Color(0xFFF43F5E), Color(0xFFB91C1C)];
const _toneRiichi = [Color(0xFFFBBF24), Color(0xFFEA580C)];
const _toneCall = [Color(0xFF0EA5E9), Color(0xFF1D4ED8)];
const _tonePass = [Color(0xFF64748B), Color(0xFF334155)];

class ActionBar extends StatefulWidget {
  const ActionBar({super.key, required this.actions, required this.onAction});
  final List<Map<String, dynamic>> actions;
  final void Function(Map<String, dynamic>) onAction;
  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  String? _open;

  List<({String key, String label, List<Color> tone, List<Map<String, dynamic>> options})> _groups() {
    final acts = widget.actions;
    final out = <({String key, String label, List<Color> tone, List<Map<String, dynamic>> options})>[];
    void add(String key, String label, List<Color> tone, bool Function(Map<String, dynamic>) pred) {
      final o = acts.where(pred).toList();
      if (o.isNotEmpty) out.add((key: key, label: label, tone: tone, options: o));
    }

    add('hora', acts.any((a) => a['type'] == 'hora' && a['actor'] == a['target']) ? '自摸' : '荣和', _toneWin, (a) => a['type'] == 'hora');
    add('reach', '立直', _toneRiichi, (a) => a['type'] == 'reach');
    add('kan', '杠', _toneCall, (a) => const {'daiminkan', 'ankan', 'kakan'}.contains(a['type']));
    add('pon', '碰', _toneCall, (a) => a['type'] == 'pon');
    add('chi', '吃', _toneCall, (a) => a['type'] == 'chi');
    add('ryukyoku', '九种九牌', _tonePass, (a) => a['type'] == 'ryukyoku');
    add('none', '跳过', _tonePass, (a) => a['type'] == 'none');
    return out;
  }

  static List<String> _tiles(Map<String, dynamic> a) => switch (a['type']) {
        'chi' || 'pon' || 'daiminkan' || 'ankan' => [for (final t in a['consumed']) '$t'],
        'kakan' => ['${a['pai']}'],
        _ => const [],
      };

  @override
  Widget build(BuildContext context) {
    final groups = _groups();
    final open = groups.where((g) => g.key == _open).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      if (open != null && open.options.length > 1)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: C.b(0.6), borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final a in open.options)
              InkWell(
                onTap: () => widget.onAction(a),
                borderRadius: BorderRadius.circular(8),
                hoverColor: C.w(0.15),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(children: [for (final t in _tiles(a)) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 28))]),
                ),
              ),
          ]),
        ),
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (final g in groups)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: _CallButton(
              label: g.label,
              tone: g.tone,
              onTap: () => g.options.length > 1 ? setState(() => _open = _open == g.key ? null : g.key) : widget.onAction(g.options.first),
            ),
          ),
      ]),
    ]);
  }
}

class _CallButton extends StatefulWidget {
  const _CallButton({required this.label, required this.tone, required this.onTap});
  final String label;
  final List<Color> tone;
  final VoidCallback onTap;
  @override
  State<_CallButton> createState() => _CallButtonState();
}

class _CallButtonState extends State<_CallButton> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            constraints: const BoxConstraints(minWidth: 84),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [for (final c in widget.tone) _hover ? Color.lerp(c, Colors.white, 0.12)! : c],
              ),
              border: Border.all(color: C.w(0.25)),
              boxShadow: [BoxShadow(color: C.b(0.4), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Text(widget.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 3)),
          ),
        ),
      );
}

// -- the hand's opening banner -----------------------------------------------------------------

class IntroBanner extends StatelessWidget {
  const IntroBanner({super.key, required this.round, required this.sub, required this.ms});
  final String round, sub;
  final int ms;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: ms),
          builder: (context, t, child) {
            // in, hold, out
            final a = t < 0.15 ? t / 0.15 : (t > 0.75 ? (1 - t) / 0.25 : 1.0);
            final k = t < 0.15 ? 0.92 + 0.08 * (t / 0.15) : 1.0;
            return Opacity(opacity: a.clamp(0, 1), child: Transform.scale(scale: k, child: child));
          },
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 24),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1611),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0x66FCD34D)),
                boxShadow: [BoxShadow(color: C.b(0.6), blurRadius: 40)],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(round, style: const TextStyle(fontSize: 56, height: 1.2, fontWeight: FontWeight.w900, letterSpacing: 11, color: Color(0xFFFDE68A))),
                const SizedBox(height: 4),
                Text(sub, style: TextStyle(fontSize: 18, letterSpacing: 1.5, color: C.w(0.8))),
              ]),
            ),
          ),
        ),
      );
}

// -- result / end screens ------------------------------------------------------------------------

/// Appears `at` ms after the screen opens: fades in and rises a little.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.at, required this.child, this.pop = false});
  final int at;
  final Widget child;
  final bool pop;
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> {
  bool _on = false;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer(Duration(milliseconds: widget.at), () {
      if (mounted) setState(() => _on = true);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: _on ? 1 : 0,
        duration: const Duration(milliseconds: 260),
        child: AnimatedSlide(
          offset: _on ? Offset.zero : const Offset(0, 0.25),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          child: AnimatedScale(scale: _on || !widget.pop ? 1 : 1.4, duration: const Duration(milliseconds: 220), child: widget.child),
        ),
      );
}

/// A number counting up from 0 after `wait` ms.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.wait, this.style});
  final int value, wait;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: wait + 700),
        builder: (context, t, _) {
          final k = ((t * (wait + 700) - wait) / 700).clamp(0.0, 1.0);
          final e = 1 - (1 - k) * (1 - k) * (1 - k);
          return Text('${(value * e).round()}', style: style);
        },
      );
}

Widget _modal(Widget child) => Container(
      color: C.b(0.55),
      alignment: Alignment.center,
      child: Container(
        width: 820,
        constraints: const BoxConstraints(maxHeight: 820),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xF213241C),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: C.w(0.15)),
          boxShadow: [BoxShadow(color: C.b(0.6), blurRadius: 40)],
        ),
        child: SingleChildScrollView(child: child),
      ),
    );

const _seatWind = ['东', '南', '西', '北'];

class ResultModal extends StatelessWidget {
  const ResultModal({super.key, required this.st, this.onClose});
  final TableState st;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    // staged reveal: name, the hand tile by tile, the winning tile, dora, each yaku, the total;
    // a second winner (double ron) follows the first. Times in ms after the screen opens.
    const yakuAt = 650, yakuStep = 110;
    final starts = <int>[];
    var end = 120;
    for (final h in st.horas) {
      starts.add(end);
      end += yakuAt + (h['yaku'] as List).length * yakuStep + 650;
    }
    final total = [
      for (var s = 0; s < 4; s++)
        st.horas.fold<int>(0, (a, h) => a + ((h['deltas'] as List)[s] as num).toInt()) + (((st.ryukyoku?['deltas'] as List?)?[s] as num?)?.toInt() ?? 0),
    ];
    final children = <Widget>[];
    for (final (i, h) in st.horas.indexed) {
      final a = (h['actor'] as num).toInt(), tg = (h['target'] as num).toInt();
      final tsumo = a == tg;
      final yaku = [for (final y in h['yaku'] as List) (name: y[0] as String, han: (y[1] as num).toInt())];
      final han = (h['han'] as num).toInt(), fu = (h['fu'] as num).toInt();
      final isYakuman = yaku.any((y) => yakuman.contains(y.name));
      final limit = limitName(han, fu, isYakuman);
      final hand = [for (final t in (h['tehai'] as List? ?? st.concealed(a).where((t) => t != h['pai']))) '$t'];
      final t0 = starts[i];
      final sumAt = t0 + yakuAt + yaku.length * yakuStep + 80;
      final melds = st.seats[a].melds;
      if (i > 0) children.add(Divider(height: 48, color: C.w(0.1)));
      children.addAll([
        Reveal(
          at: t0,
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Text(st.names[a], style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: tsumo ? const Color(0xFFE11D48) : const Color(0xFFEA580C), borderRadius: BorderRadius.circular(4)),
              child: Text(tsumo ? '自摸' : '荣和', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            if (!tsumo) ...[const SizedBox(width: 12), Text('放铳：${st.names[tg]}', style: TextStyle(fontSize: 14, color: C.w(0.6)))],
          ]),
        ),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (j, t) in hand.indexed) Reveal(at: t0 + 80 + j * 22, child: Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 40))),
          const SizedBox(width: 14),
          Reveal(
            at: t0 + 80 + hand.length * 22 + 60,
            pop: true,
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: C.amber.withValues(alpha: 0.6), blurRadius: 14)]),
              child: TileWidget('${h['pai']}', width: 40),
            ),
          ),
          const SizedBox(width: 14),
          for (final m in melds)
            Reveal(
              at: t0 + 120,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(children: [for (final t in meldNames(st, m)) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 30))]),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Reveal(
          at: t0 + yakuAt - 150,
          child: Row(children: [
            _markers('宝牌', st.doraMarkers),
            const SizedBox(width: 24),
            if ((h['ura_markers'] as List?)?.isNotEmpty ?? false) _markers('里宝牌', [for (final t in h['ura_markers']) '$t']),
          ]),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 40, runSpacing: 4, children: [
          for (final (k, y) in yaku.indexed)
            Reveal(
              at: t0 + yakuAt + k * yakuStep,
              child: Container(
                width: 340,
                padding: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.05)))),
                child: Row(children: [
                  Text(yakuCn[y.name] ?? y.name, style: const TextStyle(fontSize: 16)),
                  const Spacer(),
                  Text(yakuman.contains(y.name) ? '役满' : '${y.han} 番', style: TextStyle(fontSize: 16, color: C.w(0.7))),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Reveal(
          at: sumAt,
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            if (!isYakuman) Text('$han 番 $fu 符', style: TextStyle(fontSize: 18, color: C.w(0.8))),
            if (limit.isNotEmpty) ...[
              const SizedBox(width: 16),
              Text(limit, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFFFCD34D))),
            ],
            const Spacer(),
            CountUp(
              value: ((h['deltas'] as List)[a] as num).toInt(),
              wait: 100,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Color(0xFFFDE68A), fontFeatures: tabular),
            ),
            const Text(' 点', style: TextStyle(fontSize: 18, color: Color(0xFFFDE68A))),
          ]),
        ),
      ]);
    }
    final r = st.ryukyoku;
    if (r != null) {
      final tenpai = (r['tenpai'] as List?) ?? const [];
      final hands = (r['tehais'] as List?) ?? const [];
      children.addAll([
        Text(ryukyokuCn[r['reason'] ?? 'exhaustive'] ?? '${r['reason']}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        for (var s = 0; s < 4; s++)
          Reveal(
            at: 150 + s * 110,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                SizedBox(width: 110, child: Text(st.names[s], overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14))),
                Container(
                  width: 48,
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  decoration: BoxDecoration(color: s < tenpai.length && tenpai[s] == true ? C.emerald600 : C.w(0.1), borderRadius: BorderRadius.circular(4)),
                  child: Text(s < tenpai.length && tenpai[s] == true ? '听牌' : '未听',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: s < tenpai.length && tenpai[s] == true ? C.white : C.w(0.5))),
                ),
                const SizedBox(width: 16),
                if (s < tenpai.length && tenpai[s] == true) ...[
                  for (final t in (s < hands.length && hands[s] is List ? hands[s] as List : st.concealed(s)))
                    Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget('$t', width: 26)),
                  const SizedBox(width: 12),
                  for (final m in st.seats[s].melds)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Row(children: [for (final t in meldNames(st, m)) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 22))]),
                    ),
                ],
              ]),
            ),
          ),
      ]);
    }
    final changesAt = st.horas.isNotEmpty ? end - 350 : 650;
    children.addAll([
      Divider(height: 32, color: C.w(0.1)),
      Row(children: [
        for (var s = 0; s < 4; s++)
          Expanded(
            child: Reveal(
              at: changesAt + s * 70,
              child: Container(
                margin: EdgeInsets.only(right: s < 3 ? 8 : 0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(8)),
                child: Column(children: [
                  Text('${_seatWind[st.seatWind(s)]} · ${st.names[s]}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.w(0.6))),
                  Text('${st.scores[s]}', style: const TextStyle(fontSize: 18, fontFeatures: tabular)),
                  Text(total[s] == 0 ? '±0' : (total[s] > 0 ? '+${total[s]}' : '${total[s]}'),
                      style: TextStyle(fontSize: 14, color: total[s] > 0 ? C.emerald300 : (total[s] < 0 ? C.rose : C.w(0.4)), fontFeatures: tabular)),
                ]),
              ),
            ),
          ),
      ]),
      if (onClose != null)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Align(
            alignment: Alignment.centerRight,
            child: _Primary(label: '确定', onTap: onClose!),
          ),
        ),
    ]);
    return _modal(Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  }

  Widget _markers(String label, List<String> tiles) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12, color: C.w(0.6))),
        const SizedBox(height: 4),
        Row(children: [for (final t in tiles) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 24))]),
      ]);
}

class EndModal extends StatelessWidget {
  const EndModal({super.key, required this.st, this.actions = const []});
  final TableState st;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final sc = st.finalScores ?? st.scores;
    final order = [0, 1, 2, 3]..sort((a, b) => sc[b] != sc[a] ? sc[b] - sc[a] : a - b);
    final s = App.settings.value;
    return _modal(Column(children: [
      const Text('终局', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 6)),
      const SizedBox(height: 4),
      if (s != null) Text(ptRuleText(s), style: TextStyle(fontSize: 12, color: C.w(0.45))),
      const SizedBox(height: 24),
      for (final (rank, seat) in order.indexed)
        Reveal(
          at: 100 + rank * 120,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: rank == 0 ? C.amber.withValues(alpha: 0.15) : C.w(0.05),
              borderRadius: BorderRadius.circular(12),
              border: rank == 0 ? Border.all(color: C.amber.withValues(alpha: 0.5)) : null,
            ),
            child: Row(children: [
              SizedBox(width: 40, child: Text('${rank + 1}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: C.w(0.8)))),
              Expanded(
                child: Text(st.names[seat],
                    style: TextStyle(fontSize: 18, color: seat == st.human ? C.emerald300 : C.white, fontWeight: seat == st.human ? FontWeight.w600 : null)),
              ),
              Text('${sc[seat]}', style: const TextStyle(fontSize: 22, fontFeatures: tabular)),
              SizedBox(
                width: 90,
                child: () {
                  final p = gamePoint(sc, seat, st.length, s);
                  return Text('${p >= 0 ? '+' : ''}${p.toStringAsFixed(1)}',
                      textAlign: TextAlign.right, style: TextStyle(fontSize: 16, color: p >= 0 ? C.emerald300 : C.rose, fontFeatures: tabular));
                }(),
              ),
            ]),
          ),
        ),
      if (actions.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            for (final a in actions) Padding(padding: const EdgeInsets.only(left: 12), child: a),
          ]),
        ),
    ]));
  }
}

class _Primary extends StatelessWidget {
  const _Primary({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: C.emerald600,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          hoverColor: C.w(0.1),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
            child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
      );
}

/// 退出这局对局？ → 'save' | 'drop' | null (go on).
class QuitDialog extends StatelessWidget {
  const QuitDialog({super.key});
  @override
  Widget build(BuildContext context) {
    Widget btn(String label, String? value, {Color? color, Color? text}) => SizedBox(
          width: double.infinity,
          child: Material(
            color: color ?? Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () => Navigator.pop(context, value),
              borderRadius: BorderRadius.circular(10),
              hoverColor: C.w(0.1),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: text)),
              ),
            ),
          ),
        );
    return Dialog(
      backgroundColor: const Color(0xFF13241C),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.w(0.15))),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('退出这局对局？', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('对局还没有结束。可以保存已经打完的部分（记为未完成，可在「牌谱」里回放，不计入数据和练习），也可以直接放弃。',
                style: TextStyle(fontSize: 13, height: 1.6, color: C.w(0.65))),
            const SizedBox(height: 20),
            btn('保存牌谱并退出', 'save', color: C.emerald600),
            const SizedBox(height: 8),
            btn('不保存，直接退出', 'drop', color: C.w(0.1)),
            const SizedBox(height: 8),
            btn('继续对局', null, text: C.w(0.6)),
          ]),
        ),
      ),
    );
  }
}
