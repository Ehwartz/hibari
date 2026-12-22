// The look of the whole app: page backdrop, surfaces, accents, buttons, table and tiles.
// `Skin.now` is read while building and painting; HibariApp sets it from the settings and
// rebuilds everything when it changes.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum Motif { petals, clouds, waves, hex }

class Skin {
  const Skin({
    required this.id,
    required this.name,
    this.light = false,
    required this.ink,
    required this.veil,
    required this.page,
    required this.glows,
    required this.motif,
    required this.accent,
    required this.accentSoft,
    required this.accentMid,
    required this.accentDeep,
    required this.onAccent,
    required this.second,
    required this.gold,
    required this.rose,
    required this.panel,
    required this.hero,
    required this.felt,
    required this.rim,
    required this.rimLine,
    required this.console,
    required this.back,
  });

  final String id, name;
  final bool light;
  final Color ink; // text and hairlines
  final Color veil; // the tint of panels over the page or the cloth
  final List<Color> page; // backdrop, top left to bottom right
  final List<Color> glows; // two soft lights in the backdrop's corners
  final Motif motif;
  final Color accent, accentSoft, accentMid, accentDeep, onAccent; // Soft: for text
  final Color second; // the counter colour (hero light, 吃)
  final Color gold, rose; // text on this skin: highlights, bad news
  final Color panel; // opaque: dialogs, menus
  final List<Color> hero;
  final (Color, Color) felt;
  final List<Color> rim;
  final Color rimLine;
  final List<Color> console;
  final (Color, Color) back; // the tiles' backs: lit, shaded

  static Skin now = sakura;
  static Skin byId(String? id) => all.firstWhere((s) => s.id == id, orElse: () => sakura);

  static const all = [sakura, sky, coral, onyx];

  static const sakura = Skin(
    id: 'sakura',
    name: '夜樱',
    ink: Color(0xFFFFFFFF),
    veil: Color(0xFF120C26),
    page: [Color(0xFF241C44), Color(0xFF17122E), Color(0xFF0F0C20)],
    glows: [Color(0x40FF7FB0), Color(0x4D6A6CFF)],
    motif: Motif.petals,
    accent: Color(0xFFFF9CC2),
    accentSoft: Color(0xFFFFBDD6),
    accentMid: Color(0xFFF673A6),
    accentDeep: Color(0xFFD64E87),
    onAccent: Color(0xFF3A0A20),
    second: Color(0xFF8E9BFF),
    gold: Color(0xFFFFD98F),
    rose: Color(0xFFFF9E9E),
    panel: Color(0xFF231B40),
    hero: [Color(0xFF6A4B9A), Color(0xFF3B2F73), Color(0xFF241C4A)],
    felt: (Color(0xFF514F9A), Color(0xFF26235A)),
    rim: [Color(0xFF4B3563), Color(0xFF2A1D40), Color(0xFF1D142E), Color(0xFF3B2A52)],
    rimLine: Color(0xFFE9B7C9),
    console: [Color(0xFF241D49), Color(0xFF130F2B)],
    back: (Color(0xFFF7A3C0), Color(0xFFCF5C88)),
  );

  static const sky = Skin(
    id: 'sky',
    name: '晴空',
    light: true,
    ink: Color(0xFF1B2F47),
    veil: Color(0xFFFFFFFF),
    page: [Color(0xFFD9ECFA), Color(0xFFEDF4F8), Color(0xFFFBF3E6)],
    glows: [Color(0x8096D2FF), Color(0x80FFD6A1)],
    motif: Motif.clouds,
    accent: Color(0xFF2A8FE0),
    accentSoft: Color(0xFF1569B3),
    accentMid: Color(0xFF3FA2F0),
    accentDeep: Color(0xFF1F7FD0),
    onAccent: Color(0xFFFFFFFF),
    second: Color(0xFFFF9A4D),
    gold: Color(0xFFB26A00),
    rose: Color(0xFFCB3350),
    panel: Color(0xFFFDFEFF),
    hero: [Color(0xFFFFFFFF), Color(0xFFCDE8FB), Color(0xFF9FD0F2)],
    felt: (Color(0xFF6DB7CB), Color(0xFF3A8AA6)),
    rim: [Color(0xFFF3E2C4), Color(0xFFDFC49A), Color(0xFFD0B184), Color(0xFFEBD5B0)],
    rimLine: Color(0xFFFFFFFF),
    console: [Color(0xFF2B4A68), Color(0xFF1A3049)],
    back: (Color(0xFF5DB2F0), Color(0xFF2472BD)),
  );

