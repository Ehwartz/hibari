// 何切练习 (Drill.tsx): the discards from your reviewed games where you differed from
// the AI, asked again as questions at the table (seen from your seat, as you saw it).
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/theme.dart';
import '../table/aids.dart';
import '../table/describe.dart';
import '../table/state.dart';
import '../table/table_view.dart';
import '../table/table_widget.dart';
import '../ui/shell.dart';
import '../ui/tile_widget.dart';
import '../ui/widgets.dart';
import 'table_ui.dart';

String get _ai => (App.settings.value?.aiName ?? '').isEmpty ? 'AI' : App.settings.value!.aiName;

bool _isTile(String label) => callName(label) == null;

/// The 练习 section's tabs (page header).
class PracticeTabs extends StatelessWidget {
  const PracticeTabs({super.key, required this.current});
  final String current;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (route, label) in const [('/drill', '何切练习'), ('/drill/wait', '听牌练习'), ('/drill/score', '点数计算')])
            Material(
              color: route == current ? C.emerald600 : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                onTap: () => App.go(route),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Text(label, style: TextStyle(fontSize: 13, color: route == current ? Colors.white : C.w(0.65))),
                ),
              ),
            ),
        ]),
      );
}

// -- the question bank ----------------------------------------------------------------------

class DrillItem {
  DrillItem(Map j)
      : id = j['id'],
        gameId = j['game_id'],
        index = (j['index'] as num).toInt(),
        startedAt = j['started_at'],
        kyoku = j['kyoku'],
        turn = (j['turn'] as num).toInt(),
        riichi = j['riichi'] == true,
        best = j['best'],
        bestProb = (j['best_prob'] as num).toDouble(),
        actual = j['actual'],
        actualProb = (j['actual_prob'] as num).toDouble(),
        result = j['result'] as Map?;
  final String id, gameId, startedAt, kyoku, best, actual;
  final int index, turn;
  final bool riichi;
  final double bestProb, actualProb;
  final Map? result; // attempts, correct, streak, last (best | good | miss)

  int get attempts => (result?['attempts'] as num?)?.toInt() ?? 0;
  int get correct => (result?['correct'] as num?)?.toInt() ?? 0;
  int get streak => (result?['streak'] as num?)?.toInt() ?? 0;
}

class DrillBank {
  DrillBank(Map<String, dynamic> j)
      : items = [for (final d in j['items']) DrillItem(d)],
        unreviewed = [for (final g in j['unreviewed']) '$g'],
        goodProb = (j['good_prob'] as num).toDouble(),
        mastered = (j['mastered'] as num).toInt();
  final List<DrillItem> items;
  final List<String> unreviewed;
  final double goodProb;
  final int mastered;
}

final _filters = [
  ('all', '全部', '所有和 AI 不一致的打牌'),
  ('bad', '恶手', '你当时的选择 AI 只给了不到 5%'),
  ('wrong', '错题', '练习中答错过、还没连续答对的题'),
  ('new', '未练习', '还没做过的题'),
  ('riichi', '有人立直', '对手立直中的局面（押退判断）'),
];

bool _matches(DrillItem d, String f, int mastered) => switch (f) {
      'bad' => d.actualProb < 0.05,
      'wrong' => d.result != null && d.correct < d.attempts && d.streak < mastered,
      'new' => d.result == null,
      'riichi' => d.riichi,
      _ => true,
    };

Map<String, (String, Color)> get _gradeText => {
  'best': ('正解', C.emerald300),
  'good': ('也可以', Color(0xFF7DD3FC)),
  'miss': ('失误', C.rose),
};

/// An action label as a small tile, or as text (立直 / 杠 / …), with its probability.
class LabelChip extends StatelessWidget {
  const LabelChip(this.label, {super.key, this.prob, this.color});
  final String label;
  final double? prob;
  final Color? color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (_isTile(label)) TileWidget(label, width: 20) else Text(labelName(label), style: TextStyle(fontSize: 13, color: color)),
        if (prob != null) ...[
          const SizedBox(width: 6),
          Text('${(prob! * 100).round()}%', style: TextStyle(fontSize: 12, color: color ?? C.w(0.55), fontFeatures: tabular)),
        ],
      ]);
}

