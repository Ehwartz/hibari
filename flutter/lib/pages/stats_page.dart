// 数据 (Stats.tsx): your numbers over a chosen range of finished games: rank
// distribution and trend, agreement with the AI (reviewed games), and the libriichi
// stats grouped as 和了 / 放铳 / 风格.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/theme.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

const _hue = Color(0xFF34D399); // one series: emerald

String _pct(num? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(1)}%';
String _num(num? v, [int digits = 0]) => v == null ? '—' : v.toStringAsFixed(digits);

typedef _Metric = (String key, String label, String Function(num?) fmt, String? hint);

final List<(String, List<_Metric>)> _groups = [
  (
    '和了',
    [
      ('agari_rate', '和了率', _pct, '和牌局数 / 总局数'),
      ('avg_point_per_agari', '平均打点', _num, '每次和牌平均得点'),
      ('avg_agari_jun', '平均和了巡目', (v) => _num(v, 1), null),
      ('agari_rate_after_riichi', '立直后和了率', _pct, null),
      ('agari_rate_after_fuuro', '副露后和了率', _pct, null),
      ('agari_rate_as_oya', '亲家和了率', _pct, null),
    ]
  ),
  (
    '放铳',
    [
      ('houjuu_rate', '放铳率', _pct, '放铳局数 / 总局数'),
      ('avg_point_per_houjuu', '平均铳点', (v) => _num(v == null ? null : -v), '每次放铳平均失点'),
      ('avg_houjuu_jun', '平均放铳巡目', (v) => _num(v, 1), null),
      ('houjuu_rate_after_riichi', '立直后放铳率', _pct, null),
      ('houjuu_rate_after_fuuro', '副露后放铳率', _pct, null),
    ]
  ),
  (
    '风格',
    [
      ('riichi_rate', '立直率', _pct, '立直局数 / 总局数'),
      ('fuuro_rate', '副露率', _pct, '有副露（不含暗杠）的局数 / 总局数'),
      ('avg_fuuro_num', '平均副露数', (v) => _num(v, 2), null),
      ('avg_riichi_jun', '平均立直巡目', (v) => _num(v, 1), null),
      ('chasing_riichi_rate', '追立率', _pct, null),
      ('riichi_chased_rate', '被追立率', _pct, null),
      ('ryukyoku_rate', '流局率', _pct, null),
      ('avg_point_per_round', '每局平均收支', _num, null),
    ]
  ),
];

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  List<GameMeta>? _all;
  Map<String, dynamic>? _data;
  String? _error;
  int? _range; // null = all
  String _length = 'all';
  bool _withAuto = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    App.api.logs().then((r) {
      if (!mounted) return;
      setState(() => _all = r.games.where((g) => g.finished).toList());
      _load();
    }).catchError((Object e) {
      if (mounted) setState(() => _error = '读取失败：$e');
    });
  }

  void _load() {
    final all = _all;
    if (all == null) return;
    var sel = all.where((g) => (_length == 'all' || g.length == _length) && (_withAuto || g.autoplay != 'full')).toList();
    if (_range != null) sel = sel.take(_range!).toList();
    final gen = ++_gen;
    setState(() => _data = null);
    App.api.statsFor([for (final g in sel) g.id]).then((d) {
      if (mounted && gen == _gen) setState(() => _data = d);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = '统计失败：$e');
    });
  }

  Widget _seg<T>(List<(T, String)> items, T cur, void Function(T) set) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (v, label) in items)
            Material(
              color: v == cur ? C.emerald600 : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                onTap: () {
                  set(v);
                  _load();
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Text(label, style: TextStyle(fontSize: 13, color: v == cur ? C.white : C.w(0.65))),
                ),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final s = d?['stat'] as Map<String, dynamic>?;
    final games = [for (final g in (d?['games'] as List? ?? const [])) GameMeta(g)];
    num? v(String k) => s?[k] as num?;
    return Shell(title: '数据', children: [
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: ErrorBox(_error!)),
      Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _seg<int?>([(null, '全部'), (10, '最近 10 局'), (30, '最近 30 局'), (100, '最近 100 局')], _range, (x) => _range = x),
        _seg<String>([('all', '全部'), ('hanchan', '半庄'), ('tonpuu', '东风')], _length, (x) => _length = x),
        Tooltip(
          message: '整局由 AI 代打的对局默认不计入',
          child: InkWell(
            onTap: () {
              _withAuto = !_withAuto;
              _load();
            },
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_withAuto ? Icons.check_box : Icons.check_box_outline_blank, size: 18, color: _withAuto ? C.emerald : C.w(0.5)),
              const SizedBox(width: 6),
              Text('计入代打对局', style: TextStyle(fontSize: 13, color: C.w(0.7))),
            ]),
          ),
        ),
        Text('统计口径与 libriichi（天凤）一致；只统计已完成的对局', style: TextStyle(fontSize: 13, color: C.w(0.45))),
      ]),
      const SizedBox(height: 20),
      if (_all != null && _all!.isEmpty)
        EmptyState(
          title: '还没有数据',
          text: '打完一局后，这里会显示顺位、和了、放铳等统计；复盘过的对局还有与 AI 的一致率走势。',
          action: '开始对局',
          onAction: () => App.go('/new'),
        )
      else if (s == null)
        HCard(child: Text(d != null ? '所选范围内没有对局。' : '统计中…', style: TextStyle(color: C.w(0.6))))
      else ...[
        IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Big('对局数', '${v('game') ?? 0}', '${v('round') ?? 0} 小局'),
          const SizedBox(width: 16),
          _Big('平均顺位', _num(v('avg_rank'), 2)),
          const SizedBox(width: 16),
          _Big('平均 pt', v('avg_point') == null ? '—' : '${v('avg_point')! >= 0 ? '+' : ''}${v('avg_point')!.toStringAsFixed(1)}',
              '累计 ${(v('total_point') ?? 0) >= 0 ? '+' : ''}${(v('total_point') ?? 0).toStringAsFixed(1)}'),
          const SizedBox(width: 16),
          _Big('被飞率', _pct(v('tobi_rate'))),
        ])),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 10,
              child: HCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('顺位分布', size: 14),
                  const SizedBox(height: 12),
                  _RankBars(rates: [for (var i = 1; i <= 4; i++) (v('rank_${i}_rate') ?? 0).toDouble()], total: (v('game') ?? 0).toInt()),
                ]),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 16,
              child: HCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _Title('顺位走势', '（最近 ${math.min(games.length, 50)} 局，左旧右新）'),
                  const SizedBox(height: 12),
                  _Trend(
                    games: games.take(50).toList().reversed.toList(),
                    value: (g) => g.rank.toDouble(),
                    range: (1, 4),
                    ticks: const [1, 2, 3, 4],
                    tick: (t) => '${t.round()} 位',
                    tip: (g, _, _) => '${formatDate(g.startedAt)} · ${g.length == 'tonpuu' ? '东风' : '半庄'} · ${g.rank} 位 · ${g.myScore} 点',
                    line: true,
                    invert: true,
                  ),
                ]),
              ),
            ),
          ]),
        _ReviewSection(games: games, breakdown: d?['review'] as Map<String, dynamic>?),
        for (final (title, items) in _groups) ...[
          const SizedBox(height: 24),
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.w(0.8))),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - 3 * 12) / 4;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              for (final (key, label, fmt, hint) in items)
                Tooltip(
                  message: hint ?? '',
                  child: Container(
                    width: w,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(color: C.w(0.03), borderRadius: BorderRadius.circular(8), border: Border.all(color: C.w(0.1))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: TextStyle(fontSize: 12, color: C.w(0.55))),
                      const SizedBox(height: 4),
                      Text(fmt(v(key)), style: const TextStyle(fontSize: 22, fontFeatures: tabular)),
                    ]),
                  ),
                ),
            ]);
          }),
        ],
      ],
    ]);
  }
}

