// 牌谱回放 (Replay.tsx + ReplayViewer.tsx): step through a saved game on the table,
// with the AI review: agreement summary, marks on the progress bar, the AI's numbers
// on your hand and its top options at each of your decisions.
//
// Mouse: click = next step, right click = back, wheel = step. Keys: ← → step,
// ↑ ↓ previous / next hand, space play / pause.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/prefs.dart';
import '../app/pt.dart';
import '../app/theme.dart';
import '../table/describe.dart';
import '../table/state.dart';
import '../table/table_view.dart';
import '../table/table_widget.dart';
import '../table/tiles.dart';
import '../ui/shell.dart';
import '../ui/tile_widget.dart';
import '../ui/widgets.dart';
import 'review_drawer.dart';
import 'play_hud.dart';
import 'table_ui.dart';

class ReplayPage extends StatefulWidget {
  const ReplayPage({super.key, required this.gameId, this.autoreview = false, this.frame});
  final String gameId;

  /// From 终局 → AI 复盘: run the review now (unless there is one), open the summary when done.
  final bool autoreview;
  final int? frame;

  /// Parse `/replay/{id}?autoreview&frame=12`.
  static ReplayPage fromRoute(String route) {
    final uri = Uri.parse(route);
    return ReplayPage(
      gameId: uri.pathSegments.length > 1 ? uri.pathSegments[1] : '',
      autoreview: uri.queryParameters.containsKey('autoreview'),
      frame: int.tryParse(uri.queryParameters['frame'] ?? ''),
    );
  }

  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  final _focus = FocusNode();
  List<Map<String, dynamic>>? _events;
  String? _error;
  Review? _review;
  Map<int, ReviewDecision> _decisions = {};
  bool _reviewing = false;
  (int, int)? _progress;
  bool _summaryOpen = false;
  Timer? _poll, _player;

  var _index = 0;
  var _st = TableState();
  final _shown = ValueNotifier(TableState()); // for the 进张分析 window
  final _aids = AidState();
  int? _hover;
  var _animate = false;
  var _kyokus = <({int index, String label})>[];

  bool _open = true, _hints = true, _tsumogiri = false, _qView = false, _playing = false;
  double _lastWheel = 0;

  @override
  void initState() {
    super.initState();
    _aids.addListener(_redraw);
    Prefs.changed.addListener(_onPrefs);
    _load();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _onPrefs() => _aids.update(_st, openTable: _open);

  @override
  void dispose() {
    _aids.removeListener(_redraw);
    Prefs.changed.removeListener(_onPrefs);
    _shown.dispose();
    _poll?.cancel();
    _player?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final events = await App.api.log(widget.gameId);
      final first = events.indexWhere((e) => e['type'] == 'start_kyoku');
      setState(() {
        _events = events;
        _kyokus = kyokuList(events);
      });
      _go(widget.frame ?? (first < 0 ? 0 : first), animate: false);
    } catch (e) {
      setState(() => _error = '读取牌谱失败：$e');
      return;
    }
    try {
      final r = await App.api.review(widget.gameId);
      _setReview(r);
      if (r == null && widget.autoreview) _runReview(openWhenDone: true);
      if (r != null && widget.autoreview) setState(() => _summaryOpen = true);
    } catch (_) {}
  }

  void _setReview(Review? r) => setState(() {
        _review = r;
        _decisions = {for (final d in r?.decisions ?? const <ReviewDecision>[]) d.index: d};
      });

