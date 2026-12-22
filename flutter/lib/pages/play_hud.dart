// The game screen's parts around the table: a card per player (avatar and name; dealer,
// riichi, whose turn), the dora panel, the call buttons, the call / riichi / win banner,
// and where they all go (FrontHud). Used by the game and the replay.

import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/skin.dart';
import '../app/theme.dart';
import '../table/layout.dart';
import '../table/state.dart';
import '../table/table_view.dart' show Callout, TableDecor, tableGeometry, feltHalfWidth, font, fontFallback;
import '../ui/tile_widget.dart';
import '../ui/widgets.dart';
import 'ink_shapes.dart';

/// The avatar asset of a seat's player ('human' -> avatar_player, 'ai1' -> avatar_ai1 …).
String avatarAsset(String player) => player == 'human' ? 'avatar_player' : 'avatar_$player';

// -- call buttons: colours and grouping -------------------------------------------------------

const toneWin = [Color(0xFFFB7185), Color(0xFFE11D48), Color(0xFF9F1239)];
const toneRiichi = [Color(0xFFFCD34D), Color(0xFFF59E0B), Color(0xFFC2410C)];
const toneChi = [Color(0xFF6EE0B4), Color(0xFF23B384), Color(0xFF0E7F5C)];
const tonePon = [Color(0xFF7CC4FF), Color(0xFF3B8EF0), Color(0xFF1F5FC4)];
const toneKan = [Color(0xFFC9A6FF), Color(0xFF9163EE), Color(0xFF643BC0)];
const tonePass = [Color(0xFF94A3B8), Color(0xFF475569), Color(0xFF1E293B)];

typedef CallGroup = ({String key, String label, List<Color> tone, List<Map<String, dynamic>> options});

List<CallGroup> callGroups(List<Map<String, dynamic>> acts) {
  final out = <CallGroup>[];
  void add(String key, String label, List<Color> tone, bool Function(Map<String, dynamic>) pred) {
    final o = acts.where(pred).toList();
    if (o.isNotEmpty) out.add((key: key, label: label, tone: tone, options: o));
  }

  add('hora', acts.any((a) => a['type'] == 'hora' && a['actor'] == a['target']) ? '自摸' : '荣和', toneWin, (a) => a['type'] == 'hora');
  add('reach', '立直', toneRiichi, (a) => a['type'] == 'reach');
  add('kan', '杠', toneKan, (a) => const {'daiminkan', 'ankan', 'kakan'}.contains(a['type']));
  add('pon', '碰', tonePon, (a) => a['type'] == 'pon');
  add('chi', '吃', toneChi, (a) => a['type'] == 'chi');
  add('ryukyoku', '九种九牌', tonePass, (a) => a['type'] == 'ryukyoku');
  add('none', '跳过', tonePass, (a) => a['type'] == 'none');
  add('cancel', '取消', tonePass, (a) => a['type'] == 'cancel');
  return out;
}

List<String> callTiles(Map<String, dynamic> a) => switch (a['type']) {
  'chi' || 'pon' || 'daiminkan' || 'ankan' => [for (final t in a['consumed']) '$t'],
  'kakan' => ['${a['pai']}'],
  _ => const [],
};

// -- call / riichi / win effect -----------------------------------------------------------

/// Stretches a radial gradient to the whole box, so it fades out at every side.
class _Wide extends GradientTransform {
  const _Wide();
  @override
  Matrix4 transform(Rect b, {TextDirection? textDirection}) {
    final side = b.shortestSide;
    return Matrix4.translationValues(b.center.dx, b.center.dy, 0)
      ..multiply(Matrix4.diagonal3Values(b.width / side, b.height / side, 1))
      ..multiply(Matrix4.translationValues(-b.center.dx, -b.center.dy, 0));
  }
}

/// Where a seat's effect goes: between its river and its hand, in widget pixels.
Offset fxPoint(Size size, int rel, [TableDecor decor = const TableDecor()]) {
  final g = tableGeometry(size, decor);
  return g.origin + toTable(rel, Offset(0, rel == 0 ? 6.6 : 7.6)) * g.px;
}

