// Generated practice (Quiz.tsx): 听牌 (name every wait of a tenpai hand) and 点数计算
// (han / fu / payment of a winning hand). The backend makes the question and the answer.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../table/tiles.dart';
import '../ui/shell.dart';
import '../ui/tile_widget.dart';
import '../ui/widgets.dart';
import 'drill_page.dart' show PracticeTabs;

final _kinds = [
  for (final s in ['m', 'p', 's'])
    for (var n = 1; n <= 9; n++) '$n$s',
  ...honors,
];

const _windCn = {'E': '东', 'S': '南', 'W': '西', 'N': '北'};

/// Enter = submit / next, wherever the focus is on the page.
class _EnterKey extends StatelessWidget {
  const _EnterKey({required this.onEnter, required this.child});
  final VoidCallback onEnter;
  final Widget child;
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): onEnter,
          const SingleActivator(LogicalKeyboardKey.numpadEnter): onEnter,
        },
        child: Focus(autofocus: true, child: child),
      );
}

Widget _tally(int right, int total) => Text('本次 $right/$total 题正确', style: TextStyle(fontSize: 13, color: C.w(0.55)));

Widget _toggle(bool on, String label, VoidCallback onTap) => Material(
      color: on ? C.emerald500.withValues(alpha: 0.2) : C.w(0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: on ? C.emerald : C.w(0.1))),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(label, style: const TextStyle(fontSize: 13))),
      ),
    );

// -- 听牌练习 ----------------------------------------------------------------------------------

class WaitQuizPage extends StatefulWidget {
  const WaitQuizPage({super.key});
  @override
  State<WaitQuizPage> createState() => _WaitQuizPageState();
}

class _WaitQuizPageState extends State<WaitQuizPage> {
  String _mode = 'mixed';
  Map<String, dynamic>? _q;
  final _picked = <String>{};
  bool _shown = false;
  int _right = 0, _total = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _next();
  }

  Future<void> _next() async {
    setState(() {
      _shown = false;
      _picked.clear();
    });
    try {
      final q = await App.api.waitQuiz(_mode);
      if (mounted) setState(() => _q = q);
    } catch (e) {
      if (mounted) setState(() => _error = '出题失败：$e');
    }
  }

  List<String> get _waits => [for (final w in (_q?['waits'] as List? ?? const [])) '$w'];
  bool get _ok => _waits.length == _picked.length && _waits.every(_picked.contains);

  void _submit() {
    if (_q == null || _shown) return;
    setState(() {
      _total++;
      if (_ok) _right++;
      _shown = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q;
    final hand = [for (final t in (q?['hand'] as List? ?? const [])) '$t'];
    // chinitsu: only that suit can be a wait
    final suit = q?['mode'] == 'chinitsu' && hand.isNotEmpty ? hand.first[1] : null;
    final rows = suit != null
        ? [_kinds.where((k) => k.length == 2 && k[1] == suit).toList()]
        : [_kinds.sublist(0, 9), _kinds.sublist(9, 18), _kinds.sublist(18, 27), _kinds.sublist(27)];
    final forms = (q?['forms'] as Map?) ?? const {};
    return _EnterKey(
      onEnter: () => _shown ? _next() : _submit(),
      child: Shell(title: '听牌练习', actions: const PracticeTabs(current: '/drill/wait'), children: [
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorBox(_error!)),
        Row(children: [
          for (final (m, label) in const [('mixed', '普通'), ('chinitsu', '清一色（多面听）')]) ...[
            _toggle(_mode == m, label, () {
              setState(() => _mode = m);
              _next();
            }),
            const SizedBox(width: 8),
          ],
          const Spacer(),
          _tally(_right, _total),
        ]),
        const SizedBox(height: 16),
        HCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('这手牌听哪些牌？选出全部听牌（手里已有 4 张的不算），回车提交。', style: TextStyle(fontSize: 13, color: C.w(0.6))),
            const SizedBox(height: 16),
            Row(children: [for (final t in hand) Padding(padding: const EdgeInsets.only(right: 4), child: TileWidget(t, width: 54))]),
            const SizedBox(height: 24),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [for (final t in row) Padding(padding: const EdgeInsets.only(right: 6), child: _pick(t))]),
              ),
            const SizedBox(height: 12),
            Row(children: [
              if (!_shown) ...[
                PrimaryButton(label: '提交', onPressed: q == null ? null : _submit),
                const SizedBox(width: 12),
                LinkText('不知道，看答案', onTap: _submit),
              ] else ...[
                Text(_ok ? '正确' : '不对', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ok ? C.emerald300 : const Color(0xFFFDA4AF))),
                const SizedBox(width: 12),
                Text('听 ${_waits.length} 种：', style: TextStyle(fontSize: 14, color: C.w(0.75))),
                for (final w in _waits) Padding(padding: const EdgeInsets.only(left: 4), child: TileWidget(w, width: 24)),
                const Spacer(),
                PrimaryButton(label: '下一题', onPressed: _next),
              ],
            ]),
          ]),
        ),
        if (_shown && q != null) ...[
          const SizedBox(height: 16),
          HCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('每种听牌的拆法（和了后的 4 面子 + 雀头，或七对子）', style: TextStyle(fontSize: 13, color: C.w(0.6))),
              const SizedBox(height: 12),
              for (final w in _waits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 64,
                      child: Row(children: [
                        Text('和 ', style: TextStyle(fontSize: 12, color: C.w(0.55))),
                        TileWidget(w, width: 26),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final form in (forms[w] as List? ?? const []))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            for (final g in form as List)
                              Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Row(children: [for (final t in g as List) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget('$t', width: 26))]),
                              ),
                          ]),
                        ),
                    ]),
                  ]),
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _pick(String t) {
    final on = _picked.contains(t);
    final isWait = _waits.contains(t);
    Color? ring;
    var opacity = 1.0;
    if (!_shown) {
      if (on) ring = C.emerald;
    } else if (isWait) {
      ring = on ? C.emerald : const Color(0xFFFBBF24);
    } else if (on) {
      ring = const Color(0xFFF43F5E);
    } else {
      opacity = 0.4;
    }
    return MouseRegion(
      cursor: _shown ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _shown ? null : () => setState(() => on ? _picked.remove(t) : _picked.add(t)),
        child: Stack(clipBehavior: Clip.none, children: [
          Opacity(
            opacity: opacity,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: ring ?? Colors.transparent, width: 3),
              ),
              child: TileWidget(t, width: 40),
            ),
          ),
          if (_shown && isWait && !on)
            Positioned(
              top: -8,
              right: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: const Color(0xFFFBBF24), borderRadius: BorderRadius.circular(3)),
                child: const Text('漏', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.black)),
              ),
            ),
        ]),
      ),
    );
  }
}

