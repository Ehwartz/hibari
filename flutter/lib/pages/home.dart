// Start page: a hero on the cloth with quick start, headline numbers, recent form,
// recent games (Home.tsx).
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/skin.dart';
import '../app/theme.dart';
import '../ui/shell.dart';
import '../ui/tile_widget.dart';
import '../ui/widgets.dart';

/// Start a game: the table is not in this app yet, so it opens in the web UI.
Future<void> startGame(BuildContext context, String length) async {
  final id = await App.api.createGame(length: length);
  App.go('/play/$id');
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<GameMeta>? _games;
  Map<String, num?>? _stat;
  String? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    App.api.logs().then((r) => setState(() => _games = r.games.where((g) => g.finished).toList())).catchError((Object e) {
      setState(() => _games = []);
    });
    App.api.stats().then((s) => setState(() => _stat = s)).catchError((Object e) {});
  }

  Future<void> _start(String length) async {
    setState(() {
      _busy = length;
      _error = null;
    });
    try {
      await startGame(context, length);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = _games?.where((g) => g.autoplay != 'full').toList();
    final form = (mine ?? const <GameMeta>[]).take(20).toList().reversed.toList();
    return Shell(title: '', children: [
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: ErrorBox(_error!)),
      _hero(),
      const SizedBox(height: 20),
      Row(children: [
        for (final (i, h) in [
          (Icons.bar_chart, '已完成对局', _stat?['game'] != null ? '${_stat!['game']}' : '0'),
          (Icons.military_tech_outlined, '平均顺位', _stat?['avg_rank'] != null ? _stat!['avg_rank']!.toStringAsFixed(2) : '—'),
          (Icons.emoji_events_outlined, '和了率', pct(_stat?['agari_rate'])),
          (Icons.shield_outlined, '放铳率', pct(_stat?['houjuu_rate'])),
        ].indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(child: _Headline(icon: h.$1, label: h.$2, value: h.$3)),
        ],
      ]),
      if (form.isNotEmpty) ...[
        const SizedBox(height: 20),
        HCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              const Text('近期顺位', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Text('最近 ${form.length} 局，左旧右新', style: TextStyle(fontSize: 12, color: C.w(0.45))),
              const Spacer(),
              LinkText('详细数据 →', onTap: () => App.go('/stats')),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final g in form)
                Tooltip(
                  message: '${formatDate(g.startedAt)} · ${g.rank} 位 · ${g.myScore} 点',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(onTap: () => App.go('/replay/${g.id}'), child: RankBadge(g.rank)),
                  ),
                ),
            ]),
          ]),
        ),
      ],
      const SizedBox(height: 20),
      HCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(children: [
              const Text('最近对局', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const Spacer(),
              LinkText('全部牌谱 →', onTap: () => App.go('/logs')),
            ]),
          ),
          if (_games == null)
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: Text('读取中…', style: TextStyle(color: C.w(0.45))))
          else if (_games!.isEmpty)
            const _Empty()
          else
            for (final g in _games!.take(6)) _GameRow(g),
          const SizedBox(height: 4),
        ]),
      ),
    ]);
  }

  Widget _hero() => ValueListenableBuilder<Settings?>(
        valueListenable: App.settings,
        builder: (context, s, _) {
          final name = s?.playerName;
          final greet = name == null ? '欢迎' : '${(_games?.isNotEmpty ?? false) ? '欢迎回来' : '欢迎'}，$name';
          return Container(
            height: 216,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: C.w(0.1)),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: Skin.now.hero),
            ),
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _HeroPainter(Skin.now))),
              Positioned(
                left: 32,
                top: 28,
                right: 300,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('雲雀 · AI 麻雀训练场', style: TextStyle(fontSize: 13, letterSpacing: 2.6, color: C.emerald300.withValues(alpha: 0.7))),
                  const SizedBox(height: 6),
                  Text(greet, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 1)),
                  const SizedBox(height: 6),
                  Text('和三家 AI 对局；每局自动保存牌谱，随时回放、让 AI 复盘你的每一个决策。', style: TextStyle(fontSize: 14, height: 1.6, color: C.w(0.65))),
                  const SizedBox(height: 18),
                  Row(children: [
                    PrimaryButton(
                      label: _busy == 'hanchan' ? '准备中…' : '开始半庄',
                      icon: Icons.play_arrow_rounded,
                      big: true,
                      onPressed: _busy == null ? () => _start('hanchan') : null,
                    ),
                    const SizedBox(width: 12),
                    SoftButton(label: _busy == 'tonpuu' ? '准备中…' : '东风战', big: true, onPressed: _busy == null ? () => _start('tonpuu') : null),
                  ]),
                ]),
              ),
              // a few tiles on the cloth; one-bamboo carries the bird, like the logo
              Positioned(
                right: 40,
                top: 25,
                width: 230,
                height: 150,
                child: Stack(children: [
                  for (final (t, x, y, r) in const [('1s', 108.0, 8.0, 6.0), ('5mr', 54.0, 24.0, -4.0), ('C', 158.0, 40.0, 14.0), ('7p', 6.0, 52.0, -14.0)])
                    Positioned(left: x, top: y, child: Transform.rotate(angle: r * math.pi / 180, child: TileWidget(t, width: 52))),
                ]),
              ),
            ]),
          );
        },
      );
}