class _Big extends StatelessWidget {
  const _Big(this.label, this.value, [this.sub]);
  final String label, value;
  final String? sub;
  @override
  Widget build(BuildContext context) => Expanded(
        child: HCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 13, color: C.w(0.55))),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 34, height: 1.2, fontWeight: FontWeight.w700, fontFeatures: tabular)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub!, style: TextStyle(fontSize: 12, color: C.w(0.45)))),
          ]),
        ),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.note);
  final String title, note;
  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
        TextSpan(text: title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        TextSpan(text: ' $note', style: TextStyle(fontSize: 13, color: C.w(0.45))),
      ]));
}

/// A tooltip-like box in a chart's top right corner.
Widget _chartTip(String text) => Positioned(
      top: 0,
      right: 0,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: C.b(0.8), borderRadius: BorderRadius.circular(6)),
          child: Text(text, style: const TextStyle(fontSize: 12)),
        ),
      ),
    );

// -- rank distribution ----------------------------------------------------------------------

class _RankBars extends StatefulWidget {
  const _RankBars({required this.rates, required this.total});
  final List<double> rates;
  final int total;
  @override
  State<_RankBars> createState() => _RankBarsState();
}

class _RankBarsState extends State<_RankBars> {
  int? _hover;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        const h = 180.0;
        return MouseRegion(
          onHover: (e) => setState(() => _hover = (e.localPosition.dx / w * 4).floor().clamp(0, 3)),
          onExit: (_) => setState(() => _hover = null),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(children: [
              CustomPaint(size: Size(w, h), painter: _BarsPainter(widget.rates, _hover)),
              if (_hover != null) _chartTip('${_hover! + 1} 位：${(widget.rates[_hover!] * widget.total).round()} 次 / ${widget.total} 局'),
            ]),
          ),
        );
      });
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.rates, this.hover);
  final List<double> rates;
  final int? hover;

  @override
  void paint(Canvas c, Size size) {
    const l = 8.0, r = 8.0, t = 22.0, b = 26.0;
    final W = size.width, H = size.height;
    final bw = (W - l - r) / 4;
    final mx = math.max(0.25, rates.fold<double>(0, math.max));
    final base = H - b;
    double y(double v) => t + (H - t - b) * (1 - v / mx);
    c.drawLine(Offset(l, H - b), Offset(W - r, H - b), Paint()..color = C.w(0.18));
    for (var i = 0; i < 4; i++) {
      final v = rates[i];
      final w = math.min(bw * 0.56, 64.0), x = l + i * bw + (bw - w) / 2, top = y(v);
      if (base - top >= 4) {
        c.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTRB(x, top, x + w, base), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
          Paint()..color = _hue.withValues(alpha: hover == null || hover == i ? 1 : 0.55),
        );
      }
      _label(c, '${(v * 100).toStringAsFixed(1)}%', Offset(x + w / 2, top - 6), C.w(0.85), bottom: true);
      _label(c, '${i + 1} 位', Offset(x + w / 2, H - 8), C.w(0.6), bottom: true);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) => o.hover != hover || o.rates != rates;
}

