// The table as a widget: give it a state, it moves every tile to its new place.
// Used by the replay page (and later the game page). Owns the ticker and the sprites;
// the face images are loaded once for the whole app.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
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
    final key = s?.felt ?? 'green';
    final preset = felts[key] ?? felts['green']!;
    final url = key == 'custom' ? App.assetUrl(s, 'felt') : null;
    return FeltChoice((preset.$2, preset.$3), url);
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
  bool _gaps = false; // mouse on the centre console: 点差
  ({int id, double x, int insert})? _drag;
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
      _refresh(animate: false);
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
    }
    _dirty = true;
  }

  void _tick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;
    final moving = _sprites.values.any((s) => s.busy(_now) || (s.spawn && _now < s.t0 + s.delay + s.dur));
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

  void _refresh({required bool animate, bool deal = false}) {
    final st = widget.state;
    final targets = compute(st, widget.openHands, doraOnTable: !widget.decor.doraPanel, front: _front);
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
      // a little taller than the face: the side shows below it, the lift above
      out.add((id, Rect.fromLTRB(c.dx - w * k * g.px / 2, c.dy - h * k * g.px / 2 - 0.3 * g.px, c.dx + w * k * g.px / 2, c.dy + h * k * g.px / 2 + 0.4 * g.px)));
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

  int _insertAt(double x) {
    final seat = widget.state.seats[widget.state.human];
    final rects = _handRects().where((e) => seat.hand.contains(e.$1)).toList();
    var at = 0;
    for (final (_, r) in rects) {
      if (x > r.center.dx) at++;
    }
    return at;
  }

  void _dragStart(Offset pos) {
    final id = _hit(pos);
    final seat = widget.state.seats[widget.state.human];
    if (id == null || !seat.hand.contains(id)) return;
    final g = tableGeometry(_size, widget.decor);
    _drag = (id: id, x: (pos.dx - g.origin.dx) / g.px, insert: _insertAt(pos.dx));
    _dirty = true;
  }

  void _dragUpdate(Offset pos) {
    final d = _drag;
    if (d == null) return;
    final g = tableGeometry(_size, widget.decor);
    _drag = (id: d.id, x: (pos.dx - g.origin.dx) / g.px, insert: _insertAt(pos.dx));
    _dirty = true;
  }

  void _dragEnd() {
    final d = _drag;
    _drag = null;
    _dirty = true;
    if (d == null) return;
    final hand = widget.state.seats[widget.state.human].hand;
    final from = hand.indexOf(d.id);
    var to = d.insert > from ? d.insert - 1 : d.insert;
    to = to.clamp(0, hand.length - 1);
    if (from >= 0 && to != from) widget.onReorder?.call(from, to);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: C.rose)));
    final faces = _faces;
    if (faces == null) return const SizedBox.expand();
    final felt = FeltChoice.current();
    final interactive = widget.onTileTap != null || widget.onHover != null || widget.onReorder != null;
    final paint = CustomPaint(
      size: Size.infinite,
      painter: TablePainter(
        st: () => widget.state,
        sprites: _sprites,
        faces: faces,
        now: () => _now,
        repaint: _repaint,
        hover: _hover,
        drag: _drag,
        gaps: _gaps,
        decor: widget.decor.copyWith(felt: felt.colors, feltImage: _feltImage),
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      _size = box.biggest;
      // the front row's melds follow the cloth's width: lay out again when it changes
      final front = widget.decor.front ? feltHalfWidth(_size, widget.decor) : null;
      if (front != _front) {
        _front = front;
        _refresh(animate: false);
      }
      final g = tableGeometry(_size, widget.decor);
      return Stack(children: [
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
        cursor: _hover != null && widget.onTileTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        onHover: (e) {
          _setHover(_hit(e.localPosition));
          _setGaps(e.localPosition);
        },
        onExit: (_) {
          _setHover(null);
          _setGaps(null);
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
          onHorizontalDragStart: widget.onReorder == null ? null : (e) => _dragStart(e.localPosition),
          onHorizontalDragUpdate: widget.onReorder == null ? null : (e) => _dragUpdate(e.localPosition),
          onHorizontalDragEnd: widget.onReorder == null ? null : (_) => _dragEnd(),
          onHorizontalDragCancel: widget.onReorder == null ? null : () => _dragEnd(),
          child: paint,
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
        color: const Color(0xE6000000),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.w(0.15)),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 12.5, color: Colors.white),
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
                      color: r.need != null ? const Color(0xFFFDA4AF) : const Color(0xFF6EE7B7),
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