  static const coral = Skin(
    id: 'coral',
    name: '珊瑚海',
    ink: Color(0xFFFFFFFF),
    veil: Color(0xFF04161C),
    page: [Color(0xFF10333D), Color(0xFF0A232C), Color(0xFF07171E)],
    glows: [Color(0x4D27C3BE), Color(0x40FF8A66)],
    motif: Motif.waves,
    accent: Color(0xFFFF9A7A),
    accentSoft: Color(0xFFFFBCA5),
    accentMid: Color(0xFFFF7F5C),
    accentDeep: Color(0xFFE55F3E),
    onAccent: Color(0xFF3B0F03),
    second: Color(0xFF4FD8CF),
    gold: Color(0xFFFFDC8A),
    rose: Color(0xFFFFA3B1),
    panel: Color(0xFF0F2D37),
    hero: [Color(0xFF1F8C90), Color(0xFF13596A), Color(0xFF0B3543)],
    felt: (Color(0xFF23838A), Color(0xFF0D434F)),
    rim: [Color(0xFF3C4A52), Color(0xFF222D34), Color(0xFF172026), Color(0xFF303D45)],
    rimLine: Color(0xFFFFB297),
    console: [Color(0xFF113642), Color(0xFF081D25)],
    back: (Color(0xFFFFA181), Color(0xFFDB6242)),
  );

  static const onyx = Skin(
    id: 'onyx',
    name: '墨金',
    ink: Color(0xFFFFFFFF),
    veil: Color(0xFF08090C),
    page: [Color(0xFF23262E), Color(0xFF16181E), Color(0xFF0E0F13)],
    glows: [Color(0x26F0CF8A), Color(0x2E7D96C8)],
    motif: Motif.hex,
    accent: Color(0xFFEBCB8B),
    accentSoft: Color(0xFFF3DDB0),
    accentMid: Color(0xFFE3BC72),
    accentDeep: Color(0xFFC2954A),
    onAccent: Color(0xFF2B1D05),
    second: Color(0xFF8FB3E8),
    gold: Color(0xFFFFD98F),
    rose: Color(0xFFFF9E9E),
    panel: Color(0xFF1D2027),
    hero: [Color(0xFF4A5164), Color(0xFF2B303C), Color(0xFF1A1D25)],
    felt: (Color(0xFF47526A), Color(0xFF1E2432)),
    rim: [Color(0xFF34363C), Color(0xFF1B1C20), Color(0xFF111215), Color(0xFF292B30)],
    rimLine: Color(0xFFE3BC72),
    console: [Color(0xFF1F222A), Color(0xFF0F1115)],
    back: (Color(0xFF4A5063), Color(0xFF23262F)),
  );
}

// -- backdrop -------------------------------------------------------------------------------

/// The page backdrop: the skin's gradient, two soft lights and its motif, fading out.
class BackdropPainter extends CustomPainter {
  const BackdropPainter(this.skin);
  final Skin skin;

  @override
  void paint(Canvas c, Size size) {
    final r = Offset.zero & size;
    c.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: skin.page).createShader(r));
    for (final (i, a) in const [Alignment(0.75, -1.05), Alignment(-0.55, 1.15)].indexed) {
      final col = skin.glows[i];
      c.drawRect(r, Paint()..shader = RadialGradient(center: a, radius: 1.0, colors: [col, col.withValues(alpha: 0)]).createShader(r));
    }
    c.save();
    c.clipRect(r);
    paintMotif(c, r, skin.motif, skin.light ? const Color(0xFFFFFFFF) : skin.accentSoft, skin.light ? 0.55 : 0.055, 54, seed: 3);
    c.restore();
  }

  @override
  bool shouldRepaint(BackdropPainter old) => old.skin != skin;
}

