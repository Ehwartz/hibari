// 对局 (Play.tsx): a live game against three Mortal bots over the backend's WebSocket.
//
// Server messages are queued and played back at a human pace: discards animate,
// results wait for 「确定」. When a message carries `actions`, playback stops until you
// pick one. On (re)connect the server replays the whole history (flagged `replay`),
// which rebuilds the table without delays.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/prefs.dart';
import '../app/sound.dart';
import '../app/theme.dart';
import '../table/describe.dart';
import '../table/state.dart';
import '../table/table_view.dart';
import '../table/table_widget.dart';
import '../table/tiles.dart';
import '../ui/shell.dart';
import 'game_modals.dart';
import 'play_hud.dart';
import 'table_ui.dart';

// Pause after each event (ms) so the game can be followed.
const _delay = {
  'tsumo': 120,
  'dahai': 520,
  'chi': 1100,
  'pon': 1100,
  'daiminkan': 1100,
  'ankan': 1100,
  'kakan': 1100,
  'reach': 1000,
  'reach_accepted': 150,
  'dora': 300,
  'hora': 1400,
  'ryukyoku': 400,
};

const _introMs = 1300; // the 「东1局」 banner
const _dealStart = 1.1; // the deal starts while the banner fades (s)
const _dealMs = 2000;

/// A state that changes in place; listeners hear every change.
class _TableNotifier extends ChangeNotifier implements ValueListenable<TableState> {
  _TableNotifier(this._value);
  TableState _value;
  @override
  TableState get value => _value;
  set value(TableState v) {
    _value = v;
    notifyListeners();
  }

  void bump() => notifyListeners();
}