class DrillPage extends StatefulWidget {
  const DrillPage({super.key});
  @override
  State<DrillPage> createState() => _DrillPageState();
}

class _DrillPageState extends State<DrillPage> {
  DrillBank? _bank;
  String? _error;
  String _filter = 'all';
  int _count = 10;
  (int, int)? _progress;
  bool _confirmReset = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = DrillBank(await App.api.drills());
      if (mounted) setState(() => _bank = b);
    } catch (e) {
      if (mounted) setState(() => _error = '读取失败：$e');
    }
  }

  Future<void> _reviewAll() async {
    final ids = _bank!.unreviewed;
    setState(() => _progress = (0, ids.length));
    try {
      for (var i = 0; i < ids.length; i++) {
        await App.api.runReview(ids[i]);
        if (mounted) setState(() => _progress = (i + 1, ids.length));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '复盘失败：$e');
    } finally {
      if (mounted) setState(() => _progress = null);
      _load();
    }
  }

  Widget _choice(bool on, String label, VoidCallback onTap, {String? tip, String? count}) {
    final w = Material(
      color: on ? C.emerald500.withValues(alpha: 0.2) : C.w(0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: on ? C.emerald : C.w(0.1))),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text.rich(TextSpan(style: const TextStyle(fontSize: 13), children: [
            TextSpan(text: label),
            if (count != null) TextSpan(text: ' $count', style: TextStyle(color: C.w(0.45))),
          ])),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tip, child: w);
  }

  @override
  Widget build(BuildContext context) {
    const tabs = PracticeTabs(current: '/drill');
    final b = _bank;
    if (_error != null && b == null) return Shell(title: '何切练习', actions: tabs, children: [ErrorBox(_error!)]);
    if (b == null) return Shell(title: '何切练习', actions: tabs, children: [Text('读取中…', style: TextStyle(color: C.w(0.5)))]);
    final items = b.items;
    final done = items.where((d) => d.result != null).toList();
    final attempts = done.fold<int>(0, (n, d) => n + d.attempts);
    final correct = done.fold<int>(0, (n, d) => n + d.correct);
    final mastered = done.where((d) => d.streak >= b.mastered).length;
    final pool = items.where((d) => _matches(d, _filter, b.mastered)).length;
    final n = _count == 0 ? pool : math.min(_count, pool);
    final sorted = [...items]..sort((x, y) {
        final c = y.startedAt.compareTo(x.startedAt);
        return c != 0 ? c : x.index - y.index;
      });

    return Shell(title: '何切练习', actions: tabs, children: [
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorBox(_error!)),
      Row(children: [
        for (final (i, (label, value, hint)) in [
          ('题库', '${items.length}', '已复盘对局中和 AI 不一致的打牌'),
          ('已练习', '${done.length}', '共作答 $attempts 次'),
          ('正确率', attempts == 0 ? '—' : '${(correct / attempts * 100).toStringAsFixed(1)}%', '正解或 AI ≥ ${(b.goodProb * 100).round()}% 的选择算对'),
          ('已掌握', '$mastered', '连续答对 ${b.mastered} 次'),
        ].indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: HCard(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 12, color: C.w(0.5))),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: tabular)),
                Text(hint, style: TextStyle(fontSize: 11, color: C.w(0.4))),
              ]),
            ),
          ),
        ],
      ]),
      if (b.unreviewed.isNotEmpty) ...[
        const SizedBox(height: 16),
        HCard(
          child: Row(children: [
            Expanded(
              child: Text.rich(TextSpan(style: TextStyle(fontSize: 14, color: C.w(0.75)), children: [
                const TextSpan(text: '还有 '),
                TextSpan(text: '${b.unreviewed.length}', style: TextStyle(fontWeight: FontWeight.w700, color: C.white)),
                const TextSpan(text: ' 局你自己打的对局没有复盘，复盘后才会出题（每局几秒）。'),
              ])),
            ),
            PrimaryButton(
              label: _progress != null ? '$_ai 复盘中 ${_progress!.$1}/${_progress!.$2}…' : '全部复盘',
              onPressed: _progress != null ? null : _reviewAll,
            ),
          ]),
        ),
      ],
      const SizedBox(height: 16),
      HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('出题范围', style: TextStyle(fontSize: 13, color: C.w(0.7))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (key, label, desc) in _filters)
              _choice(_filter == key, label, () => setState(() => _filter = key),
                  tip: desc, count: '${items.where((d) => _matches(d, key, b.mastered)).length}'),
          ]),
          const SizedBox(height: 6),
          Text(_filters.firstWhere((f) => f.$1 == _filter).$3, style: TextStyle(fontSize: 12, color: C.w(0.45))),
          const SizedBox(height: 16),
          Text('题数', style: TextStyle(fontSize: 13, color: C.w(0.7))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final c in const [10, 20, 0]) _choice(_count == c, c == 0 ? '全部' : '$c 题', () => setState(() => _count = c)),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            PrimaryButton(
              label: '开始练习${n > 0 ? '（$n 题，随机顺序）' : ''}',
              big: true,
              onPressed: n > 0 ? () => App.go('/drill/run?f=$_filter&n=$_count') : null,
            ),
            if (items.isEmpty) ...[
              const SizedBox(width: 12),
              Text('先在「牌谱」里复盘几局自己打的对局。', style: TextStyle(fontSize: 13, color: C.w(0.5))),
            ],
            const Spacer(),
            if (done.isNotEmpty)
              _confirmReset
                  ? Row(children: [
                      const Text('清除所有练习记录？', style: TextStyle(fontSize: 13)),
                      const SizedBox(width: 8),
                      SoftButton(
                        label: '清除',
                        danger: true,
                        onPressed: () async {
                          setState(() => _confirmReset = false);
                          await App.api.resetDrills();
                          _load();
                        },
                      ),
                      const SizedBox(width: 8),
                      SoftButton(label: '取消', onPressed: () => setState(() => _confirmReset = false)),
                    ])
                  : LinkText('重置练习记录', onTap: () => setState(() => _confirmReset = true)),
          ]),
        ]),
      ),
      if (sorted.isNotEmpty) ...[
        const SizedBox(height: 16),
        HCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _row(
              [
                Text('对局', style: _head),
                Text('局面', style: _head),
                Text('你当时', style: _head),
                Text(_ai, style: _head),
                Text('练习', style: _head),
                const SizedBox(),
              ],
              line: true,
            ),
            for (final (i, d) in sorted.indexed)
              _row([
                Text(formatDate(d.startedAt), style: TextStyle(fontSize: 13, color: C.w(0.6))),
                Row(children: [
                  Text('${d.kyoku} · 第 ${d.turn} 巡', style: const TextStyle(fontSize: 13)),
                  if (d.riichi) ...[const SizedBox(width: 6), const Tag('立直中', color: Color(0xCC9F1239), textColor: Color(0xFFFFE4E6))],
                ]),
                LabelChip(d.actual, prob: d.actualProb, color: d.actualProb < 0.05 ? C.rose : null),
                LabelChip(d.best, prob: d.bestProb),
                d.result == null
                    ? Text('—', style: TextStyle(fontSize: 13, color: C.w(0.6)))
                    : Row(children: [
                        Text('${d.correct}/${d.attempts}', style: TextStyle(fontSize: 13, color: C.w(0.6), fontFeatures: tabular)),
                        const SizedBox(width: 6),
                        d.streak >= b.mastered
                            ? Text('已掌握', style: TextStyle(fontSize: 13, color: C.emerald300))
                            : Text(_gradeText[d.result!['last']]?.$1 ?? '',
                                style: TextStyle(fontSize: 13, color: _gradeText[d.result!['last']]?.$2)),
                      ]),
                Align(alignment: Alignment.centerRight, child: LinkText('牌谱', onTap: () => App.go('/replay/${d.gameId}?frame=${d.index}'))),
              ], line: i < sorted.length - 1),
          ]),
        ),
      ],
    ]);
  }

  static TextStyle get _head => TextStyle(fontSize: 13, color: C.w(0.45));

  Widget _row(List<Widget> c, {bool line = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: line ? BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.05)))) : null,
        child: Row(children: [
          SizedBox(width: 150, child: c[0]),
          SizedBox(width: 210, child: c[1]),
          SizedBox(width: 130, child: c[2]),
          SizedBox(width: 130, child: c[3]),
          SizedBox(width: 120, child: c[4]),
          Expanded(child: c[5]),
        ]),
      );
}

