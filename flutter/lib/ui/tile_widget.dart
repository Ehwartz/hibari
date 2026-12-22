// A single tile as a widget (for pages, not the table): the table's tile (tile_paint.dart).
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../app/skin.dart';
import '../table/tile_paint.dart';
import '../table/tiles.dart';

class TileWidget extends StatefulWidget {
  const TileWidget(this.tile, {super.key, this.width = 40, this.back = false});
  final String tile;
  final double width;
  final bool back; // also for a hidden tile ('?')

  @override
  State<TileWidget> createState() => _TileWidgetState();
}

/// The art as vector pictures, loaded once per tile.
final _pictures = <String, Future<PictureInfo>>{};
final _loaded = <String, PictureInfo>{};

class _TileWidgetState extends State<TileWidget> {
  bool get _back => widget.back || widget.tile == '?';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TileWidget old) {
    super.didUpdateWidget(old);
    if (old.tile != widget.tile || old.back != widget.back) _load();
  }

  void _load() {
    if (_back) return;
    final f = faceFile(widget.tile);
    if (_loaded.containsKey(f)) return;
    (_pictures[f] ??= vg.loadPicture(SvgAssetLoader('assets/tiles/$f.svg'), null)).then((p) {
      _loaded[f] = p;
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(widget.width, widget.width * 1.52),
        painter: _Painter(widget.width, _back, _back ? null : _loaded[faceFile(widget.tile)]),
      );
}

class _Painter extends CustomPainter {
  _Painter(this.width, this.back, this.art);
  final double width;
  final bool back;
  final PictureInfo? art;
  final skin = Skin.now;

  @override
  void paint(Canvas c, Size size) => paintTile(
        c,
        at: Offset(width / 2, width * 0.84),
        size: Size(width, width * 1.36),
        angle: 0,
        d: width * 0.16,
        above: true,
        u: width,
        back: back,
        art: art == null
            ? null
            : (c, r) {
                c.save();
                c.translate(r.left, r.top);
                c.scale(r.width / art!.size.width, r.height / art!.size.height);
                c.drawPicture(art!.picture);
                c.restore();
              },
      );

  @override
  bool shouldRepaint(_Painter old) => old.skin != skin || old.width != width || old.back != back || old.art != art;
}