class PlayPage extends StatefulWidget {
  const PlayPage({super.key, required this.gameId});
  final String gameId;
  @override
  State<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends State<PlayPage> {
  final _table = _TableNotifier(TableState());
  final _aids = AidState();
  WebSocket? _ws;
  var _gen = 0;
  final _queue = <Map<String, dynamic>>[];
  bool _busy = false;
  Completer<void>? _resume;
  bool _closed = false, _quitting = false;
  Timer? _retry, _quitTimer, _noticeTimer, _autoMove;

  var _step = 0;
  bool _animate = false;
  Callout? _callout;
  var _fxKey = 0;
  int? _pickId;
  int? _hover;

  // 立直: first pick the tile (or cancel), only then declare
  List<String> _riichiTiles = const []; // what riichi can be declared with
  bool _riichiPick = false; // picking it now
  ({Map<String, dynamic> discard, int id})? _riichiMove; // picked: goes out once the declaration is through

  ({List<Map<String, dynamic>> actions, List? hint})? _pending;
  String? _modal; // result | end
  String _status = 'connecting'; // live | reconnecting
  String? _error, _notice;
  ({String round, String sub, int key})? _intro;
  bool _saved = false, _autoplay = false;
  bool _freshKyoku = false; // the history ended right at a hand's start: deal it when play goes on
  var _dealKey = 0;

  TableState get _st => _table.value;

  @override
  void initState() {
    super.initState();
    _aids.addListener(_onAids);
    Prefs.changed.addListener(_onPrefs);
    _connect();
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    _quitTimer?.cancel();
    _noticeTimer?.cancel();
    _autoMove?.cancel();
    _ws?.close();
    _aids.removeListener(_onAids);
    Prefs.changed.removeListener(_onPrefs);
    super.dispose();
  }

  void _onAids() {
    if (mounted) setState(() {});
  }

  void _onPrefs() {
    if (!mounted) return;
    _st.sortOwn = Aid.autoSort.on;
    _aids.update(_st, openTable: false);
    setState(() {});
    _maybeAutoMove();
  }

  // -- connection ---------------------------------------------------------------------------

  Future<void> _connect() async {
    final url = App.api.url('/api/games/${widget.gameId}/ws').replace(scheme: 'ws');
    try {
      final ws = await WebSocket.connect(url.toString());
      if (_closed) {
        await ws.close();
        return;
      }
      _ws = ws;
      // the server replays everything: start from a clean table
      _gen++;
      _queue.clear();
      _table.value = TableState()..sortOwn = Aid.autoSort.on;
      _release();
      setState(() {
        _pending = null;
        _riichiPick = false;
        _riichiMove = null;
        _modal = null;
        _intro = null;
        _status = 'live';
      });
      ws.listen(_onMessage, onDone: () => _onClose(ws.closeCode), onError: (_) {}, cancelOnError: false);
    } catch (_) {
      if (_closed || _quitting) return;
      setState(() => _status = 'reconnecting');
      _retry = Timer(const Duration(milliseconds: 1500), _connect);
    }
  }

  void _onClose(int? code) {
    if (_closed || _quitting || !mounted) return;
    if (code == 4404) {
      setState(() => _error = '找不到这个对局（服务器可能已重启）');
      return;
    }
    setState(() => _status = 'reconnecting');
    _retry = Timer(const Duration(milliseconds: 1500), _connect);
  }

  void _onMessage(dynamic data) {
    final msg = jsonDecode(data as String) as Map<String, dynamic>;
    if (msg['type'] == 'quit') {
      // the server stopped the game (we asked it to): leave right away, whatever is queued
      _quitting = true;
      _quitTimer?.cancel();
      _leave();
      return;
    }
    _queue.add(msg);
    _pump();
  }

  void _send(Map<String, dynamic> m) => _ws?.add(jsonEncode(m));

  Future<void> _pump() async {
    if (_busy) return;
    _busy = true;
    while (_queue.isNotEmpty && mounted) {
      try {
        await _handle(_queue.removeAt(0));
      } catch (e, st) {
        debugPrint('play: $e\n$st');
        if (mounted) _say('显示出错：$e');
      }
    }
    _busy = false;
  }

  Future<void> _waitUser() {
    _resume = Completer<void>();
    return _resume!.future;
  }

  void _release() {
    final r = _resume;
    _resume = null;
    if (r != null && !r.isCompleted) r.complete();
  }

  Future<void> _sleep(int ms) => Future.delayed(Duration(milliseconds: ms));

  void _say(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  // -- playing the messages ----------------------------------------------------------------

  Future<void> _handle(Map<String, dynamic> m) async {
    final gen = _gen;
    switch (m['type']) {
      case 'error':
        if (m['fatal'] == true) {
          setState(() => _error = '${m['message']}');
        } else {
          _say('${m['message']}');
        }
        return;
      case 'saved':
        _say('牌谱已保存：${m['path']}');
        setState(() => _saved = true);
        return;
      case 'autoplay':
        setState(() => _autoplay = m['on'] == true);
        return;
      case 'event':
        break;
      default:
        return;
    }
    final ev = m['event'] as Map<String, dynamic>;
    final replay = m['replay'] == true;
    final type = ev['type'] as String;
    if (replay) {
      if (type == 'start_kyoku') _freshKyoku = true;
      if (type == 'dahai' || type == 'end_kyoku') _freshKyoku = false;
    } else if (_freshKyoku) {
      _freshKyoku = false;
      if (type != 'start_kyoku') {
        setState(() {
          _dealKey++;
          _step++;
          _animate = true;
        });
        await _showIntro(gen);
      }
    }
    if (type == 'dahai' && ev['actor'] == _st.human) {
      _st.pick = _pickId;
      _pickId = null;
    }
    _st.apply(ev);
    _table.bump();
    final settings = App.settings.value;
    Callout? callout;
    if (!replay) {
      final shout = calloutText(ev);
      if (shout != null) callout = Callout((ev['actor'] as num).toInt(), shout, ++_fxKey);
      final voice = Sound.voiceFor(ev);
      if (voice != null) {
        final a = (ev['actor'] as num).toInt();
        Sound.voice(a < _st.players.length ? _st.players[a] : 'ai1', voice, settings?.soundVoice ?? 0.8);
      }
      if (type == 'dahai') Sound.clack(settings?.soundTiles ?? 0.7);
    }
    setState(() {
      _step++;
      _animate = !replay;
      if (callout != null) _callout = callout;
    });
    _aids.update(_st, openTable: false);

    final chosen = _riichiMove;
    _riichiMove = null;
    if (m['actions'] != null) {
      setState(() {
        _pending = (actions: [for (final a in m['actions']) a as Map<String, dynamic>], hint: m['hint'] as List?);
        _riichiTiles = [for (final t in (m['riichi'] as List?) ?? const []) '$t'];
        _riichiPick = false;
      });
      if (type == 'reach' && chosen != null) {
        final a = _discards.where((d) => d['pai'] == chosen.discard['pai'] && d['tsumogiri'] == chosen.discard['tsumogiri']).firstOrNull;
        if (a != null) {
          _act(a, pick: chosen.id);
          return;
        }
      }
      _maybeAutoMove();
      await _waitUser();
      return;
    }
    if (type == 'end_game') {
      setState(() => _modal = 'end');
      return;
    }
    if (replay) return;
    if (type == 'start_kyoku') {
      await _showIntro(gen);
      return;
    }
    if (type == 'end_kyoku' && (_st.horas.isNotEmpty || _st.ryukyoku != null)) {
      setState(() => _modal = 'result');
      // with AI 代打 on, results close by themselves
      final auto = _autoplay ? Timer(const Duration(seconds: 3), _release) : null;
      await _waitUser();
      auto?.cancel();
      if (gen == _gen && mounted) setState(() => _modal = null);
      return;
    }
    await _sleep(_delay[type] ?? 0);
  }

  /// The 「东1局」 banner while the hand is dealt.
  Future<void> _showIntro(int gen) async {
    final st = _st;
    setState(() => _intro = (
          key: ++_fxKey,
          round: '${windName['ESWN'.indexOf(st.bakaze)]}${st.kyoku}局',
          sub: ['${st.honba} 本场', if (st.kyotaku > 0) '供托 ${st.kyotaku}', '亲家 ${st.names[st.oya]}'].join(' · '),
        ));
    // a soft clack per dealt group
    for (var i = 0; i < 16; i++) {
      Timer(Duration(milliseconds: (_dealStart * 1000).round() + i * 45), () => Sound.clack(App.settings.value?.soundTiles ?? 0.7, soft: true));
    }
    await _sleep(_dealMs);
    if (gen == _gen && mounted) setState(() => _intro = null);
  }

  // -- your moves -----------------------------------------------------------------------------

  List<Map<String, dynamic>> get _actions => _pending?.actions ?? const [];
  List<Map<String, dynamic>> get _discards =>
      [for (final a in _actions) if (a['type'] == 'dahai' && (!_riichiPick || _riichiTiles.contains(a['pai']))) a];

  /// A call button: 立直 only asks which tile to declare with.
  void _onCall(Map<String, dynamic> a) {
    if (a['type'] == 'reach' && _riichiTiles.isNotEmpty) {
      _autoMove?.cancel();
      setState(() => _riichiPick = true);
    } else if (a['type'] == 'cancel') {
      setState(() => _riichiPick = false);
    } else {
      _act(a);
    }
  }

  void _act(Map<String, dynamic> a, {int? pick}) {
    _autoMove?.cancel();
    _pickId = pick;
    _send({'type': 'action', 'action': a});
    setState(() {
      _pending = null;
      _riichiPick = false;
    });
    _release();
  }

  /// Automatic moves (the panel on the left). A win on offer is never skipped.
  void _maybeAutoMove() {
    _autoMove?.cancel();
    final acts = _actions;
    if (acts.isEmpty || _autoplay || _riichiPick) return;
    Map<String, dynamic>? find(bool Function(Map<String, dynamic>) f) => acts.where(f).firstOrNull;
    final hora = find((a) => a['type'] == 'hora');
    final pass = find((a) => a['type'] == 'none');
    final tsumogiri = find((a) => a['type'] == 'dahai' && a['tsumogiri'] == true);
    Map<String, dynamic>? move;
    if (hora != null) {
      move = Aid.autoWin.on ? hora : null;
    } else if (acts.length == 1 && acts.first['type'] == 'dahai') {
      move = acts.first; // forced, e.g. after riichi
    } else if (Aid.noCalls.on && pass != null) {
      move = pass;
    } else if (Aid.autoTsumogiri.on && tsumogiri != null) {
      move = tsumogiri;
    }
    if (move == null) return;
    final chosen = move;
    _autoMove = Timer(Duration(milliseconds: chosen['type'] == 'none' ? 0 : 450), () {
      if (mounted && _pending != null) _act(chosen, pick: chosen['type'] == 'dahai' && chosen['tsumogiri'] == true ? _st.seats[_st.human].drawn : null);
    });
  }

  void _discardTile(int id) {
    final name = _st.tileName[id];
    final fromDrawn = id == _st.seats[_st.human].drawn;
    final ds = _discards;
    final a = ds.where((d) => d['pai'] == name && (d['tsumogiri'] == true) == fromDrawn).firstOrNull ?? ds.where((d) => d['pai'] == name).firstOrNull;
    if (a == null) return;
    if (_riichiPick) {
      _riichiMove = (discard: a, id: id);
      _act(_actions.firstWhere((x) => x['type'] == 'reach'));
    } else {
      _act(a, pick: id);
    }
  }

  /// Right click = the default move: pass on a call, or tsumogiri (which also skips riichi).
  /// While picking the riichi tile it takes the riichi back.
  /// Never when a win is on offer, so a stray right click can't throw it away.
  void _rightClick() {
    if (_riichiPick) return setState(() => _riichiPick = false);
    if (_pending == null || _actions.any((a) => a['type'] == 'hora')) return;
    final pass = _actions.where((a) => a['type'] == 'none').firstOrNull ?? _discards.where((a) => a['tsumogiri'] == true).firstOrNull;
    if (pass != null) _act(pass, pick: pass['type'] == 'dahai' ? _st.seats[_st.human].drawn : null);
  }

  void _toggleAutoplay() {
    final on = !_autoplay;
    _send({'type': 'autoplay', 'on': on});
    if (on && _pending != null) {
      // the server resolves the open decision itself
      setState(() {
        _pending = null;
        _riichiPick = false;
      });
      _release();
    }
  }

  void _reorder(int from, int to) {
    final hand = _st.seats[_st.human].hand;
    final id = hand.removeAt(from);
    hand.insert(to, id);
    _table.bump();
    setState(() {
      _step++;
      _animate = true;
    });
  }

  void _leave() {
    if (!mounted) return;
    if (App.route.value.startsWith('/play/${widget.gameId}')) App.go('/');
  }

  /// Leave the game: the server stops it (and saves the log so far with `save`), then home.
  void _quit(bool save) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) return App.go('/');
    _quitting = true;
    _send({'type': 'quit', 'save': save});
    _quitTimer = Timer(const Duration(seconds: 3), _leave); // in case the answer never comes
  }

