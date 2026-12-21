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
import 'state.dart';
import 'table_view.dart';

Future<Faces>? _faces;

/// The tile faces, rasterised once (frontend/public/tiles).
Future<Faces> loadFaces() => _faces ??= () async {
      final dir = App.resource('tiles');
      if (dir == null) throw StateError('找不到牌面图案（frontend/public/tiles）');
      return Faces.load(dir);
    }();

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
  });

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
  ui.Image? _feltImage;
  String? _feltUrl;
  double _calloutAt = -10;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    loadFaces().then((f) {
      if (!mounted) return;
      setState(() => _faces = f);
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
      final s = widget.state, o = old.state;
      // a new hand: deal it (tiles drop in one after another)
      final deal = s.dora.isEmpty || o.dora.isEmpty || s.dora.first != o.dora.first || s.kyoku != o.kyoku || s.honba != o.honba;
      _refresh(animate: widget.animate, deal: deal);
    }
    if (widget.decor.callout?.key != old.decor.callout?.key && widget.decor.callout != null) {
      _calloutAt = _now;
    }
    _dirty = true;
  }

  void _tick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;
    final moving = _sprites.values.any((s) => s.busy(_now) || (s.spawn && _now < s.t0 + s.delay + s.dur));
    final fading = widget.decor.callout != null && _now - _calloutAt < 1.7;
    if (_dirty || moving || fading) {
      _repaint.value++;
      _dirty = false;
    }
  }

  void _refresh({required bool animate, bool deal = false}) {
    final st = widget.state;
    final targets = compute(st, widget.openHands);
    _sprites.removeWhere((id, sp) => !targets.containsKey(id) || sp.name != st.tileName[id]);
    var wave = 0;
    targets.forEach((id, place) {
      final sp = _sprites[id];
      if (sp == null) {
        final n = Sprite(st.tileName[id]!, place, _now);
        if (animate) n.drop(_now, deal ? wave++ * 0.012 : 0);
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

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: C.rose)));
    final faces = _faces;
    if (faces == null) return const SizedBox.expand();
    final felt = FeltChoice.current();
    final d = widget.decor;
    return CustomPaint(
      size: Size.infinite,
      painter: TablePainter(
        st: () => widget.state,
        sprites: _sprites,
        faces: faces,
        now: () => _now,
        repaint: _repaint,
        calloutAt: _calloutAt,
        decor: TableDecor(notes: d.notes, dim: d.dim, callout: d.callout, felt: felt.colors, feltImage: _feltImage),
      ),
    );
  }
}