/// The hero's picture: a light in the upper right, the skin's motif, the skylark behind the tiles.
class _HeroPainter extends CustomPainter {
  const _HeroPainter(this.skin);
  final Skin skin;
  @override
  void paint(Canvas c, Size size) {
    final r = Offset.zero & size;
    c.drawRect(r, Paint()..shader = RadialGradient(center: const Alignment(0.72, -0.5), radius: 1.6, colors: [skin.second.withValues(alpha: 0.42), skin.accent.withValues(alpha: 0.16), const Color(0x00FFFFFF)], stops: const [0, 0.45, 1]).createShader(r));
    c.save();
    c.clipRect(r);
    paintMotif(c, r, skin.motif, Colors.white, skin.light ? 0.6 : 0.1, 50, seed: 5);
    c.translate(size.width - 330, size.height * 0.52);
    c.scale(210);
    c.drawPath(larkPath, Paint()..color = Color.fromRGBO(255, 255, 255, skin.light ? 0.5 : 0.09));
    c.restore();
  }

  @override
  bool shouldRepaint(_HeroPainter old) => old.skin != skin;
}

class _Headline extends StatelessWidget {
  const _Headline({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) => HCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 16, color: C.emerald300.withValues(alpha: 0.8)),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 13, color: C.w(0.55))),
          ]),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, fontFeatures: tabular)),
        ]),
      );
}

class _GameRow extends StatefulWidget {
  const _GameRow(this.g);
  final GameMeta g;
  @override
  State<_GameRow> createState() => _GameRowState();
}

class _GameRowState extends State<_GameRow> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final up = g.point >= 0;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        decoration: BoxDecoration(color: _hover ? C.w(0.04) : null, border: Border(top: BorderSide(color: C.w(0.05)))),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Row(children: [
          RankBadge(g.rank),
          const SizedBox(width: 14),
          SizedBox(width: 130, child: Text(formatDate(g.startedAt), style: TextStyle(fontSize: 13, color: C.w(0.75), fontFeatures: tabular))),
          Tag(g.length == 'tonpuu' ? '东风' : '半庄'),
          if (g.autoplay == 'full') ...[const SizedBox(width: 6), Tag('代打', color: const Color(0x1A38BDF8), textColor: C.sky.withValues(alpha: 0.8))],
          const Spacer(),
          SizedBox(width: 70, child: Text('${g.myScore}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, fontFeatures: tabular))),
          SizedBox(
            width: 70,
            child: Text('${up ? '+' : ''}${g.point.toStringAsFixed(1)}',
                textAlign: TextAlign.right, style: TextStyle(fontSize: 14, color: up ? C.emerald300 : C.rose, fontFeatures: tabular)),
          ),
          SizedBox(
            width: 90,
            child: Tooltip(
              message: '与 AI 的一致率（已复盘的对局）',
              child: Text(g.review?.rate != null ? '一致 ${(g.review!.rate! * 100).toStringAsFixed(0)}%' : '',
                  textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: C.w(0.5), fontFeatures: tabular)),
            ),
          ),
          const SizedBox(width: 16),
          SoftButton(label: '回放', icon: Icons.article_outlined, onPressed: () => App.go('/replay/${g.id}')),
        ]),
      ),
    );
  }
}

/// No games yet: a quiet picture and what to do next.
class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Center(
          child: Column(children: [
            const Logo(height: 64, opacity: 0.6),
            const SizedBox(height: 12),
            Text('还没有对局记录', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.w(0.8))),
            const SizedBox(height: 4),
            Text('打完的对局会出现在这里，可以回放，也可以让 AI 复盘。', style: TextStyle(fontSize: 13, color: C.w(0.5))),
            const SizedBox(height: 12),
            Text('点上方「开始半庄」打第一局', style: TextStyle(fontSize: 12, color: C.w(0.4))),
          ]),
        ),
      );
}