  Future<void> _confirmQuit() async {
    final gameOver = _modal == 'end' || _st.finalScores != null;
    if (gameOver) return App.go('/');
    final choice = await showDialog<String>(
      context: context,
      barrierColor: C.shadow(0.6),
      builder: (context) => const QuitDialog(),
    );
    if (choice == 'save') _quit(true);
    if (choice == 'drop') _quit(false);
  }

  // -- widgets --------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final st = _st;
    final discardable = _discards.isEmpty ? null : {for (final d in _discards) d['pai'] as String};
    final me = st.seats[st.human];
    final hint = _pending?.hint;
    final topHint = Aid.hints.on && hint != null && hint.isNotEmpty && hint.first['type'] == 'dahai' ? '${(hint.first['tiles'] as List).first}' : null;
    final mine = [...me.hand, if (me.drawn >= 0) me.drawn];
    final base = TableDecor(
      wideFelt: gameDecor.wideFelt,
      doraPanel: gameDecor.doraPanel,
      front: gameDecor.front,
      dim: discardable == null ? const {} : {for (final id in mine) if (!discardable.contains(st.tileName[id])) id},
      glow: topHint == null ? const {} : {for (final id in mine) if (st.tileName[id] == topHint) id},
    );
    final decor = _aids.decor(st, base: base, hover: _hover, discardable: discardable);
    final ai = (App.settings.value?.aiName ?? '').isEmpty ? 'AI' : App.settings.value!.aiName;
    final calls = _riichiPick
        ? [const <String, dynamic>{'type': 'cancel'}]
        : _actions.where((a) => a['type'] != 'dahai').toList();
    final risk = _hover != null ? decor.risks[_hover] : null;

