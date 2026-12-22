// Pieces shared by the game and the replay page: the 辅助 menu, the AI options panel,
// the 进张分析 window, header buttons and the aids drawn on the table.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/prefs.dart';
import '../app/theme.dart';
import '../table/aids.dart';
import '../table/describe.dart' show callName;
import '../table/state.dart';
import '../table/table_view.dart';
import '../table/tiles.dart';
import '../ui/tile_widget.dart';

// -- header bits ----------------------------------------------------------------------------------

/// A small rounded toggle / button of the table pages' header.
class HeaderPill extends StatelessWidget {
  const HeaderPill({super.key, required this.label, required this.onTap, this.on = false, this.tip, this.color, this.textColor, this.child});
  final String label;
  final VoidCallback? onTap;
  final bool on;
  final String? tip;
  final Color? color, textColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final w = Material(
      color: color ?? (on ? C.emerald600 : C.w(0.1)),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        hoverColor: C.w(0.1),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: child ?? Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tip!, child: w);
  }
}

class _Switch extends StatelessWidget {
  const _Switch(this.on);
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 32,
        height: 18,
        padding: const EdgeInsets.all(2),
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(color: on ? C.emerald500 : C.w(0.2), borderRadius: BorderRadius.circular(99)),
        child: Container(width: 14, height: 14, decoration: const BoxDecoration(color: C.white, shape: BoxShape.circle)),
      );
}

/// A row of the 辅助 menu: a label and a switch.
class AidRow {
  const AidRow(this.label, this.on, this.set);
  final String label;
  final bool on;
  final ValueChanged<bool> set;
}

/// The 辅助 button: a small panel of on/off switches (the shared aids, then `extra`).
class AidMenu extends StatelessWidget {
  const AidMenu({super.key, this.extra = const []});
  final List<AidRow> extra;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Prefs.changed,
        builder: (context, _, _) {
          final rows = [for (final a in Aid.all) AidRow(a.label, a.on, (v) => a.on = v), ...extra];
          final count = rows.where((r) => r.on).length;
          return MenuAnchor(
            style: MenuStyle(
              backgroundColor: const WidgetStatePropertyAll(Color(0xFF13241C)),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: C.w(0.15)))),
              padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
            ),
            alignmentOffset: const Offset(-120, 6),
            menuChildren: [
              for (final (i, r) in rows.indexed) ...[
                if (i == Aid.all.length && extra.isNotEmpty) Divider(height: 9, color: C.w(0.1), indent: 8, endIndent: 8),
                _AidItem(row: r),
              ],
            ],
            builder: (context, ctl, _) => HeaderPill(
              label: '辅助',
              on: ctl.isOpen,
              color: ctl.isOpen ? C.w(0.25) : null,
              onTap: () => ctl.isOpen ? ctl.close() : ctl.open(),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('辅助', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: C.emerald, borderRadius: BorderRadius.circular(99)),
                  child: Text('$count', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black)),
                ),
                const SizedBox(width: 4),
                Text('▾', style: TextStyle(fontSize: 12, color: C.w(0.6))),
              ]),
            ),
          );
        },
      );
}

class _AidItem extends StatefulWidget {
  const _AidItem({required this.row});
  final AidRow row;
  @override
  State<_AidItem> createState() => _AidItemState();
}

class _AidItemState extends State<_AidItem> {
  late bool _on = widget.row.on;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          setState(() => _on = !_on);
          widget.row.set(_on);
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 172,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(children: [
            Text(widget.row.label, style: const TextStyle(fontSize: 13)),
            const Spacer(),
            _Switch(_on),
          ]),
        ),
      );
}

// -- AI options --------------------------------------------------------------------------------

/// One option in the AI panel.
class HintRow {
  const HintRow({required this.verb, required this.tiles, required this.prob, this.value, this.yours = false});
  final String verb;
  final List<String> tiles;
  final double prob;
  final String? value; // shown instead of the probability (Q gap)
  final bool yours;
}

const hintVerb = {'dahai': '打', 'reach': '立直', 'chi': '吃', 'pon': '碰', 'kan': '杠', 'hora': '和', 'ryukyoku': '流局', 'none': '跳过'};

/// Rows from a live game's hint list (backend mortal.top_actions).
List<HintRow> hintRows(List? hint) => [
      for (final h in hint ?? const [])
        HintRow(verb: hintVerb[h['type']] ?? '${h['type']}', tiles: [for (final t in (h['tiles'] as List? ?? const [])) '$t'], prob: (h['prob'] as num).toDouble()),
    ];

/// Rows from a review decision: the AI's top three, plus what you did when not among them.
List<HintRow> reviewRows(ReviewDecision d, {bool qView = false}) {
  final ranked = d.probs.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final shown = ranked.take(3).toList();
  final yours = ranked.where((e) => e.key == d.actual).firstOrNull;
  if (yours != null && !shown.contains(yours)) shown.add(yours);
  return [
    for (final e in shown)
      HintRow(
        verb: callName(e.key) ?? '打',
        tiles: callName(e.key) == null ? [e.key] : const [],
        prob: e.value,
        value: qView ? d.gapOf(e.key) : null,
        yours: e.key == d.actual,
      ),
  ];
}