// -- answering --------------------------------------------------------------------------------

class _Answer {
  _Answer(this.choice, this.fromDrawn, this.grade, [this.id]);
  final String choice, grade;
  final bool fromDrawn;
  final int? id; // the tile clicked (a call has none)
}

class DrillRunPage extends StatefulWidget {
  const DrillRunPage({super.key, required this.filter, required this.count});
  final String filter;
  final int count;

  factory DrillRunPage.fromRoute(String r) {
    final q = Uri.parse('x:$r').queryParameters;
    return DrillRunPage(filter: q['f'] ?? 'all', count: int.tryParse(q['n'] ?? '') ?? 10);
  }

  @override
  State<DrillRunPage> createState() => _DrillRunPageState();
}

class _DrillRunPageState extends State<DrillRunPage> {
  final _focus = FocusNode();
  DrillBank? _bank;
  List<DrillItem>? _queue;
  var _pos = 0;
  final _answers = <int, _Answer>{};
  String? _error;
  bool _danger = false;
  final _games = <String, Future<(List<Map<String, dynamic>>, Review)>>{};
  ({TableState st, ReviewDecision dec})? _q;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final b = _bank ?? DrillBank(await App.api.drills());
      final pool = b.items.where((d) => _matches(d, widget.filter, b.mastered)).toList()..shuffle();
      setState(() {
        _bank = b;
        _queue = widget.count == 0 ? pool : pool.take(widget.count).toList();
        _pos = 0;
        _answers.clear();
      });
      _loadQuestion();
    } catch (e) {
      if (mounted) setState(() => _error = '读取失败：$e');
    }
  }

  DrillItem? get _drill => _queue != null && _pos < _queue!.length ? _queue![_pos] : null;

  /// The game replayed up to the decision, from your seat (as you saw it).
  Future<void> _loadQuestion() async {
    final d = _drill;
    setState(() => _q = null);
    if (d == null) return;
    try {
      final (events, review) = await (_games[d.gameId] ??= () async {
        final events = await App.api.log(d.gameId);
        final review = await App.api.review(d.gameId);
        if (review == null) throw Exception('这局的复盘不见了');
        return (events, review);
      }());
      final me = events.first['type'] == 'start_game' ? ((events.first['human'] as num?)?.toInt() ?? 0) : 0;
      final st = TableState();
      for (final ev in events.take(d.index + 1)) {
        st.apply(maskEvent(ev, me));
      }
      final dec = review.decisions.where((x) => x.index == d.index).firstOrNull;
      if (dec == null) throw Exception('找不到这道题的复盘');
      if (mounted && _drill == d) setState(() => _q = (st: st, dec: dec));
      _focus.requestFocus();
    } catch (e) {
      if (mounted) setState(() => _error = '读取牌谱失败：$e');
    }
  }

  void _choose(String choice, {bool fromDrawn = false, int? id}) {
    final q = _q, d = _drill, b = _bank;
    if (q == null || d == null || b == null || _answers.containsKey(_pos)) return;
    final prob = q.dec.probs[choice] ?? 0;
    final grade = choice == q.dec.best ? 'best' : (prob >= b.goodProb ? 'good' : 'miss');
    setState(() => _answers[_pos] = _Answer(choice, fromDrawn, grade, id));
    App.api.answerDrill(d.id, choice).catchError((Object e) {
      if (mounted) setState(() => _error = '保存失败：$e');
      return <String, dynamic>{};
    });
  }

  void _next() {
    setState(() => _pos++);
    _loadQuestion();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || !_answers.containsKey(_pos)) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.arrowRight) {
      _next();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final queue = _queue;
    if (_error != null) {
      return Shell(title: '何切练习', children: [ErrorBox(_error!), const SizedBox(height: 12), SoftButton(label: '返回', onPressed: () => App.go('/drill'))]);
    }
    if (queue == null) return PageBackground(child: Center(child: Text('读取中…', style: TextStyle(color: C.w(0.5)))));
    if (queue.isEmpty) {
      return Shell(title: '何切练习', children: [
        Text('这个范围里没有题目。', style: TextStyle(color: C.w(0.6))),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: SoftButton(label: '返回', onPressed: () => App.go('/drill'))),
      ]);
    }
    if (_pos >= queue.length) return _results(queue);
    return Focus(focusNode: _focus, autofocus: true, onKeyEvent: _key, child: PageBackground(child: Column(children: [_header(queue), Expanded(child: _stage())])));
  }

  Widget _header(List<DrillItem> queue) {
    final d = queue[_pos];
    final answered = _answers.containsKey(_pos);
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: C.b(0.4), border: Border(bottom: BorderSide(color: C.w(0.1)))),
      child: Row(children: [
        IconButton(onPressed: () => App.go('/drill'), icon: Icon(Icons.arrow_back, size: 18, color: C.w(0.6)), tooltip: '返回'),
        const Text('何切练习', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        const SizedBox(width: 12),
        Text('${_pos + 1}/${queue.length}', style: TextStyle(fontSize: 13, color: C.w(0.6), fontFeatures: tabular)),
        const SizedBox(width: 10),
        SizedBox(
          width: 160,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: _pos / queue.length, minHeight: 6, backgroundColor: C.w(0.1), color: C.emerald),
          ),
        ),
        const SizedBox(width: 12),
        Text('${formatDate(d.startedAt)} · ${d.kyoku} · 第 ${d.turn} 巡', style: TextStyle(fontSize: 13, color: C.w(0.75))),
        const Spacer(),
        Text(answered ? '回车 / 空格：下一题' : '点一张牌作答', style: TextStyle(fontSize: 13, color: C.w(0.55))),
        const SizedBox(width: 12),
        HeaderPill(label: '铳率', on: _danger, tip: '作答前显示各张牌的放铳风险条', onTap: () => setState(() => _danger = !_danger)),
        const SizedBox(width: 8),
        HeaderPill(label: answered ? '下一题' : '跳过', onTap: _next),
      ]),
    );
  }

  Widget _stage() {
    final q = _q;
    if (q == null) return Center(child: Text('读取中…', style: TextStyle(color: C.w(0.5))));
    final st = q.st, dec = q.dec;
    final me = st.human;
    final seat = st.seats[me];
    final mine = [...seat.hand, if (seat.drawn >= 0) seat.drawn];
    final answer = _answers[_pos];
    final tileOptions = {for (final l in dec.probs.keys) if (_isTile(l)) l};
    final callOptions = [for (final l in dec.probs.keys) if (!_isTile(l)) l];
    final danger = _danger ? computeDanger(st, me) : const <OpponentDanger>[];
    final decor = TableDecor(
      dim: answer != null ? const {} : {for (final id in mine) if (!tileOptions.contains(st.tileName[id])) id},
      risks: {if (danger.isNotEmpty) for (final id in mine) id: tileRisks(danger, st.tileName[id]!)},
      notes: answer == null
          ? const {}
          : {
              for (final id in mine)
                id: TileNote(
                  text: '${((dec.probs[st.tileName[id]] ?? 0) * 100).round()}%',
                  best: dec.best == st.tileName[id],
                  actual: answer.id == id,
                ),
            },
    );
    return Stack(children: [
      Positioned.fill(
        child: TableView(
          state: st,
          step: _pos,
          openHands: false,
          animate: false,
          decor: decor,
          onTileTap: (id) {
            final name = st.tileName[id]!;
            if (answer == null && tileOptions.contains(name)) _choose(name, fromDrawn: id == seat.drawn, id: id);
          },
          onHover: (_) {},
        ),
      ),
      if (answer == null && callOptions.isNotEmpty)
        Positioned(
          right: 256,
          bottom: 24,
          child: Row(children: [
            for (final l in callOptions)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: HeaderPill(
                  label: labelName(l),
                  color: const Color(0xFFD97706),
                  onTap: () => _choose(l),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(labelName(l), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 3)),
                  ),
                ),
              ),
          ]),
        ),
      if (answer != null) ...[
        Positioned(right: 18, bottom: 24, child: HintPanel(rows: reviewRows(dec), title: '$_ai 推荐')),
        Positioned(right: 18, bottom: 300, child: _verdict(dec, answer)),
      ],
    ]);
  }

  Widget _verdict(ReviewDecision dec, _Answer a) {
    final (text, color) = _gradeText[a.grade]!;
    Widget line(String who, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            SizedBox(width: 64, child: Text(who, style: TextStyle(fontSize: 13, color: C.w(0.5)))),
            LabelChip(label, prob: dec.probs[label] ?? 0),
          ]),
        );
    final d = _drill!;
    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.b(0.6), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
        const SizedBox(height: 8),
        line('你选', a.choice),
        line(_ai, dec.best),
        line('对局中', dec.actual),
        Tooltip(
          message: '比 AI 首选差多少（AI 的价值估计之差，0 = 首选，越大越亏；不是点数）',
          child: Text('Q 差：你 ${dec.gapOf(a.choice)} · 对局中 ${dec.gapOf(dec.actual)}', style: TextStyle(fontSize: 12, color: C.w(0.55))),
        ),
        const SizedBox(height: 10),
        PrimaryButton(label: _pos + 1 < _queue!.length ? '下一题' : '看结果', onPressed: _next),
        const SizedBox(height: 6),
        SoftButton(label: '在牌谱中查看', onPressed: () => App.go('/replay/${d.gameId}?frame=${d.index}')),
      ]),
    );
  }

  Widget _results(List<DrillItem> queue) {
    final grades = [for (var i = 0; i < queue.length; i++) _answers[i]?.grade];
    int count(String g) => grades.where((x) => x == g).length;
    return Shell(title: '何切练习 · 本组结果', children: [
      HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(style: const TextStyle(fontSize: 15), children: [
            TextSpan(text: '本组 ${queue.length} 题，答对 '),
            TextSpan(text: '${count('best') + count('good')}', style: TextStyle(fontWeight: FontWeight.w700, color: C.emerald300)),
            TextSpan(text: ' 题（正解 ${count('best')}，可以 ${count('good')}，失误 ${count('miss')}${grades.contains(null) ? '，跳过 ${grades.where((g) => g == null).length}' : ''}）'),
          ])),
          const SizedBox(height: 16),
          for (final (i, d) in queue.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                SizedBox(width: 24, child: Text('${i + 1}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13, color: C.w(0.4)))),
                const SizedBox(width: 12),
                SizedBox(width: 176, child: Text('${d.kyoku} · 第 ${d.turn} 巡', style: TextStyle(fontSize: 13, color: C.w(0.7)))),
                SizedBox(
                  width: 52,
                  child: Text(_answers[i] == null ? '跳过' : _gradeText[_answers[i]!.grade]!.$1,
                      style: TextStyle(fontSize: 13, color: _answers[i] == null ? C.w(0.4) : _gradeText[_answers[i]!.grade]!.$2)),
                ),
                if (_answers[i] != null) ...[
                  Text('你', style: TextStyle(fontSize: 13, color: C.w(0.45))),
                  const SizedBox(width: 6),
                  LabelChip(_answers[i]!.choice),
                  const SizedBox(width: 16),
                ],
                Text(_ai, style: TextStyle(fontSize: 13, color: C.w(0.45))),
                const SizedBox(width: 6),
                LabelChip(d.best, prob: d.bestProb),
                const Spacer(),
                LinkText('牌谱', onTap: () => App.go('/replay/${d.gameId}?frame=${d.index}')),
              ]),
            ),
          const SizedBox(height: 16),
          Row(children: [
            PrimaryButton(label: '再来一组', onPressed: _start),
            const SizedBox(width: 12),
            SoftButton(label: '返回题库', onPressed: () => App.go('/drill')),
          ]),
        ]),
      ),
    ]);
  }
}