/// The effect for one call: `text` (碰 吃 杠 立直 荣和 自摸) at `at`, 1.7 s; `freeze` (0–1)
/// holds one moment (previews).
class CallFx extends StatefulWidget {
  const CallFx({super.key, required this.text, required this.at, required this.name, this.freeze, this.onDone});
  final String text, name;
  final Offset at;
  final double? freeze;
  final VoidCallback? onDone; // played to the end
  @override
  State<CallFx> createState() => _CallFxState();
}

class _CallFxState extends State<CallFx> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void initState() {
    super.initState();
    if (widget.freeze != null) {
      _c.value = widget.freeze!;
    } else {
      _c.forward().whenComplete(() {
        if (mounted) widget.onDone?.call();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _strong => const {'立直', '荣和', '自摸'}.contains(widget.text);

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final fade = t < 0.8 ? 1.0 : 1 - (t - 0.8) / 0.2;
        return Opacity(
          opacity: fade.clamp(0, 1),
          child: _banner(t),
        );
      },
    ),
  );

  List<Color> get _gold => const [Color(0xFFFFF7D6), Color(0xFFFCD34D), Color(0xFFF59E0B)];
  List<Color> get _cyan => const [Color(0xFFF0FDFF), Color(0xFF7DD3FC), Color(0xFF0EA5E9)];
  List<Color> get _win => const [Color(0xFFFFF1F2), Color(0xFFFDA4AF), Color(0xFFE11D48)];
  List<Color> get _colors => widget.text == '立直' ? _gold : (_strong ? _win : _cyan);

