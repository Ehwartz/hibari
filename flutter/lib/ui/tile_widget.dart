// A single tile as a widget (for pages, not the table): ivory face with the art, the
// ivory and orange layers showing below, a contact shadow. Same look as table_view.dart.
import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../table/tiles.dart';

class TileWidget extends StatelessWidget {
  const TileWidget(this.tile, {super.key, this.width = 40, this.back = false});
  final String tile;
  final double width;
  final bool back; // also for a hidden tile ('?')

  @override
  Widget build(BuildContext context) {
    final back = this.back || tile == '?';
    final h = width * 1.36;
    final d = width * 0.16;
    final r = BorderRadius.circular(width * 0.13);
    final path = back ? null : App.resource('tiles/${faceFile(tile)}.svg');
    return SizedBox(
      width: width,
      height: h + d,
      child: Stack(children: [
        Positioned(
          top: d,
          left: 0,
          right: 0,
          height: h,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFB9661C),
              borderRadius: r,
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(1, 3))],
            ),
          ),
        ),
        Positioned(
          top: d * 0.55,
          left: 0,
          right: 0,
          height: h,
          child: Container(decoration: BoxDecoration(color: const Color(0xFFE2D3AD), borderRadius: r)),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: h,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: back
                    ? const [Color(0xFFEBA155), Color(0xFFC8711F)]
                    : const [Color(0xFFFFFDF7), Color(0xFFFBF6EA), Color(0xFFEEE4CC)],
              ),
              border: const Border(top: BorderSide(color: Color(0x66FFFFFF))),
            ),
            child: path == null
                ? null
                : Center(child: SvgPicture.file(File(path), width: width * 0.98, height: width * 0.98 * 4 / 3)),
          ),
        ),
      ]),
    );
  }
}