  Future<void> _runReview({bool openWhenDone = true}) async {
    setState(() {
      _reviewing = true;
      _progress = null;
    });
    _poll = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      try {
        final p = await App.api.reviewProgress(widget.gameId);
        if (p.running && mounted) setState(() => _progress = (p.done, p.total));
      } catch (_) {}
    });
    try {
      final r = await App.api.runReview(widget.gameId);
      if (!mounted) return;
      _setReview(r);
      if (openWhenDone) setState(() => _summaryOpen = true);
    } catch (e) {
      if (mounted) setState(() => _error = '复盘失败：$e');
    } finally {
      _poll?.cancel();
      if (mounted) setState(() => _reviewing = false);
    }
  }

  // -- stepping ---------------------------------------------------------------------------

  int get _last => (_events?.length ?? 1) - 1;

  void _go(int i, {bool? animate}) {
    final events = _events;
    if (events == null) return;
    i = i.clamp(0, _last);
    final st = TableState();
    for (var k = 0; k <= i; k++) {
      st.apply(events[k]);
    }
    setState(() {
      // near steps slide; far jumps cut, except to the start of a hand (dealt anew)
      _animate = animate ?? ((i - _index).abs() <= 8 || events[i]['type'] == 'start_kyoku');
      _index = i;
      _st = st;
    });
    _shown.value = st;
    _aids.update(st, openTable: _open);
  }

  void _step(int d) {
    _stop();
    _go(_index + d);
  }

  int _find(int step, bool Function(Map<String, dynamic>) pred) {
    for (var i = _index + step; i >= 0 && i <= _last; i += step) {
      if (pred(_events![i])) return i;
    }
    return _index;
  }

  void _kyoku(int step) {
    _stop();
    _go(_find(step, (e) => e['type'] == 'start_kyoku'));
  }

  void _nextMismatch() {
    final next = _review?.decisions.where((d) => d.index > _index && !d.match).firstOrNull;
    if (next != null) {
      _stop();
      _go(next.index);
    }
  }

  static double _delay(String type) => switch (type) {
        'tsumo' => 0.3,
        'dahai' => 0.6,
        'chi' || 'pon' || 'daiminkan' || 'ankan' || 'kakan' => 1.0,
        'start_kyoku' => 1.4,
        'hora' || 'ryukyoku' => 3.5,
        _ => 0.35,
      };

  void _togglePlay() {
    if (_playing) return _stop();
    setState(() => _playing = true);
    _schedule();
  }

  void _schedule() {
    _player?.cancel();
    final type = _events![_index]['type'] as String;
    _player = Timer(Duration(milliseconds: (_delay(type) * 1000).round()), () {
      if (!mounted || !_playing) return;
      if (_index >= _last) return _stop();
      _go(_index + 1);
      _schedule();
    });
  }

  void _stop() {
    _player?.cancel();
    if (_playing) setState(() => _playing = false);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) {
      _step(1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _kyoku(1);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _kyoku(-1);
    } else if (k == LogicalKeyboardKey.space && e is KeyDownEvent) {
      _togglePlay();
    } else if (k == LogicalKeyboardKey.escape && _summaryOpen) {
      setState(() => _summaryOpen = false);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // -- what the table shows -------------------------------------------------------------

  /// Your discard right after this decision (to tell the drawn tile from a hand tile).
  Map<String, dynamic>? _actualDahai() {
    for (var i = _index + 1; i <= _last; i++) {
      final e = _events![i];
      if (e['type'] == 'dahai' && e['actor'] == _st.human) return e;
      if (e['type'] != 'dora' && e['type'] != 'reach') return null;
    }
    return null;
  }

  static String _pct(double p) => p <= 0 ? '' : (p < 0.01 ? '<1%' : '${(p * 100).round()}%');

  TableDecor _decor() {
    final notes = <int, TileNote>{};
    final dec = _decisions[_index];
    if (dec != null && dec.discard && _hints) {
      final s = _st.seats[_st.human];
      final actual = _actualDahai();
      for (final id in [...s.hand, if (s.drawn >= 0) s.drawn]) {
        final name = _st.tileName[id]!;
        notes[id] = TileNote(
          text: _qView && dec.q.containsKey(name) ? dec.gapOf(name) : _pct(dec.probs[name] ?? 0),
          best: dec.best == name,
          actual: actual != null && actual['pai'] == name && (actual['tsumogiri'] == true) == (id == s.drawn),
        );
      }
    }
    final dim = <int>{
      if (_tsumogiri)
        for (final s in _st.seats)
          for (final r in s.river)
            if (r.tsumogiri) r.id,
    };
    final base = TableDecor(
      notes: notes,
      dim: dim,
      wideFelt: gameDecor.wideFelt,
      doraPanel: gameDecor.doraPanel,
      front: gameDecor.front,
    );
    return _aids.decor(_st, base: base, hover: _hover, openTable: _open);
  }

  // -- widgets ------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final events = _events;
    Widget body;
    if (_error != null && events == null) {
      body = Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: ErrorBox(_error!)));
    } else if (events == null) {
      body = Center(child: Text('读取中…', style: TextStyle(color: C.w(0.5))));
    } else {
      body = Column(children: [
        _header(events),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _stage(events)),
            if (_summaryOpen && _review != null)
              ReviewDrawer(
                review: _review!,
                events: events,
                index: _index,
                onJump: (i) {
                  _stop();
                  _go(i);
                },
                onClose: () => setState(() => _summaryOpen = false),
              ),
          ]),
        ),
      ]);
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: PageBackground(child: body),
    );
  }

  Widget _stage(List<Map<String, dynamic>> events) {
    final ev = events[_index];
    final t = ev['type'];
    final showResult = (t == 'hora' || t == 'ryukyoku' || t == 'end_kyoku') && (_st.horas.isNotEmpty || _st.ryukyoku != null);
    final ai = (App.settings.value?.aiName ?? '').isEmpty ? 'AI' : App.settings.value!.aiName;
    final decor = _decor();
    final risk = _hover == null ? null : decor.risks[_hover];
    final shout = calloutText(ev);
    // the call / riichi / win of this step plays its effect when stepped onto going forward
    final callout = shout == null || !_animate ? null : Callout((ev['actor'] as num).toInt(), shout, _index);
    return Listener(
      onPointerDown: (e) {
        _focus.requestFocus();
        if (e.buttons & kSecondaryMouseButton != 0) _step(-1);
      },
      onPointerSignal: (e) {
        if (e is! PointerScrollEvent || e.scrollDelta.dy == 0) return;
        final now = DateTime.now().millisecondsSinceEpoch.toDouble();
        if (now - _lastWheel < 60) return;
        _lastWheel = now;
        _step(e.scrollDelta.dy > 0 ? 1 : -1);
      },
      child: LayoutBuilder(builder: (context, box) {
        final hud = FrontHud(box.biggest);
        return Stack(children: [
        Positioned.fill(
          child: TableView(
            state: _st,
            step: _index,
            openHands: _open,
            animate: _animate,
            decor: decor,
            onTileTap: (_) => _step(1),
            onEmptyTap: () => _step(1),
            onHover: (id) => setState(() => _hover = id),
          ),
        ),
        if (_st.started) ...hud.seats(_st),
        hud.topLeft([
          if (_st.started) DoraPanel(st: _st),
          if (showResult) _ResultPanel(st: _st),
          if (t == 'end_game') _EndPanel(st: _st, length: '${events.first['length'] ?? 'hanchan'}'),
        ]),
        if (risk != null) Positioned(left: 0, right: 0, bottom: 6, child: Center(child: _RiskChip(riskTip(risk)))),
        if (_review != null && _hints) hud.hint(_HintPanel(dec: _decisions[_index], title: '$ai 推荐', qView: _qView)),
        if (callout != null) hud.fx(_st, callout),
        if (_error != null) Positioned(left: 24, bottom: 24, child: ErrorBox(_error!)),
      ]);
      }),
    );
  }

  Widget _header(List<Map<String, dynamic>> events) {
    final r = _review;
    final ai = (App.settings.value?.aiName ?? '').isEmpty ? 'AI' : App.settings.value!.aiName;
    final current = _kyokus.fold<int>(_kyokus.isEmpty ? 0 : _kyokus.first.index, (cur, k) => k.index <= _index ? k.index : cur);
    return Container(
      decoration: BoxDecoration(color: C.b(0.4), border: Border(bottom: BorderSide(color: C.w(0.1)))),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          child: Row(children: [
            _IconBtn(Icons.arrow_back, '返回牌谱', () => App.go('/logs'), plain: true),
            const SizedBox(width: 6),
            const Text('牌谱回放', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
            const SizedBox(width: 16),
            _IconBtn(Icons.skip_previous, '上一局 (↑)', () => _kyoku(-1)),
            _IconBtn(Icons.chevron_left, '上一步 (←)', () => _step(-1)),
            _IconBtn(_playing ? Icons.pause : Icons.play_arrow, '播放 (空格)', _togglePlay, wide: true),
            _IconBtn(Icons.chevron_right, '下一步 (→)', () => _step(1)),
            _IconBtn(Icons.skip_next, '下一局 (↓)', () => _kyoku(1)),
            const SizedBox(width: 8),
            if (_kyokus.isNotEmpty)
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: C.w(0.1), borderRadius: BorderRadius.circular(6)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: current,
                    isDense: true,
                    focusColor: Colors.transparent,
                    dropdownColor: const Color(0xFF13241C),
                    style: const TextStyle(fontSize: 13, color: C.white),
                    items: [for (final k in _kyokus) DropdownMenuItem(value: k.index, child: Text(k.label))],
                    onChanged: (v) {
                      if (v != null) {
                        _stop();
                        _go(v);
                      }
                      _focus.requestFocus();
                    },
                  ),
                ),
              ),
            const Spacer(),
            if (r != null) ...[
              Tooltip(
                message: '$ai 一致 ${r.summary.matches}/${r.summary.decisions}，恶手（实际选择 < 5%）${r.summary.bad} 处。点击展开复盘摘要',
                child: _Pill(
                  label: '复盘摘要 · 一致率 ${r.summary.rate == null ? '—' : '${(r.summary.rate! * 100).toStringAsFixed(1)}%'} ${_summaryOpen ? '▴' : '▾'}',
                  on: _summaryOpen,
                  onTap: () => setState(() => _summaryOpen = !_summaryOpen),
                ),
              ),
              const SizedBox(width: 8),
              SoftButton(label: '下一处不一致', onPressed: _nextMismatch),
              const SizedBox(width: 12),
              _Check(
                label: 'Q 差',
                on: _qView,
                tip: '把概率换成 Q 差：每个选项比 AI 首选差多少（AI 的价值估计之差，0 = 首选，越大越亏；不是点数）',
                onChanged: (v) => setState(() => _qView = v),
              ),
            ] else
              _ReviewButton(ai: ai, reviewing: _reviewing, progress: _progress, onRun: () => _runReview()),
            Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 12), color: C.w(0.15)),
            if (r != null) _Check(label: 'AI 提示', on: _hints, onChanged: (v) => setState(() => _hints = v)),
            _Check(
                label: '明牌',
                on: _open,
                tip: '显示所有人的手牌',
                onChanged: (v) {
                  setState(() => _open = v);
                  _aids.update(_st, openTable: v);
                }),
            _Check(label: '摸切明暗', on: _tsumogiri, tip: '摸切（摸到就打）的牌在牌河里显示得暗一些', onChanged: (v) => setState(() => _tsumogiri = v)),
            const SizedBox(width: 8),
            AidMenu(extra: [
              AidRow('铳牌', Aid.dealIn.on, (v) => Aid.dealIn.on = v),
              AidRow('别家听牌', Aid.otherWaits.on, (v) => Aid.otherWaits.on = v),
            ]),
            const SizedBox(width: 8),
            HeaderPill(label: '进张分析', tip: '每种打法的向听数和进张（扣除可见的牌）', onTap: () => UkeireDialog.show(context, _shown)),
          ]),
        ),
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: C.b(0.2), border: Border(top: BorderSide(color: C.w(0.05)))),
          child: Row(children: [
            Expanded(
              child: _Scrubber(
                index: _index,
                last: _last,
                marks: [for (final d in r?.decisions ?? const <ReviewDecision>[]) if (!d.match) (d.index, d.bad)],
                onChanged: (i) {
                  _stop();
                  _go(i);
                },
              ),
            ),
            SizedBox(
              width: 80,
              child: Text('$_index/$_last', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: C.w(0.6), fontFeatures: tabular)),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 300,
              child: Text(describe(events[_index], _st.names), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.w(0.8))),
            ),
          ]),
        ),
      ]),
    );
  }
}