  Widget _bigText(double size, {List<Color>? colors, double stroke = 0}) {
    final cs = colors ?? _colors;
    final style = TextStyle(
      fontFamily: font,
      fontFamilyFallback: fontFallback,
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: size * 0.08,
      height: 1,
    );
    return Stack(
      children: [
        if (stroke > 0)
          Text(
            widget.text,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = stroke
                ..strokeJoin = StrokeJoin.round
                ..color = const Color(0xE6140C00),
            ),
          ),
        ShaderMask(
          shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cs).createShader(r),
          child: Text(
            widget.text,
            style: style.copyWith(
              color: Colors.white,
              shadows: [Shadow(color: cs.last.withValues(alpha: 0.9), blurRadius: 24)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _centered(double w, double h, Widget child) =>
      Positioned(left: widget.at.dx - w / 2, top: widget.at.dy - h / 2, width: w, height: h, child: child);

  // a big glowing character, a shock ring and rays
  Widget _banner(double t) {
    final inT = Curves.easeOutCubic.transform((t / 0.16).clamp(0.0, 1.0));
    final cs = _colors;
    return Stack(
      children: [
        _centered(
          760,
          200,
          Transform.translate(
            offset: Offset((1 - inT) * -420, 0),
            child: Transform.rotate(
              angle: -0.07,
              child: Center(
                child: Container(
                  width: 680,
                  height: 128,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        cs.last.withValues(alpha: 0),
                        cs.last.withValues(alpha: 0.92),
                        cs[1].withValues(alpha: 0.92),
                        cs.last.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.18, 0.82, 1],
                    ),
                    border: Border.symmetric(horizontal: BorderSide(color: cs.first.withValues(alpha: 0.9), width: 3)),
                    boxShadow: [BoxShadow(color: cs.last.withValues(alpha: 0.5), blurRadius: 30)],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      const SizedBox(width: 22),
                      _bigText(92, colors: const [Colors.white, Color(0xFFFFFBEB), Color(0xFFFFFFFF)], stroke: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// -- old-style seat card and the dora panel -------------------------------------------------

/// A player beside their hand: the avatar in a frame (gold and glowing on their turn), the
/// name on a dark strip under it, 庄 and 立直 as tags on the avatar's corners.
class SeatCard extends StatelessWidget {
  const SeatCard({super.key, required this.st, required this.seat, this.size = 78});
  final TableState st;
  final int seat;
  final double size;

  static Widget _tag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(5),
          boxShadow: [BoxShadow(color: C.shadow(0.4), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: fg, height: 1.3)),
      );

  @override
  Widget build(BuildContext context) {
    final s = st;
    final me = seat == s.human;
    final turn = seat == s.turn;
    final name = s.names[seat].isEmpty ? (me ? '你' : 'AI') : s.names[seat];
    final url = App.avatarUrl(App.settings.value, avatarAsset(s.players[seat]));
    const gold = Color(0xFFFBBF24);
    return SizedBox(
      width: size + 40,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(clipBehavior: Clip.none, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.18 + 3),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: turn ? const [Color(0xFFFDE68A), gold, Color(0xFFB45309)] : const [Color(0xFFE7E5E4), Color(0xFF8A8580), Color(0xFF57534E)],
              ),
              boxShadow: [
                BoxShadow(color: C.shadow(0.5), blurRadius: 10, offset: const Offset(0, 4)),
                if (turn) BoxShadow(color: gold.withValues(alpha: 0.6), blurRadius: 18, spreadRadius: 1),
              ],
            ),
            child: Avatar(url: url, name: name, size: size),
          ),
          if (seat == s.oya) Positioned(left: -7, top: -7, child: _tag('庄', const Color(0xFFE11D48), Colors.white)),
          if (s.seats[seat].stick) Positioned(right: -8, top: -7, child: _tag('立直', const Color(0xFFF59E0B), Colors.black)),
        ]),
        const SizedBox(height: 4),
        Container(
          constraints: BoxConstraints(minWidth: size + 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: const BoxDecoration(
            // a soft shade under the name: no edges
            gradient: RadialGradient(radius: 0.5, transform: _Wide(), colors: [Color(0x66000000), Color(0x40000000), Color(0x00000000)], stops: [0, 0.5, 1]),
          ),
          child: Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: me && !Skin.now.light ? C.emerald300 : const Color(0xF0FFFFFF),
              shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4)],
            ),
          ),
        ),
      ]),
    );
  }
}

/// 宝牌指示牌: the indicators face up, the rest of the five face down.
class DoraPanel extends StatelessWidget {
  const DoraPanel({super.key, required this.st, this.tile = 34});
  final TableState st;
  final double tile;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        decoration: glassPanel(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('宝牌指示牌', style: TextStyle(fontSize: 13, color: C.w(0.65))),
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 5; i++)
              Padding(
                padding: const EdgeInsets.only(right: 3),
                child: TileWidget(i < st.dora.length ? st.tileName[st.dora[i]]! : '?', width: tile),
              ),
          ]),
        ]),
      );
}


// -- call buttons -------------------------------------------------------------------------

/// The call buttons in a row (options of one kind open a picker above): 和 / 立直 / 杠 / 碰 /
/// 吃 in their colours, 跳过 plain. Sized to sit just above your hand.
class CallButtons extends StatefulWidget {
  const CallButtons({super.key, required this.actions, required this.onAction, required this.scale, required this.room});
  final double scale;
  final double room; // the row's width; more than that shrinks
  final List<Map<String, dynamic>> actions;
  final void Function(Map<String, dynamic>) onAction;
  @override
  State<CallButtons> createState() => _CallButtonsState();
}

class _CallButtonsState extends State<CallButtons> {
  String? _open;
  double _openX = 0; // where the button with the open picker starts
  final _row = GlobalKey();

  void _toggle(String key, BuildContext button) {
    final row = _row.currentContext!.findRenderObject() as RenderBox;
    setState(() {
      _openX = (button.findRenderObject() as RenderBox).localToGlobal(Offset.zero, ancestor: row).dx;
      _open = _open == key ? null : key;
    });
  }