/// One motif over `r`, `u` pixels per unit. Quiet: a texture, not a picture.
void paintMotif(Canvas c, Rect r, Motif m, Color color, double alpha, double u, {int seed = 1}) {
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, u * 0.022)
    ..color = color.withValues(alpha: alpha);
  switch (m) {
    case Motif.petals:
      final rnd = math.Random(seed);
      final n = (r.width * r.height / (u * u * 5)).round();
      for (var i = 0; i < n; i++) {
        final s = u * (0.12 + rnd.nextDouble() * 0.26);
        c.save();
        c.translate(r.left + rnd.nextDouble() * r.width, r.top + rnd.nextDouble() * r.height);
        c.rotate(rnd.nextDouble() * 2 * math.pi);
        final p = Path()
          ..moveTo(0, s)
          ..cubicTo(-s * 1.05, s * 0.25, -s * 0.75, -s * 0.85, -s * 0.18, -s)
          ..lineTo(0, -s * 0.72)
          ..lineTo(s * 0.18, -s)
          ..cubicTo(s * 0.75, -s * 0.85, s * 1.05, s * 0.25, 0, s)
          ..close();
        c.drawPath(p, Paint()..color = color.withValues(alpha: alpha * (0.6 + rnd.nextDouble())));
        c.restore();
      }
    case Motif.clouds:
      // drifting cloud bars: rounded strokes in staggered pairs
      final rnd = math.Random(seed);
      final n = (r.width * r.height / (u * u * 16)).round();
      for (var i = 0; i < n; i++) {
        final x = r.left + rnd.nextDouble() * r.width, y = r.top + rnd.nextDouble() * r.height;
        final len = u * (1.2 + rnd.nextDouble() * 1.8), th = u * 0.2;
        final a = alpha * (0.45 + rnd.nextDouble() * 0.55);
        for (final (dx, dy, k) in [(0.0, 0.0, 1.0), (0.5, -0.3, 0.6), (-0.35, 0.3, 0.55)]) {
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + dx * u, y + dy * u, len * k, th), Radius.circular(th)), Paint()..color = color.withValues(alpha: a));
        }
      }
    case Motif.waves:
      // seigaiha
      final rad = u * 0.75;
      var row = 0;
      for (var y = r.bottom + rad; y > r.top - rad; y -= rad * 0.5) {
        for (var x = r.left + (row.isOdd ? rad : 0); x < r.right + rad; x += 2 * rad) {
          c.save();
          c.clipRect(Rect.fromLTRB(x - rad, y - rad, x + rad, y));
          final clip = Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: rad));
          for (final (ox, oy) in [(-rad, rad * 0.5), (rad, rad * 0.5), (0.0, rad)]) {
            clip.addOval(Rect.fromCircle(center: Offset(x + ox, y + oy), radius: rad * 0.999));
          }
          for (final k in const [0.98, 0.7, 0.42]) {
            c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: rad * k), math.pi * (k > 0.9 ? 1.16 : 1.22), math.pi * (k > 0.9 ? 0.68 : 0.56), false, line);
          }
          c.restore();
        }
        row++;
      }
    case Motif.hex:
      // kikkō: a hexagon net
      final s = u * 0.62, dx = s * math.sqrt(3);
      var row = 0;
      for (var y = r.top - s; y < r.bottom + s; y += s * 1.5) {
        for (var x = r.left - (row.isOdd ? dx / 2 : 0); x < r.right + dx; x += dx) {
          final p = Path()
            ..moveTo(x - dx / 2, y + s / 2)
            ..lineTo(x - dx / 2, y - s / 2)
            ..lineTo(x, y - s)
            ..lineTo(x + dx / 2, y - s / 2);
          c.drawPath(p, line);
        }
        row++;
      }
  }
}

/// The skylark of the logo, centred on the origin, about one unit wide.
final Path larkPath = () {
  final p = Path()
    ..moveTo(46, 56)
    ..cubicTo(52, 40, 64, 28, 80, 22)
    ..cubicTo(74, 36, 66, 50, 54, 60)
    ..close()
    ..moveTo(72, 46)
    ..cubicTo(66, 42, 58, 44, 50, 52)
    ..cubicTo(42, 60, 34, 66, 26, 70)
    ..lineTo(13, 70)
    ..lineTo(21, 77)
    ..lineTo(14, 85)
    ..lineTo(28, 80)
    ..cubicTo(42, 77, 50, 74, 58, 68)
    ..cubicTo(66, 62, 72, 56, 72, 46)
    ..close()
    ..moveTo(52, 58)
    ..cubicTo(46, 44, 36, 34, 20, 30)
    ..cubicTo(28, 44, 36, 56, 48, 66)
    ..close();
  return p.transform((Matrix4.diagonal3Values(1 / 70, 1 / 70, 1)..multiply(Matrix4.translationValues(-47, -54, 0))).storage);
}();