// -- header bits ------------------------------------------------------------------------------

class _IconBtn extends StatelessWidget {
  const _IconBtn(this.icon, this.tip, this.onTap, {this.wide = false, this.plain = false});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool wide, plain;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Tooltip(
          message: tip,
          child: Material(
            color: plain ? Colors.transparent : C.w(0.1),
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(6),
              hoverColor: C.w(0.1),
              child: SizedBox(width: wide ? 40 : 30, height: 28, child: Icon(icon, size: 18, color: plain ? C.w(0.6) : C.w(0.9))),
            ),
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.emerald600 : const Color(0x80047857),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6), side: BorderSide(color: on ? C.emerald300 : Colors.transparent)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          hoverColor: C.w(0.08),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), child: Text(label, style: const TextStyle(fontSize: 12))),
        ),
      );
}

class _Check extends StatelessWidget {
  const _Check({required this.label, required this.on, required this.onChanged, this.tip});
  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;
  final String? tip;
  @override
  Widget build(BuildContext context) {
    final w = InkWell(
      onTap: () => onChanged(!on),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: on ? C.emerald : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: on ? C.emerald : C.w(0.4), width: 1.5),
            ),
            child: on ? const Icon(Icons.check, size: 12, color: Color(0xFF04120C)) : null,
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 13)),
        ]),
      ),
    );
    return tip == null ? w : Tooltip(message: tip!, child: w);
  }
}