// -- 点数计算 ----------------------------------------------------------------------------------

const _fuReason = {
  'base': '底符',
  'penchan': '边张听',
  'kanchan': '嵌张听',
  'pair_wait': '单骑听',
  'valued_pair': '役牌雀头',
  'double_valued_pair': '连风雀头',
  'tsumo': '自摸',
  'hand_without_fu': '副露平和型（按 30 符）',
  'closed_pon': '中张暗刻',
  'open_pon': '中张明刻',
  'closed_terminal_pon': '幺九暗刻',
  'open_terminal_pon': '幺九明刻',
  'closed_kan': '中张暗杠',
  'open_kan': '中张明杠',
  'closed_terminal_kan': '幺九暗杠',
  'open_terminal_kan': '幺九明杠',
};

const _fuOptions = [20, 25, 30, 40, 50, 60, 70, 80, 90, 100, 110];

class ScoreQuizPage extends StatefulWidget {
  const ScoreQuizPage({super.key});
  @override
  State<ScoreQuizPage> createState() => _ScoreQuizPageState();
}

class _ScoreQuizPageState extends State<ScoreQuizPage> {
  Map<String, dynamic>? _q;
  int? _han, _fu;
  final _a = TextEditingController(), _b = TextEditingController();
  bool _shown = false;
  int _right = 0, _total = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    setState(() {
      _shown = false;
      _han = null;
      _fu = null;
    });
    _a.clear();
    _b.clear();
    try {
      final q = await App.api.scoreQuiz();
      if (mounted) setState(() => _q = q);
    } catch (e) {
      if (mounted) setState(() => _error = '出题失败：$e');
    }
  }

  Map<String, dynamic> get _ans => _q!['answer'] as Map<String, dynamic>;
  bool get _needFu => (_ans['han'] as num) <= 4;

  List<(String, String)> get _payKeys {
    final q = _q!;
    if (q['tsumo'] != true) return const [('ron', '荣和：放铳者支付')];
    if (q['oya'] == true) return const [('all', '自摸：每家支付')];
    return const [('ko', '自摸：子家各付'), ('oya', '亲家付')];
  }

  static int _num(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? -1;

  ({bool han, bool fu, bool pay}) get _checks {
    final a = _ans;
    final pay = a['pay'] as Map;
    final keys = _payKeys;
    return (
      han: _han == (a['han'] as num).toInt(),
      fu: !_needFu || _fu == (a['fu'] as num).toInt(),
      pay: [for (final (i, (k, _)) in keys.indexed) _num(i == 0 ? _a.text : _b.text) == (pay[k] as num?)?.toInt()].every((x) => x),
    );
  }

  bool get _ok {
    final c = _checks;
    return c.han && c.fu && c.pay;
  }

  void _submit() {
    if (_q == null || _shown) return;
    setState(() {
      _total++;
      if (_ok) _right++;
      _shown = true;
    });
  }

  Widget _mark(bool good) => Text(good ? ' ✓' : ' ✗', style: TextStyle(fontWeight: FontWeight.w700, color: good ? C.emerald300 : const Color(0xFFFDA4AF)));

  InputDecoration get _field => InputDecoration(
        isDense: true,
        filled: true,
        fillColor: C.w(0.1),
        hintText: '点',
        hintStyle: TextStyle(color: C.w(0.35)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: C.emerald, width: 2)),
      );

  Widget _select(int? value, List<int> options, String unit, ValueChanged<int?> set) => Container(
        width: 112,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: C.w(0.1), borderRadius: BorderRadius.circular(6)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: value,
            isExpanded: true,
            hint: Text('—', style: TextStyle(color: C.w(0.5))),
            dropdownColor: const Color(0xFF13241C),
            style: const TextStyle(fontSize: 14, color: C.white),
            items: [for (final o in options) DropdownMenuItem(value: o, child: Text('$o $unit'))],
            onChanged: _shown ? null : set,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final q = _q;
    return _EnterKey(
      onEnter: () => _shown ? _next() : _submit(),
      child: Shell(title: '点数计算', actions: const PracticeTabs(current: '/drill/score'), children: [
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorBox(_error!)),
        Row(children: [
          Text('规则同对局：食断、赤宝牌各 1 枚、无切上满贯；本场和供托不计。', style: TextStyle(fontSize: 13, color: C.w(0.55))),
          const Spacer(),
          _tally(_right, _total),
        ]),
        const SizedBox(height: 16),
        if (q != null) ..._body(q),
      ]),
    );
  }

  List<Widget> _body(Map<String, dynamic> q) {
    final a = _ans;
    final tsumo = q['tsumo'] == true, oya = q['oya'] == true;
    final checks = _checks;
    final keys = _payKeys;
    final pay = a['pay'] as Map;
    final fuDetails = a['fu_details'] as List;
    return [
      HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final t in [
              '${_windCn[q['bakaze']]}场',
              '自风 ${_windCn[q['jikaze']]}（${oya ? '亲家' : '子家'}）',
              (q['melds'] as List).isEmpty ? '门前' : '副露',
              if (q['riichi'] == true) '立直',
              tsumo ? '自摸和' : '荣和',
            ])
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: C.w(0.1), borderRadius: BorderRadius.circular(6)),
                child: Text(t, style: const TextStyle(fontSize: 13)),
              ),
            const SizedBox(width: 8),
            Text('宝牌指示牌', style: TextStyle(fontSize: 13, color: C.w(0.6))),
            for (final t in q['dora_markers'] as List) TileWidget('$t', width: 26),
          ]),
          const SizedBox(height: 20),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final t in q['hand'] as List) Padding(padding: const EdgeInsets.only(right: 4), child: TileWidget('$t', width: 50)),
            const SizedBox(width: 16),
            Column(children: [
              Text(tsumo ? '自摸' : '荣和', style: const TextStyle(fontSize: 11, color: Color(0xFFFCD34D))),
              const SizedBox(height: 4),
              Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: C.amber.withValues(alpha: 0.6), blurRadius: 12)]),
                child: TileWidget('${q['win']}', width: 50),
              ),
            ]),
            for (final m in q['melds'] as List)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (j, t) in (m['tiles'] as List).indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 1),
                      child: j == m['called'] ? RotatedBox(quarterTurns: 1, child: TileWidget('$t', width: 40)) : TileWidget('$t', width: 40),
                    ),
                ]),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _labeled(Row(children: [const Text('番数（含宝牌）'), if (_shown) _mark(checks.han)]),
                _select(_han, [for (var h = 1; h <= 12; h++) h], '番', (v) => setState(() => _han = v))),
            const SizedBox(width: 24),
            _labeled(
                Row(children: [
                  Text('符数${_shown && !_needFu ? '（满贯以上不计）' : ''}'),
                  if (_shown && _needFu) _mark(checks.fu),
                ]),
                _select(_fu, _fuOptions, '符', (v) => setState(() => _fu = v))),
            for (final (i, (_, label)) in keys.indexed) ...[
              const SizedBox(width: 24),
              _labeled(
                Row(children: [Text(label), if (_shown && i == keys.length - 1) _mark(checks.pay)]),
                SizedBox(
                  width: 112,
                  child: TextField(
                    controller: i == 0 ? _a : _b,
                    enabled: !_shown,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(fontSize: 14),
                    decoration: _field,
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
            ],
            const Spacer(),
            PrimaryButton(label: _shown ? '下一题' : '提交', onPressed: _shown ? _next : _submit),
          ]),
          const SizedBox(height: 8),
          Text('满贯及以上可以不填符数；回车提交 / 下一题。', style: TextStyle(fontSize: 12, color: C.w(0.4))),
        ]),
      ),
      if (_shown) ...[
        const SizedBox(height: 16),
        HCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(_ok ? '正确' : '不对', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ok ? C.emerald300 : const Color(0xFFFDA4AF))),
              const SizedBox(width: 12),
              Text(
                  '${a['han']} 番${_needFu ? ' ${a['fu']} 符' : ''} ${limitName((a['han'] as num).toInt(), (a['fu'] as num).toInt(), false)}',
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 12),
              Text(
                tsumo ? (oya ? '${pay['all']} 点 ALL（合计 ${a['total']}）' : '${pay['ko']} / ${pay['oya']} 点（合计 ${a['total']}）') : '${pay['ron']} 点',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFFCD34D)),
              ),
            ]),
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('役种', style: TextStyle(fontSize: 13, color: C.w(0.55))),
                  const SizedBox(height: 6),
                  for (final y in a['yaku'] as List) _line('${yakuCn[y[0]] ?? y[0]}', '${y[1]} 番'),
                ]),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('符的计算${_needFu ? '' : '（满贯以上不影响点数）'}', style: TextStyle(fontSize: 13, color: C.w(0.55))),
                  const SizedBox(height: 6),
                  for (final f in fuDetails)
                    _line(
                      '${_fuReason[f['reason']] ?? f['reason']}'
                          '${f['reason'] == 'base' && f['fu'] == 30 ? '（20 + 门前荣和 10）' : ''}'
                          '${f['reason'] == 'base' && f['fu'] == 25 ? '（七对子固定）' : ''}',
                      '${f['fu']} 符',
                    ),
                  _line('合计 ${fuDetails.fold<num>(0, (n, f) => n + (f['fu'] as num))} 符 → 进位', '${a['fu']} 符', line: false, dim: true),
                ]),
              ),
            ]),
          ]),
        ),
      ],
    ];
  }

  Widget _labeled(Widget label, Widget field) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DefaultTextStyle(style: TextStyle(fontSize: 13, color: C.w(0.6)), child: label),
        const SizedBox(height: 4),
        field,
      ]);

  Widget _line(String left, String right, {bool line = true, bool dim = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: line ? BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.05)))) : null,
        child: Row(children: [
          Expanded(child: Text(left, style: TextStyle(fontSize: 13, color: dim ? C.w(0.7) : null))),
          Text(right, style: TextStyle(fontSize: 13, color: dim ? C.w(0.7) : null, fontFeatures: tabular)),
        ]),
      );
}