void _label(Canvas c, String text, Offset at, Color color, {bool bottom = false, bool right = false}) {
  final tp = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: 12, color: color, fontFamily: uiFont)), textDirection: TextDirection.ltr)
    ..layout();
  final dx = right ? at.dx - tp.width : at.dx - tp.width / 2;
  final dy = bottom ? at.dy - tp.height + 2 : at.dy - tp.height / 2;
  tp.paint(c, Offset(dx, dy));
}

// -- one value per game over time ----------------------------------------------------------

class _Trend extends StatefulWidget {
  const _Trend({
    required this.games,
    required this.value,
    required this.range,
    required this.ticks,
    required this.tick,
    required this.tip,
    this.line = false,
    this.invert = false,
    this.average = false,
  });
  final List<GameMeta> games; // oldest -> newest
  final double Function(GameMeta) value;
  final (double, double) range;
  final List<double> ticks;
  final String Function(double) tick;
  final String Function(GameMeta g, double v, double avg) tip;
  final bool line; // join the dots (rank trend)
  final bool invert; // smaller values at the top (rank)
  final bool average; // 5-game moving average line, dots fainter

  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  int? _hover;
  static const _l = 44.0, _r = 12.0, _t = 12.0, _b = 16.0;

  @override
  Widget build(BuildContext context) {
    final games = widget.games;
    if (games.isEmpty) return Text('无数据', style: TextStyle(fontSize: 13, color: C.w(0.45)));
    final vals = [for (final g in games) widget.value(g)];
    final avg = [
      for (var i = 0; i < vals.length; i++)
        () {
          final win = vals.sublist(math.max(0, i - 4), i + 1);
          return win.reduce((a, b) => a + b) / win.length;
        }(),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      const h = 180.0;
      final step = games.length > 1 ? (w - _l - _r) / (games.length - 1) : 0.0;
      return MouseRegion(
        onHover: (e) => setState(() => _hover = games.length > 1 ? ((e.localPosition.dx - _l) / step).round().clamp(0, games.length - 1) : 0),
        onExit: (_) => setState(() => _hover = null),
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(children: [
            CustomPaint(
              size: Size(w, h),
              painter: _TrendPainter(vals, avg, widget, _hover),
            ),
            if (_hover != null) _chartTip(widget.tip(games[_hover!], vals[_hover!], avg[_hover!])),
          ]),
        ),
      );
    });
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.vals, this.avg, this.w, this.hover);
  final List<double> vals, avg;
  final _Trend w;
  final int? hover;

  @override
  void paint(Canvas c, Size size) {
    const l = _TrendState._l, r = _TrendState._r, t = _TrendState._t, b = _TrendState._b;
    final n = vals.length;
    final step = n > 1 ? (size.width - l - r) / (n - 1) : 0.0;
    double x(int i) => n > 1 ? l + i * step : (size.width + l - r) / 2;
    final (lo, hi) = w.range;
    double y(double v) {
      final f = (v - lo) / (hi - lo == 0 ? 1 : hi - lo);
      return t + (w.invert ? f : 1 - f) * (size.height - t - b);
    }

    for (final tk in w.ticks) {
      c.drawLine(Offset(l, y(tk)), Offset(size.width - r, y(tk)), Paint()..color = C.w(0.08));
      _label(c, w.tick(tk), Offset(l - 8, y(tk)), C.w(0.5), right: true);
    }
    final line = Paint()
      ..color = _hue
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final series = w.average ? avg : (w.line ? vals : null);
    if (series != null && n > 1) {
      c.drawPath(Path()..addPolygon([for (var i = 0; i < n; i++) Offset(x(i), y(series[i]))], false), line);
    }
    if (hover != null) c.drawLine(Offset(x(hover!), t), Offset(x(hover!), size.height - b), Paint()..color = C.w(0.3));
    for (var i = 0; i < n; i++) {
      final at = Offset(x(i), y(vals[i]));
      final rad = hover == i ? 5.5 : 4.0;
      c.drawCircle(at, rad + 2, Paint()..color = const Color(0xFF0D1813));
      c.drawCircle(at, rad, Paint()..color = _hue.withValues(alpha: w.average && hover != i ? 0.45 : 1));
    }
  }

  @override
  bool shouldRepaint(_TrendPainter o) => true;
}

