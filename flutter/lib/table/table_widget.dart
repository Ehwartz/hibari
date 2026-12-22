// The table as a widget: give it a state, it moves every tile to its new place.
// Used by the replay page (and later the game page). Owns the ticker and the sprites;
// the face images are loaded once for the whole app.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/skin.dart';
import '../app/theme.dart';
import 'layout.dart';
import 'points.dart';
import 'state.dart';
import 'table_view.dart';

Future<Faces>? _faces;

/// The tile faces, rasterised once (assets/tiles).
Future<Faces> loadFaces() => _faces ??= Faces.load();

/// The cloth chosen in the settings: preset colours, or the uploaded picture.
class FeltChoice {
  FeltChoice(this.colors, this.imageUrl);
  final (Color, Color) colors;
  final String? imageUrl;

  static FeltChoice current() {
    final s = App.settings.value;
    final key = s?.felt ?? 'theme';
    final preset = felts[key];
    final url = key == 'custom' ? App.assetUrl(s, 'felt') : null;
    return FeltChoice(preset == null ? Skin.now.felt : (preset.$2, preset.$3), url);
  }
}

class TableView extends StatefulWidget {
  const TableView({
    super.key,
    required this.state,
    required this.step,
    this.openHands = true,
    this.animate = true,
    this.decor = const TableDecor(),
    this.onTileTap,
    this.onHover,
    this.onReorder,
    this.onEmptyTap,
    this.dealDelay = 0,
    this.dealKey = 0,
  });

  /// Changing it deals the hand again (the game page, after rebuilding the table silently).
  final int dealKey;

  /// Seconds before a new hand's tiles start dropping in (the game shows a banner first).
  final double dealDelay;

  /// A click on one of your hand tiles (its id).
  final ValueChanged<int>? onTileTap;

  /// The mouse moved onto / off one of your hand tiles.
  final ValueChanged<int?>? onHover;

  /// Your hand rearranged by dragging (auto-sort off): from index, to index.
  final void Function(int from, int to)? onReorder;

  /// A click anywhere else on the table.
  final VoidCallback? onEmptyTap;

  /// The table to show. A new object (or a new `step`) means it changed.
  final TableState state;
  final int step;
  final bool openHands;

  /// Slide the tiles to their new places (off: jump, e.g. a far seek).
  final bool animate;
  final TableDecor decor;

  @override
  State<TableView> createState() => _TableViewState();
}