class HintPanel extends StatelessWidget {
  const HintPanel({super.key, required this.rows, required this.title, this.empty = '等待决策…'});
  final List<HintRow> rows;
  final String title, empty;

  @override
  Widget build(BuildContext context) => Container(
        width: 220,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.b(0.45), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.w(0.06))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.w(0.85))),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(child: Text(empty, style: TextStyle(fontSize: 12, color: C.w(0.4)))),
            )
          else
            for (final (i, r) in rows.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(children: [
                  Row(children: [
                    SizedBox(
                      width: 40,
                      child: Text(r.verb,
                          style: TextStyle(fontSize: 13, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400, color: i == 0 ? C.amber : C.w(0.75))),
                    ),
                    for (final t in r.tiles.take(4)) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 20)),
                    if (r.yours) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(color: C.white, borderRadius: BorderRadius.circular(3)),
                        child: const Text('你', style: TextStyle(fontSize: 11, height: 1.4, fontWeight: FontWeight.w700, color: Colors.black)),
                      ),
                    ],
                    const Spacer(),
                    Text(r.value ?? '${(r.prob * 100).toStringAsFixed(1)}%', style: TextStyle(fontSize: 12, color: C.w(0.8), fontFeatures: tabular)),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: r.prob.clamp(0.02, 1.0),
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

// -- 进张分析 ---------------------------------------------------------------------------------

String _shantenText(int n) => n < 0 ? '和了' : (n == 0 ? '听牌' : '$n 向听');

/// Per discard (your turn) or for the hand: the shanten and the draws that improve it,
/// with the copies left after the tiles you can see.
class UkeireDialog extends StatefulWidget {
  const UkeireDialog({super.key, required this.state});
  final ValueListenable<TableState> state;

  static void show(BuildContext context, ValueListenable<TableState> state) =>
      showDialog(context: context, barrierColor: C.b(0.45), builder: (_) => UkeireDialog(state: state));

  @override
  State<UkeireDialog> createState() => _UkeireDialogState();
}

class _UkeireDialogState extends State<UkeireDialog> {
  Ukeire? _result;
  String? _error;
  String _key = '';

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_update);
    _update();
  }

  @override
  void dispose() {
    widget.state.removeListener(_update);
    super.dispose();
  }

  // recompute whenever your hand or the visible tiles change
  void _update() {
    final st = widget.state.value;
    final hand = st.concealed(st.human);
    final visible = visibleCounts(st);
    final key = '$hand$visible';
    if (key == _key) return;
    _key = key;
    if (hand.isEmpty || hand.length % 3 == 0 || hand.contains('?')) {
      setState(() => _result = null);
      return;
    }
    AidCache.ukeire(hand, visible).then((r) {
      if (mounted && key == _key) {
        setState(() {
          _result = r;
          _error = null;
        });
      }
    }).catchError((Object e) {
      if (mounted) setState(() => _error = '$e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final best = r?.options.firstOrNull;
    final hand = widget.state.value.concealed(widget.state.value.human);
    return Dialog(
      backgroundColor: const Color(0xFF11201A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.w(0.15))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 640),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.1)))),
            child: Row(children: [
              const Text('进张分析', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(child: Text('剩余枚数已扣除可见的牌：牌河、副露、宝牌指示牌和你的手牌', style: TextStyle(fontSize: 12, color: C.w(0.5)))),
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close, size: 18, color: C.w(0.6)), tooltip: '关闭 (Esc)'),
            ]),
          ),
          Flexible(
            child: _error != null
                ? Padding(padding: const EdgeInsets.all(24), child: Text('分析失败：$_error', style: const TextStyle(color: C.rose)))
                : r == null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(hand.length % 3 == 0 ? '鸣牌后等待打牌…' : '计算中…', style: TextStyle(color: C.w(0.5))),
                      )
                    : ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), children: [
                        for (final (i, o) in r.options.indexed)
                          () {
                            final top = best != null && o.shanten == best.shanten && o.total == best.total;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              decoration: BoxDecoration(
                                color: top ? C.emerald500.withValues(alpha: 0.1) : null,
                                borderRadius: BorderRadius.circular(8),
                                border: Border(bottom: BorderSide(color: C.w(0.05))),
                              ),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                SizedBox(
                                  width: 74,
                                  child: o.discard == null
                                      ? Padding(padding: const EdgeInsets.only(top: 4), child: Text('当前手牌', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.w(0.5))))
                                      : Column(children: [
                                          Text('打', style: TextStyle(fontSize: 11, color: C.w(0.5))),
                                          const SizedBox(height: 2),
                                          TileWidget(o.discard!, width: 34),
                                        ]),
                                ),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Text(_shantenText(o.shanten),
                                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: o.shanten <= 0 ? C.amber : C.white)),
                                      const SizedBox(width: 12),
                                      Text('进张 ${o.tiles.length} 种 ${o.total} 枚', style: const TextStyle(fontSize: 14, fontFeatures: tabular)),
                                      if (top && i == 0 && r.discard) ...[
                                        const SizedBox(width: 10),
                                        const Text('最多进张', style: TextStyle(fontSize: 12, color: C.emerald300)),
                                      ],
                                    ]),
                                    const SizedBox(height: 8),
                                    if (o.tiles.isEmpty) Text('没有能减少向听的进张', style: TextStyle(fontSize: 12, color: C.w(0.4))),
                                    Wrap(spacing: 8, runSpacing: 6, children: [
                                      for (final t in o.tiles)
                                        Column(children: [
                                          TileWidget(t.tile, width: 26),
                                          Text('×${t.left}', style: TextStyle(fontSize: 11, color: t.left <= 1 ? C.rose : C.w(0.6), fontFeatures: tabular)),
                                        ]),
                                    ]),
                                  ]),
                                ),
                              ]),
                            );
                          }(),
                      ]),
          ),
        ]),
      ),
    );
  }
}