  @override
  void didUpdateWidget(CallButtons old) {
    super.didUpdateWidget(old);
    if (!identical(old.actions, widget.actions)) _open = null;
  }

  @override
  Widget build(BuildContext context) {
    final groups = callGroups(widget.actions);
    final open = groups.where((g) => g.key == _open && g.options.length > 1).firstOrNull;
    final k = widget.scale, room = widget.room;
    Widget button(CallGroup g) => Builder(
          builder: (context) => CallButton(
            scale: k,
            label: g.label,
            tone: g.tone,
            tiles: g.options.length == 1 ? callTiles(g.options.first) : const [],
            more: g.options.length > 1,
            onTap: () => g.options.length > 1 ? _toggle(g.key, context) : widget.onAction(g.options.first),
          ),
        );
    return SizedBox(
      key: _row,
      width: room,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // the picker right above its button, moved left only if it would run off the cloth
        if (open != null)
          Row(children: [
            Flexible(child: SizedBox(width: _openX)),
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: C.panel.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: open.tone[0].withValues(alpha: 0.45)),
            boxShadow: [BoxShadow(color: C.shadow(0.5), blurRadius: 14, offset: const Offset(0, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final a in open.options)
              _Pressable(
                onTap: () => widget.onAction(a),
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: hover ? C.w(0.12) : null, borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    for (final t in callTiles(a)) Padding(padding: const EdgeInsets.only(right: 2), child: TileWidget(t, width: 30)),
                  ]),
                ),
              ),
          ]),
        ),
          ]),
        SizedBox(
          height: 56 * k,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final (i, g) in groups.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 12 * k), child: button(g)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Hover and press state for a child built from it.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.onTap, required this.builder});
  final VoidCallback onTap;
  final Widget Function(bool hover) builder;
  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _hover = false, _down = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = _down = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _down ? 0.96 : 1,
            duration: const Duration(milliseconds: 80),
            child: widget.builder(_hover),
          ),
        ),
      );
}

/// One call button: large brushed characters over ink in the call's colour, each call its own
/// stroke ([InkShape]); hover lifts it and deepens the ink. 跳过 is smaller and has no colour.
class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.label, required this.tone, required this.onTap, this.tiles = const [], this.more = false, this.scale = 1});
  final double scale;
  final String label;
  final List<Color> tone;
  final VoidCallback onTap;
  final List<String> tiles;
  final bool more;

  @override
  Widget build(BuildContext context) {
    final plain = identical(tone, tonePass);
    final light = plain ? const Color(0xFFE2E8F0) : tone[0];
    return _Pressable(
      onTap: onTap,
      builder: (over) => _face(over, plain, light),
    );
  }

  Widget _face(bool hover, bool plain, Color light) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
        child: CustomPaint(
          painter: InkShape(label, tone, hover, scale),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20 * scale, 4 * scale, (tiles.isEmpty ? 20 : 6) * scale, 6 * scale),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _brush(label, (plain ? 31 : 42) * scale, light, tone[2], hover),
              if (tiles.isNotEmpty) SizedBox(width: 8 * scale),
              for (final t in tiles) Padding(padding: const EdgeInsets.only(right: 1), child: TileWidget(t, width: 22 * scale)),
              if (more) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.expand_less, size: 18 * scale, color: light)),
            ]),
          ),
        ),
      );

  static Widget _brush(String text, double size, Color light, Color deep, bool hover) {
    TextStyle style({Color? color, Paint? paint}) =>
        TextStyle(fontFamily: 'Calls', fontFamilyFallback: fontFallback, fontSize: size, height: 1.1, letterSpacing: size / 42, color: color, foreground: paint);
    return Stack(children: [
      Text(
        text,
        style: style(
          paint: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size * 0.16
            ..strokeJoin = StrokeJoin.round
            ..color = Color.lerp(deep, Colors.black, 0.45)!,
        ),
      ),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color.lerp(light, Colors.white, hover ? 0.5 : 0.25)!, light],
          stops: const [0.15, 0.55, 0.95],
        ).createShader(r),
        child: Text(text, style: style(color: Colors.white)),
      ),
    ]);
  }
}