class _ReviewButton extends StatelessWidget {
  const _ReviewButton({required this.ai, required this.reviewing, required this.progress, required this.onRun});
  final String ai;
  final bool reviewing;
  final (int, int)? progress;
  final VoidCallback onRun;
  @override
  Widget build(BuildContext context) {
    final p = progress;
    final frac = p != null && p.$2 > 0 ? p.$1 / p.$2 : 0.03;
    return Material(
      color: const Color(0xB3047857),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: reviewing ? null : onRun,
        borderRadius: BorderRadius.circular(6),
        hoverColor: C.w(0.08),
        child: Container(
          constraints: const BoxConstraints(minWidth: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(reviewing ? '$ai 复盘中…${p != null && p.$2 > 0 ? ' ${p.$1} / ${p.$2}' : ''}' : '$ai 复盘',
                style: const TextStyle(fontSize: 13, fontFeatures: tabular)),
            if (reviewing) ...[
              const SizedBox(height: 3),
              SizedBox(
                width: 130,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(value: frac, minHeight: 3, backgroundColor: C.w(0.15), color: C.emerald300),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The progress bar: drag or click to seek; marks where you differed from the AI
/// (red: a bad move), a click on a mark jumps there.
class _Scrubber extends StatelessWidget {
  const _Scrubber({required this.index, required this.last, required this.marks, required this.onChanged});
  final int index, last;
  final List<(int, bool)> marks;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const pad = 8.0;
        final w = box.maxWidth - 2 * pad;
        int at(double x) => (((x - pad) / w) * last).round().clamp(0, last);
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => onChanged(_snap(at(d.localPosition.dx), w)),
            onHorizontalDragUpdate: (d) => onChanged(at(d.localPosition.dx)),
            child: CustomPaint(size: Size(box.maxWidth, 32), painter: _ScrubPainter(index, last, marks, pad)),
          ),
        );
      });

  /// A click within a few pixels of a mark lands on it.
  int _snap(int i, double w) {
    final px = last <= 0 ? 0 : w / last;
    for (final (m, _) in marks) {
      if ((m - i).abs() * px <= 4) return m;
    }
    return i;
  }
}

class _ScrubPainter extends CustomPainter {
  _ScrubPainter(this.index, this.last, this.marks, this.pad);
  final int index, last;
  final List<(int, bool)> marks;
  final double pad;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width - 2 * pad;
    final y = size.height / 2;
    double x(int i) => pad + (last <= 0 ? 0 : i / last * w);
    final rail = RRect.fromLTRBR(pad, y - 2, pad + w, y + 2, const Radius.circular(2));
    c.drawRRect(rail, Paint()..color = C.w(0.12));
    c.drawRRect(RRect.fromLTRBR(pad, y - 2, x(index), y + 2, const Radius.circular(2)), Paint()..color = C.emerald);
    for (final (i, bad) in marks) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x(i), y), width: 3, height: 14), const Radius.circular(1)),
          Paint()..color = bad ? const Color(0xFFF43F5E) : C.amber);
    }
    c.drawCircle(Offset(x(index), y), 7, Paint()..color = C.b(0.4));
    c.drawCircle(Offset(x(index), y), 6, Paint()..color = C.emerald300);
  }

  @override
  bool shouldRepaint(_ScrubPainter old) => old.index != index || old.last != last || old.marks.length != marks.length;
}