class _TableViewState extends State<TableView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = ValueNotifier(0);
  final _sprites = <int, Sprite>{};
  Faces? _faces;
  String? _error;
  double _now = 0;
  bool _dirty = true;
  bool _active = false; // something moved or faded at the last tick
  ui.Image? _feltImage;
  String? _feltUrl;
  int? _hover;
  Offset? _mouse; // where the mouse is over the table
  final _raise = <int, double>{}; // how far each hand tile has risen under the mouse, 0-1
  bool _gaps = false; // mouse on the centre console: 点差
  ({int id, Offset at, int to})? _drag; // the tile picked up: its centre (tile units), the slot it would take
  ({int id, Offset pos, Offset centre})? _press; // the mouse button went down on this tile
  Size _size = Size.zero;
  String _round = '';

  /// The hand being shown: a new one is dealt anew.
  static String _roundOf(TableState s) => '${s.bakaze}${s.kyoku}-${s.honba}-${s.dora.isEmpty ? -1 : s.dora.first}';

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    loadFaces().then((f) {
      if (!mounted) return;
      setState(() => _faces = f);
      _round = _roundOf(widget.state);
      _relayout();
    }).catchError((Object e) {
      if (mounted) setState(() => _error = '$e');
    });
    App.settings.addListener(_loadFelt);
    _loadFelt();
  }

  @override
  void dispose() {
    App.settings.removeListener(_loadFelt);
    _ticker.dispose();
    super.dispose();
  }

  void _loadFelt() {
    final url = FeltChoice.current().imageUrl;
    if (url == _feltUrl) return;
    _feltUrl = url;
    if (url == null) {
      setState(() => _feltImage = null);
      return;
    }
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (mounted && _feltUrl == url) setState(() => _feltImage = info.image);
      stream.removeListener(l);
    }, onError: (_, _) => stream.removeListener(l));
    stream.addListener(l);
  }

  @override
  void didUpdateWidget(TableView old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state || old.step != widget.step || old.openHands != widget.openHands) {
      // a new hand: deal it (tiles drop in one after another)
      final round = _roundOf(widget.state);
      final deal = round != _round || widget.dealKey != old.dealKey;
      _round = round;
      _refresh(animate: widget.animate, deal: deal);
      _leaveHover();
    }
    _dirty = true;
  }

  /// The tile under the mouse went away while the mouse stood still (discarded, or the hand
  /// closed up): it is no longer pointed at.
  void _leaveHover() {
    final p = _press;
    if (p != null && !_handRects().any((r) => r.$1 == p.id)) _press = null;
    final h = _hover;
    if (h == null || _drag != null || (_mouse != null && _hit(_mouse!) == h)) return;
    _hover = null;
    // the page is being built right now: tell it after this frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _hover == null) widget.onHover?.call(null);
    });
  }

  /// Moves the raised tiles a step: up under the mouse, down again elsewhere. True while any moves.
  bool _easeRaise(double dt) {
    var moving = false;
    final pressed = _press?.id;
    final h = _drag == null ? pressed ?? _hover : null;
    if (h != null) _raise.putIfAbsent(h, () => 0);
    for (final id in _raise.keys.toList()) {
      final to = id == h ? (pressed == null ? 1.0 : 1.5) : 0.0; // held down: a little higher
      final v = _raise[id]!;
      if (v == to) {
        if (to == 0) _raise.remove(id);
        continue;
      }
      // eases out: quick at first, settling; falls a little slower than it rises
      final n = v + (to - v) * (1 - math.exp(-dt / (to > v ? 0.055 : 0.075)));
      _raise[id] = (n - to).abs() < 0.004 ? to : n;
      moving = true;
    }
    return moving;
  }

  void _tick(Duration elapsed) {
    final last = _now;
    _now = elapsed.inMicroseconds / 1e6;
    final raising = _easeRaise((_now - last).clamp(0.0, 0.05));
    final moving = raising || _sprites.values.any((s) => s.busy(_now) || (s.spawn && _now < s.t0 + s.delay + s.dur));
    // the frame after the motion ends too: the last frame painted while moving shows the tiles
    // a little short of their places (and without their marks, e.g. the AI hint on a draw)
    final settled = _active && !moving;
    if (_dirty || moving || settled) {
      _repaint.value++;
      _dirty = false;
    }
    _active = moving;
  }

  double? _front; // the cloth's half width, for the front row (null: no front row)

  double? _dealt; // when the last deal began

  /// Everything to its place at once: the faces are loaded, or the cloth has a new width.
  /// The first hand often arrives before the faces: a deal that is still running goes on (from
  /// its start if nothing of it could be seen yet), it does not jump to its end.
  void _relayout() {
    final dealing = {for (final e in _sprites.entries) if (e.value.spawn && (!_seen || e.value.busy(_now))) e.key: e.value};
    final from = _dealt;
    final late = from == null ? 0.0 : math.max(0.0, _now - from - widget.dealDelay);
    _refresh(animate: false);
    dealing.forEach((id, sp) {
      if (_sprites[id] != sp) return;
      sp.drop(sp.t0 + (_seen ? 0 : late), sp.delay);
    });
    if (!_seen && from != null) _dealt = from + late;
    _seen = _faces != null;
  }

  bool _seen = false; // the table has been on screen: the faces are loaded

  void _refresh({required bool animate, bool deal = false}) {
    if (deal && animate) {
      _dealt = _now;
      _sprites.clear(); // also when these tiles were already laid out silently
    }
    final st = widget.state;
    final targets = compute(st, widget.openHands, doraOnTable: !widget.decor.doraPanel, front: _front);
    _makeRoom(targets);
    _sprites.removeWhere((id, sp) => !targets.containsKey(id));
    for (final e in _sprites.entries) {
      e.value.name = st.tileName[e.key]!; // a hidden tile turned out to be this one
    }
    var wave = 0;
    targets.forEach((id, place) {
      final sp = _sprites[id];
      if (sp == null) {
        final n = Sprite(st.tileName[id]!, place, _now);
        if (animate) n.drop(_now, deal ? widget.dealDelay + wave++ * 0.012 : 0);
        _sprites[id] = n;
      } else if (animate) {
        if (sp.to.p != place.p || sp.to.angle != place.angle || sp.to.look != place.look || sp.to.scale != place.scale) {
          sp.moveTo(place, _now);
        }
      } else {
        sp
          ..from = place
          ..to = place
          ..dur = 0
          ..spawn = false;
      }
    });
    _dirty = true;
  }

  // -- your hand under the mouse ---------------------------------------------------------

  /// Your hand tiles (hand, then the draw) with their rectangles, in widget pixels.
  List<(int, Rect)> _handRects() {
    final g = tableGeometry(_size, widget.decor);
    final seat = widget.state.seats[widget.state.human];
    final out = <(int, Rect)>[];
    for (final id in [...seat.hand, if (seat.drawn >= 0) seat.drawn]) {
      final sp = _sprites[id];
      if (sp == null || sp.to.look != Look.own) continue;
      final k = sp.to.scale;
      final c = g.origin + sp.to.p * g.px;
      // the whole tile, with its top side and a little more above
      out.add((id, Rect.fromLTRB(c.dx - w * k * g.px / 2, c.dy - (h / 2 + sideDepth(Look.own)) * k * g.px - 0.1 * g.px, c.dx + w * k * g.px / 2, c.dy + h * k * g.px / 2 + 0.4 * g.px)));
    }
    return out;
  }

  int? _hit(Offset pos) {
    for (final (id, r) in _handRects()) {
      if (r.contains(pos)) return id;
    }
    return null;
  }

  void _setGaps(Offset? pos) {
    var on = false;
    if (pos != null && widget.state.started) {
      final g = tableGeometry(_size, widget.decor);
      final p = (pos - g.origin) / g.px;
      on = p.dx.abs() <= consoleHalf && p.dy.abs() <= consoleHalf;
    }
    if (on == _gaps) return;
    setState(() => _gaps = on);
    _dirty = true;
  }

  void _setHover(int? id) {
    if (id == _hover) return;
    setState(() => _hover = id);
    _dirty = true;
    widget.onHover?.call(id);
  }

  // -- arranging your hand: pick a tile up, the others make room, let it go ----------------

  /// Your hand's slots from left to right (the draw is not one of them).
  List<Place> _slots(Map<int, Place> targets) => [for (final id in widget.state.seats[widget.state.human].hand) targets[id]!];

  /// While a tile is held, the others stand as if it were already in its new slot.
  void _makeRoom(Map<int, Place> targets) {
    final d = _drag;
    if (d == null) return;
    final hand = widget.state.seats[widget.state.human].hand;
    if (!hand.contains(d.id)) {
      _drag = null; // it left the hand meanwhile
      return;
    }
    final slots = _slots(targets);
    final order = [...hand]..remove(d.id);
    order.insert(d.to.clamp(0, order.length), d.id);
    for (final (i, id) in order.indexed) {
      targets[id] = slots[i];
    }
  }

  void _pointerDown(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) return;
    final id = _hit(e.localPosition);
    if (id == null || !widget.state.seats[widget.state.human].hand.contains(id)) return;
    _press = (id: id, pos: e.localPosition, centre: _sprites[id]!.to.p);
    _dirty = true;
  }

  Offset? _last; // where the mouse was last while dragging

  void _dragMove(Offset pos) {
    _mouse = pos;
    final p = _press;
    if (p == null) return;
    final started = _drag == null;
    // it stays under the mouse where it was gripped, a little above the row
    final at = p.centre + (pos - p.pos) / tableGeometry(_size, widget.decor).px - const Offset(0, 0.54);
    final slots = _slots(compute(widget.state, widget.openHands, doraOnTable: !widget.decor.doraPanel, front: _front));
    var to = 0;
    for (var i = 1; i < slots.length; i++) {
      if ((slots[i].p.dx - at.dx).abs() < (slots[to].p.dx - at.dx).abs()) to = i;
    }
    final moved = _drag?.to != to;
    _drag = (id: p.id, at: at, to: to);
    if (moved) _refresh(animate: true);
    if (started) setState(() {}); // the cursor
    _dirty = true;
  }

  void _dragEnd(Offset? pos) {
    final d = _drag, p = _press;
    _press = null;
    _drag = null;
    _dirty = true;
    if (d == null) return;
    // from where it was let go into its slot
    final sp = _sprites[d.id];
    if (sp != null) {
      final slot = sp.to;
      _raise.remove(d.id);
      sp
        ..from = Place(d.at, 0, slot.look, slot.scale)
        ..to = Place(d.at, 0, slot.look, slot.scale)
        ..dur = 0;
      sp.moveTo(slot, _now);
      sp.arc = 0;
    }
    final from = widget.state.seats[widget.state.human].hand.indexOf(d.id);
    if (from >= 0 && d.to != from) {
      widget.onReorder?.call(from, d.to);
    } else {
      _refresh(animate: true);
      // a click with an unsteady hand
      if (pos != null && p != null && (pos - p.pos).distance < 6) widget.onTileTap?.call(d.id);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Center(child: Text(_error!, style: TextStyle(color: C.rose)));
    final faces = _faces;
    if (faces == null) return const SizedBox.expand();
    final felt = FeltChoice.current();
    final interactive = widget.onTileTap != null || widget.onHover != null || widget.onReorder != null;
    final decor = widget.decor.copyWith(felt: felt.colors, feltImage: _feltImage);
    final paint = CustomPaint(
      size: Size.infinite,
      painter: TablePainter(
        st: () => widget.state,
        sprites: _sprites,
        faces: faces,
        now: () => _now,
        repaint: _repaint,
        hover: _hover,
        raise: _raise,
        dpr: MediaQuery.devicePixelRatioOf(context),
        drag: () => _drag,
        gaps: _gaps,
        decor: decor,
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      _size = box.biggest;
      // the front row's melds follow the cloth's width: lay out again when it changes
      final front = widget.decor.front ? feltHalfWidth(_size, widget.decor) : null;
      if (front != _front) {
        _front = front;
        _relayout();
      }
      final g = tableGeometry(_size, widget.decor);
      return Stack(children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: ClothPainter(decor, faces.grain)))),
        Positioned.fill(child: _input(paint, interactive)),
        if (_gaps)
          Positioned(
            left: g.origin.dx - 150,
            top: g.origin.dy + (consoleHalf + 0.5) * g.px,
            child: IgnorePointer(child: GapPanel(state: widget.state)),
          ),
      ]);
    });
  }

  Widget _input(Widget paint, bool interactive) {
    if (!interactive) {
      return MouseRegion(onHover: (e) => _setGaps(e.localPosition), onExit: (_) => _setGaps(null), child: paint);
    }
    return MouseRegion(
        cursor: _drag != null
            ? SystemMouseCursors.grabbing
            : _hover != null && widget.onTileTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        onHover: (e) {
          _mouse = e.localPosition;
          _setHover(_hit(e.localPosition));
          _setGaps(e.localPosition);
        },
        onExit: (_) {
          _mouse = null;
          _setHover(null);
          _setGaps(null);
        },
        child: Listener(
          onPointerDown: widget.onReorder == null ? null : _pointerDown,
          onPointerUp: (_) {
            if (_drag == null) _press = null;
            _dirty = true;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) {
              final id = _hit(e.localPosition);
              if (id != null) {
                widget.onTileTap?.call(id);
              } else {
                widget.onEmptyTap?.call();
              }
            },
            onPanUpdate: widget.onReorder == null ? null : (e) => _dragMove(_last = e.localPosition),
            onPanEnd: widget.onReorder == null ? null : (_) => _dragEnd(_last),
            onPanCancel: widget.onReorder == null ? null : () => _dragEnd(null),
            child: paint,
          ),
        ),
      );
  }
}