// -- agreement with the AI -------------------------------------------------------------------

class _ReviewSection extends StatelessWidget {
  const _ReviewSection({required this.games, required this.breakdown});
  final List<GameMeta> games;
  final Map<String, dynamic>? breakdown;

  @override
  Widget build(BuildContext context) {
    final ai = (App.settings.value?.aiName ?? '').isEmpty ? 'AI' : App.settings.value!.aiName;
    final reviewed = games.where((g) => g.review != null && g.review!.decisions > 0).take(50).toList().reversed.toList();
    if (reviewed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: HCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle('$ai 一致率', size: 14),
            Hint('所选范围内没有复盘过的对局。在「牌谱」或「练习」页复盘后，这里会显示一致率走势和分类统计。', top: 8),
          ]),
        ),
      );
    }
    (double, double) rangeOf(List<double> v) {
      final lo = math.max(0.0, ((v.reduce(math.min) - 0.02) * 20).floorToDouble() / 20);
      final hi = math.min(1.0, ((v.reduce(math.max) + 0.02) * 20).ceilToDouble() / 20);
      return (lo, hi);
    }

    Widget trend(String label, double Function(GameMeta) f) {
      final r = rangeOf([for (final g in reviewed) f(g)]);
      return _Trend(
        games: reviewed,
        value: f,
        range: r,
        ticks: [r.$1, (r.$1 + r.$2) / 2, r.$2],
        tick: (t) {
          final p = t * 100;
          return '${p.toStringAsFixed((p * 10).round() % 10 == 0 ? 0 : 1)}%';
        },
        tip: (g, v, a) => '${formatDate(g.startedAt)} · $label ${(v * 100).toStringAsFixed(1)}%（近 5 局 ${(a * 100).toStringAsFixed(1)}%）· ${g.review!.decisions} 个决策',
        average: true,
      );
    }

    return Column(children: [
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: HCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Title('$ai 一致率走势', '（${reviewed.length} 局已复盘；点 = 单局，线 = 近 5 局平均）'),
                const SizedBox(height: 12),
                trend('一致率', (g) => g.review!.matches / g.review!.decisions),
              ]),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: HCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Title('恶手率走势', '（恶手 / 决策数；恶手 = $ai 只给了 < 5%）'),
                const SizedBox(height: 12),
                trend('恶手率', (g) => g.review!.bad / g.review!.decisions),
              ]),
            ),
          ),
        ]),
      if (breakdown != null) _Breakdown(breakdown!, ai),
    ]);
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown(this.b, this.ai);
  final Map<String, dynamic> b;
  final String ai;

  @override
  Widget build(BuildContext context) {
    final head = TextStyle(fontSize: 13, color: C.w(0.45));
    const cell = TextStyle(fontSize: 13, fontFeatures: tabular);
    final dim = TextStyle(fontSize: 13, color: C.w(0.7), fontFeatures: tabular);
    Widget row(List<Widget> cells, {bool line = true}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: line ? BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.05)))) : null,
          child: Row(children: [
            Expanded(flex: 3, child: cells[0]),
            Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: cells[1])),
            const SizedBox(width: 24),
            Expanded(flex: 3, child: cells[2]),
            Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: cells[3])),
            Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: cells[4])),
            Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: cells[5])),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Title('分类统计', '（${b['games']} 局已复盘，找出最弱的局面）'),
          Hint('一致率 = 和 $ai 首选相同的比例；恶手 = $ai 只给了 < 5% 的选择；平均 Q 差 = 每个决策比 $ai 首选差多少（$ai 的价值估计之差，不是点数），越小越好。', top: 4),
          const SizedBox(height: 12),
          row([Text('局面', style: head), Text('决策数', style: head), Text('一致率', style: head), Text('恶手', style: head), Text('恶手率', style: head), Text('平均 Q 差', style: head)]),
          for (final g in b['groups'] as List) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text('${g['label']}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.w(0.6))),
            ),
            for (final r in g['rows'] as List)
              () {
                final n = (r['decisions'] as num).toInt(), m = (r['matches'] as num).toInt(), bad = (r['bad'] as num).toInt();
                final rate = n == 0 ? 0.0 : m / n;
                return row([
                  Padding(padding: const EdgeInsets.only(left: 12), child: Text('${r['bucket']}', style: cell)),
                  Text('$n', style: dim),
                  Row(children: [
                    SizedBox(
                      width: 128,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(value: rate, minHeight: 6, backgroundColor: C.w(0.1), color: _hue),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${(rate * 100).toStringAsFixed(1)}%', style: cell),
                  ]),
                  Text('$bad', style: dim),
                  Text(n == 0 ? '—' : '${(bad / n * 100).toStringAsFixed(1)}%', style: cell),
                  Text((r['avg_loss'] as num).toStringAsFixed(3), style: cell),
                ]);
              }(),
          ],
        ]),
      ),
    );
  }
}