// -- overlays on the table --------------------------------------------------------------------

/// The AI's top three options at your decision, plus what you did if not among them.
class _HintPanel extends StatelessWidget {
  const _HintPanel({required this.dec, required this.title, required this.qView});
  final ReviewDecision? dec;
  final String title;
  final bool qView;

  @override
  Widget build(BuildContext context) {
    final d = dec;
    final rows = <MapEntry<String, double>>[];
    if (d != null) {
      final ranked = d.probs.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      rows.addAll(ranked.take(3));
      final yours = ranked.where((e) => e.key == d.actual).firstOrNull;
      if (yours != null && !rows.contains(yours)) rows.add(yours);
    }
    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.b(0.45), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.w(0.06))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.w(0.85))),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(child: Text('这一步不是你的决策', style: TextStyle(fontSize: 12, color: C.w(0.4)))),
          )
        else
          for (final (i, e) in rows.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(children: [
                Row(children: [
                  SizedBox(
                    width: 40,
                    child: Text(callName(e.key) ?? '打',
                        style: TextStyle(fontSize: 13, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400, color: i == 0 ? C.amber : C.w(0.75))),
                  ),
                  if (callName(e.key) == null) TileWidget(e.key, width: 20),
                  if (e.key == d!.actual) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: C.white, borderRadius: BorderRadius.circular(3)),
                      child: const Text('你', style: TextStyle(fontSize: 11, height: 1.4, fontWeight: FontWeight.w700, color: Colors.black)),
                    ),
                  ],
                  const Spacer(),
                  Text(qView ? d.gapOf(e.key) : '${(e.value * 100).toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 12, color: C.w(0.8), fontFeatures: tabular)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: e.value.clamp(0.02, 1.0),
                    minHeight: 4,
                    backgroundColor: C.w(0.1),
                    color: i == 0 ? const Color(0xFFFCD34D) : C.w(0.4),
                  ),
                ),
              ]),
            ),
      ]),
    );
  }
}