/// 点差 (while the mouse is on the centre console): what it takes to overtake each player
/// ahead of you.
class GapPanel extends StatelessWidget {
  const GapPanel({super.key, required this.state});
  final TableState state;

  static const _rel = ['', '下家', '对家', '上家'];

  @override
  Widget build(BuildContext context) {
    final s = state;
    final rows = comebacks(s.scores, s.human, s.oya, s.honba, s.kyotaku)
      ..sort((a, b) => (a.seat - s.human + 4) % 4 - (b.seat - s.human + 4) % 4);
    final dim = C.w(0.45);
    return Container(
      width: 300,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: C.panel.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.w(0.15)),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 12.5, color: C.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (final (i, r) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(border: i < rows.length - 1 ? Border(bottom: BorderSide(color: C.w(0.1))) : null),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(_rel[(r.seat - s.human + 4) % 4], style: TextStyle(color: C.w(0.55))),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s.names[r.seat], overflow: TextOverflow.ellipsis)),
                  Text(
                    r.need != null ? '领先你 ${-r.gap}' : (r.gap != 0 ? '落后你 ${r.gap}' : '同分'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontFeatures: tabular,
                      color: r.need != null ? C.rose : C.emerald300,
                    ),
                  ),
                ]),
                if (r.need != null) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    for (final way in WinWay.values) ...[
                      if (way != WinWay.direct) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(4)),
                          child: Column(children: [
                            Text(winWayNames[way]!, style: TextStyle(fontSize: 11, color: dim)),
                            Text(
                              r.need![way] ?? '役满也不够',
                              style: r.need![way] != null ? const TextStyle(fontWeight: FontWeight.bold) : TextStyle(color: C.w(0.4)),
                            ),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ],
              ]),
            ),
          const SizedBox(height: 4),
          Text('逆转所需的最小和牌，已算入本场和供托；同分时座位靠前（起家方向）者在上。',
              style: TextStyle(fontSize: 10.5, height: 1.4, color: C.w(0.4))),
        ]),
      ),
    );
  }
}