// -- the aids on the table ----------------------------------------------------------------------

/// Computes the aids for a table state (asynchronously where the backend is asked) and
/// turns them into table decorations. One per page; call `update` on every new state.
class AidState extends ChangeNotifier {
  OwnWaits? own;
  RonInfo? ron;
  List<OpponentDanger> danger = const [];
  int _gen = 0;

  void update(TableState st, {required bool openTable}) {
    final gen = ++_gen;
    final me = st.human;
    danger = Aid.danger.on ? computeDanger(st, me) : const [];
    if (Aid.waits.on || Aid.furiten.on) {
      unawaited(ownWaits(st, me).then((w) {
        if (gen == _gen) {
          own = w;
          notifyListeners();
        }
      }).catchError((Object _) {}));
    } else {
      own = null;
    }
    if (openTable && (Aid.dealIn.on || Aid.otherWaits.on)) {
      unawaited(ronInfo(st).then((r) {
        if (gen == _gen) {
          ron = r;
          notifyListeners();
        }
      }).catchError((Object _) {}));
    } else {
      ron = null;
    }
    notifyListeners();
  }

  /// The decorations for `st` (the aids switched on), merged into `base`.
  TableDecor decor(TableState st, {TableDecor base = const TableDecor(), int? hover, Set<String>? discardable, bool openTable = false}) {
    final me = st.human;
    final seat = st.seats[me];
    final mine = [...seat.hand, if (seat.drawn >= 0) seat.drawn];
    final risks = <int, List<double>>{};
    if (danger.isNotEmpty) {
      for (final id in mine) {
        risks[id] = tileRisks(danger, st.tileName[id]!);
      }
    }
    final waitEdge = <int>{};
    final tileWaits = <int, (List<Wait>, bool)>{};
    final w = own;
    if (w != null && Aid.waits.on) {
      for (final id in mine) {
        // after riichi only the drawn tile can go
        if (seat.riichiAccepted && id != seat.drawn) continue;
        if (discardable != null && !discardable.contains(st.tileName[id])) continue;
        final ws = w.byDiscard[kind(st.tileName[id]!)];
        if (ws == null) continue;
        waitEdge.add(id);
        tileWaits[id] = (ws, Aid.furiten.on && furitenAfter(st, me, st.tileName[id]!, ws));
      }
    }
    final hand = w?.hand;
    final furiten = Aid.furiten.on && hand != null && hand.isNotEmpty && isFuriten(st, me, hand.map((x) => x.tile));
    final dealIn = <int>{};
    final r = ron;
    if (r != null && Aid.dealIn.on && openTable) {
      for (var s = 0; s < 4; s++) {
        for (final id in [...st.seats[s].hand, if (st.seats[s].drawn >= 0) st.seats[s].drawn]) {
          final n = st.tileName[id]!;
          if (n != '?' && r.dealIn[s].contains(kind(n))) dealIn.add(id);
        }
      }
    }
    final hoverName = hover == null ? null : st.tileName[hover];
    return TableDecor(
      notes: base.notes,
      dim: base.dim,
      glow: base.glow,
      waitEdge: waitEdge,
      dealIn: dealIn,
      risks: risks,
      ownWaits: Aid.waits.on ? hand : null,
      ownFuriten: furiten,
      tileWaits: tileWaits,
      seatWaits: r != null && Aid.otherWaits.on && openTable ? r.seats : const [],
      sameKind: Aid.sameTile.on && hoverName != null && hoverName != '?' ? kind(hoverName) : null,
      wideFelt: base.wideFelt,
      doraPanel: base.doraPanel,
      front: base.front,
    );
  }
}

/// The tooltip text of a tile's 铳率 (per opponent).
String riskTip(List<double> risks) => [for (final (j, s) in dangerSides.indexed) '${s.label} ${(risks[j] * 100).toStringAsFixed(1)}%'].join('  ');