Widget _panel(Widget child, {double width = 340}) => Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xE608100D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.w(0.1)),
        boxShadow: [BoxShadow(color: C.b(0.5), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: child,
    );

Widget _line(String left, String right, double size, Color color, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(children: [
        Expanded(child: Text(left, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : null))),
        Text(right, style: TextStyle(fontSize: size, color: color, fontFeatures: tabular)),
      ]),
    );

/// The result of the hand: who won, the yaku, the score changes (or the draw).
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.st});
  final TableState st;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final names = st.names;
    for (final hora in st.horas) {
      final a = (hora['actor'] as num).toInt(), tg = (hora['target'] as num).toInt();
      final yaku = [for (final y in (hora['yaku'] as List? ?? const [])) (name: y[0] as String, han: (y[1] as num).toInt())];
      final han = (hora['han'] as num?)?.toInt() ?? 0, fu = (hora['fu'] as num?)?.toInt() ?? 0;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 12));
      rows.add(Text(names[a], overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)));
      rows.add(_line(a == tg ? '自摸' : '荣和 · 放铳 ${names[tg]}', '', 14, C.w(0.65)));
      rows.add(_line('$han 番 $fu 符', limitName(han, fu, yaku.any((y) => yakuman.contains(y.name))), 17, C.amber, bold: true));
      for (final y in yaku.where((y) => y.han > 0)) {
        rows.add(_line(yakuCn[y.name] ?? y.name, '${y.han} 番', 14, C.w(0.8)));
      }
      final ura = (hora['ura_markers'] as List?) ?? const [];
      if (ura.isNotEmpty) {
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Text('里宝牌指示牌', style: TextStyle(fontSize: 13, color: C.w(0.55))),
            const Spacer(),
            for (final t in ura) Padding(padding: const EdgeInsets.only(left: 3), child: TileWidget('$t', width: 18)),
          ]),
        ));
      }
      if (hora == st.horas.last) rows.addAll(_deltas(hora['deltas'] as List));
    }
    final r = st.ryukyoku;
    if (r != null) {
      final tenpai = (r['tenpai'] as List?) ?? const [];
      final who = [for (var i = 0; i < tenpai.length; i++) if (tenpai[i] == true) names[i]];
      rows.add(Text(ryukyokuCn[r['reason'] ?? 'exhaustive'] ?? '流局', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)));
      rows.add(_line('听牌', who.isEmpty ? '无' : who.join('、'), 14, C.w(0.8)));
      rows.addAll(_deltas(r['deltas'] as List));
    }
    return _FadeIn(child: _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: rows)));
  }

  List<Widget> _deltas(List deltas) => [
        Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 10), color: C.w(0.12)),
        for (var i = 0; i < 4; i++)
          () {
            final d = (deltas[i] as num).toInt();
            final col = d > 0 ? C.emerald300 : (d < 0 ? C.rose : C.w(0.5));
            return _line(st.names[i], d > 0 ? '+$d' : (d == 0 ? '±0' : '$d'), 14, col);
          }(),
      ];
}