// -- the game screen's layout around the table ---------------------------------------------

/// The table decor of the game screen: the cloth across the window, the dora indicators in
/// a panel, your hand and melds as the front row.
const gameDecor = TableDecor(wideFelt: true, doraPanel: true, front: true);

/// Where things go around the table on the game screen (with [gameDecor]): the cards beside
/// each player's hand, the dora panel top left, the AI panel on the right, the call buttons
/// above the right half of your hand, the call effects between each river and hand.
class FrontHud {
  FrontHud(this.size, [this.decor = gameDecor]) : g = tableGeometry(size, decor);
  final Size size;
  final TableDecor decor;
  final ({double px, Offset origin}) g;

  double x(double u) => g.origin.dx + u * g.px;
  double y(double u) => g.origin.dy + u * g.px;
  double get _halfW => feltHalfWidth(size, decor);
  double get left => x(-_halfW) + 18;
  double get right => size.width - (x(_halfW) - 18); // for Positioned.right
  double get top => y(-feltHalf) + 16;
  double get handTop => y(frontBottom - (h + sideDepth(Look.own)) * ownBig);

  static const _cardH = 88.0; // a 56 px avatar with its name

  /// The four players' cards.
  List<Widget> seats(TableState st) {
    int at(int rel) => (st.human + rel) % 4;
    return [
      // you: left of your hand, bottoms in line
      Positioned(right: size.width - x(handLeft - 0.6), bottom: size.height - y(frontBottom), child: SeatCard(st: st, seat: at(0), size: 64)),
      // across: right beside where their hand starts, its top in line with the cloth's top
      Positioned(left: x(-handStart(st.seats[at(2)]) + 0.5), top: y(-feltHalf) + 8, child: SeatCard(st: st, seat: at(2), size: 56)),
      // left and right: behind their hands, level with their middles
      Positioned(right: size.width - x(-handZ - 0.9), top: y(sideShift) - _cardH / 2, child: SeatCard(st: st, seat: at(3), size: 56)),
      Positioned(left: x(handZ + 0.9), top: y(sideShift) - _cardH / 2, child: SeatCard(st: st, seat: at(1), size: 56)),
    ];
  }

  /// The top left column (the dora panel and whatever follows).
  Widget topLeft(List<Widget> children) => Positioned(
        left: left,
        top: top,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 12), child: c),
        ]),
      );

  /// The AI panel: right, from the middle down.
  Widget hint(Widget child) => Positioned(right: right, top: g.origin.dy - 40, child: child);

  /// The free strip between your river (three rows at most) and your hand.
  double get _strip => handTop - y(riverZ + 3 * (h + gap) + sideDepth(Look.up) + 0.1);

  /// The size of the call buttons: their ink is about 76 px high at 1, and stays inside the strip.
  double get callScale => (_strip / 90).clamp(0.8, 1.35);

  double get _callLeft => x(handZ + 1.0) + 8 * callScale;

  /// The width they have: from the right player's row to the cloth's edge.
  double get callRoom => size.width - right - _callLeft;

  /// The call buttons, all together: right of the right player's row (it reaches into the
  /// strip), in the middle of the strip.
  Widget buttons(Widget child) => Positioned(left: _callLeft, bottom: size.height - handTop + (_strip - 56 * callScale) / 2, child: child);

  /// A call / riichi / win effect of `seat`. The key is on the Stack's own child: without it,
  /// a sibling before it coming or going (call buttons, a hint) rebuilds it and it plays again.
  Widget fx(TableState st, Callout c, {VoidCallback? onDone}) => Positioned.fill(
        key: ValueKey(('fx', c.key)),
        child: Stack(children: [
          CallFx(
            text: c.text,
            onDone: onDone,
            name: st.names[c.seat],
            at: fxPoint(size, (c.seat - st.human + 4) % 4, decor),
                      ),
        ]),
      );
}