    return PageBackground(
      child: Column(children: [
        _header(),
        if (_error != null)
          Container(
            width: double.infinity,
            color: const Color(0xB3881337),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(_error!, style: const TextStyle(fontSize: 13, color: Color(0xFFFFE4E6))),
              const SizedBox(width: 12),
              InkWell(onTap: () => App.go('/'), child: const Text('返回首页', style: TextStyle(fontSize: 13, decoration: TextDecoration.underline))),
            ]),
          ),
        Expanded(
          child: Listener(
            onPointerDown: (e) {
              if (e.buttons & kSecondaryMouseButton != 0) _rightClick();
            },
            child: LayoutBuilder(builder: (context, box) {
              final hud = FrontHud(box.biggest);
              final callout = _callout;
              return Stack(children: [
              Positioned.fill(
                child: TableView(
                  state: st,
                  step: _step,
                  openHands: false,
                  animate: _animate,
                  dealDelay: _dealStart,
                  dealKey: _dealKey,
                  decor: decor,
                  onTileTap: (id) {
                    if (discardable != null && discardable.contains(st.tileName[id])) _discardTile(id);
                  },
                  onHover: (id) => setState(() => _hover = id),
                  onReorder: Aid.autoSort.on ? null : _reorder,
                ),
              ),
              if (st.started) ...hud.seats(st),
              hud.topLeft([if (st.started) DoraPanel(st: st), const AutoPanel()]),
              if (Aid.hints.on) hud.hint(HintPanel(rows: hintRows(hint), title: '$ai 推荐')),
              if (calls.isNotEmpty) hud.buttons(CallButtons(key: ValueKey((_step, _riichiPick)), actions: calls, onAction: _onCall, scale: hud.callScale, room: hud.callRoom)),
              if (callout != null)
                hud.fx(st, callout, onDone: () {
                  if (_callout == callout) setState(() => _callout = null);
                }),
              if (risk != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 6,
                  child: Center(child: _Chip(riskTip(risk))),
                ),
              if (_notice != null)
                Positioned(left: 0, right: 0, bottom: 150, child: Center(child: _Chip(_notice!))),
              if (_intro != null) Positioned.fill(key: ValueKey(('intro', _intro!.key)), child: IntroBanner(round: _intro!.round, sub: _intro!.sub, ms: _introMs)),
              if (_modal == 'result') Positioned.fill(key: const ValueKey('result'), child: ResultModal(st: st, onClose: _release)),
              if (_modal == 'end')
                Positioned.fill(
                  key: const ValueKey('end'),
                  child: EndModal(st: st, actions: [
                    Tooltip(
                      message: _saved ? '在牌谱回放里复盘，完成后显示复盘摘要' : '保存牌谱中…',
                      child: HeaderPill(
                        label: 'AI 复盘',
                        color: _saved ? C.amber : C.w(0.1),
                        textColor: _saved ? Colors.black : C.w(0.4),
                        onTap: _saved ? () => App.go('/replay/${widget.gameId}?autoreview') : null,
                      ),
                    ),
                    HeaderPill(label: '查看牌谱', onTap: () => App.go('/replay/${widget.gameId}')),
                    HeaderPill(label: '返回主界面', color: C.emerald600, onTap: () => App.go('/')),
                  ]),
                ),
            ]);
            }),
          ),
        ),
      ]),
    );
  }

  Widget _header() => Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: C.b(0.4), border: Border(bottom: BorderSide(color: C.w(0.1)))),
        child: Row(children: [
          HeaderPill(label: '退出对局', onTap: _confirmQuit),
          const SizedBox(width: 12),
          const Text('对局', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
          const SizedBox(width: 10),
          Text(widget.gameId, style: TextStyle(fontSize: 12, fontFamily: 'Consolas', color: C.w(0.35))),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: _status == 'live' ? C.emerald600.withValues(alpha: 0.4) : const Color(0x66D97706),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              _status == 'live' ? '已连接' : (_status == 'connecting' ? '连接中…' : '重连中…'),
              style: TextStyle(fontSize: 12, color: _status == 'live' ? C.emerald300 : C.gold),
            ),
          ),
          const Spacer(),
          HeaderPill(
            label: _autoplay ? 'AI 代打中 · 点击接管' : 'AI 代打',
            tip: '让 AI 替你打（温度在「设置」中调整），可随时关闭',
            color: _autoplay ? const Color(0xFFF59E0B) : null,
            textColor: _autoplay ? Colors.black : null,
            onTap: _toggleAutoplay,
          ),
          const SizedBox(width: 12),
          Text('右键：摸切 / 跳过', style: TextStyle(fontSize: 13, color: C.w(0.4))),
          const SizedBox(width: 12),
          ValueListenableBuilder(
            valueListenable: Prefs.changed,
            builder: (context, _, _) => HeaderPill(
              label: 'AI 提示',
              on: Aid.hints.on,
              tip: '显示 AI 推荐的打法',
              onTap: () => Aid.hints.on = !Aid.hints.on,
            ),
          ),
          const SizedBox(width: 8),
          const AidMenu(),
          const SizedBox(width: 8),
          HeaderPill(label: '进张分析', tip: '每种打法的向听数和进张（扣除可见的牌）', onTap: () => UkeireDialog.show(context, _table)),
        ]),
      );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 700),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(color: C.b(0.7), borderRadius: BorderRadius.circular(99)),
        child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontFeatures: tabular)),
      );
}