/// 终局: the final ranking with points and pt.
class _EndPanel extends StatelessWidget {
  const _EndPanel({required this.st, required this.length});
  final TableState st;
  final String length;

  @override
  Widget build(BuildContext context) {
    final sc = st.finalScores ?? st.scores;
    final order = [0, 1, 2, 3]..sort((a, b) => sc[b] != sc[a] ? sc[b] - sc[a] : a - b);
    final s = App.settings.value;
    return _FadeIn(
      child: _panel(
        width: 380,
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text('终局', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final (k, seat) in order.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                RankBadge(k + 1, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(st.names[seat],
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: seat == st.human ? C.emerald300 : C.white, fontWeight: seat == st.human ? FontWeight.w600 : null)),
                ),
                SizedBox(width: 70, child: Text('${sc[seat]}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 15, fontFeatures: tabular))),
                SizedBox(
                  width: 70,
                  child: () {
                    final p = gamePoint(sc, seat, length, s);
                    return Text('${p >= 0 ? '+' : ''}${p.toStringAsFixed(1)}',
                        textAlign: TextAlign.right, style: TextStyle(fontSize: 14, color: p >= 0 ? C.emerald300 : C.rose, fontFeatures: tabular));
                  }(),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(-16 * (1 - t), 0), child: child)),
        child: child,
      );
}

class _RiskChip extends StatelessWidget {
  const _RiskChip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(color: C.b(0.7), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: const TextStyle(fontSize: 14, fontFeatures: tabular)),
      );
}
