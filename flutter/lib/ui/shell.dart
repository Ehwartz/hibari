// Page frame for the non-table screens: sidebar + scrolling content on the chosen
// background (Shell.tsx).
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/skin.dart';
import '../app/theme.dart';
import 'widgets.dart';

class NavItem {
  const NavItem(this.path, this.label, this.icon);
  final String path, label;
  final IconData icon;
}

const nav = [
  NavItem('/', '主页', Icons.home_outlined),
  NavItem('/new', '对局', Icons.sports_esports_outlined),
  NavItem('/logs', '牌谱', Icons.article_outlined),
  NavItem('/drill', '练习', Icons.track_changes),
  NavItem('/stats', '数据', Icons.bar_chart),
  NavItem('/settings', '设置', Icons.settings_outlined),
  NavItem('/user', '用户', Icons.person_outline),
];

bool _current(String route, String path) => path == '/' ? route == '/' : route.startsWith(path);

/// The page background: the chosen preset colour, or the uploaded image under a dark veil.
class PageBackground extends StatelessWidget {
  const PageBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Settings?>(
        valueListenable: App.settings,
        builder: (context, s, _) {
          final img = s?.background == 'custom' ? App.assetUrl(s, 'background') : null;
          final preset = s?.background ?? 'theme';
          if (img == null && !backgrounds.containsKey(preset)) {
            return Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: CustomPaint(painter: BackdropPainter(Skin.now))),
              child,
            ]);
          }
          final color = backgroundColor(preset);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              image: img == null
                  ? null
                  : DecorationImage(image: NetworkImage(img), fit: BoxFit.cover, colorFilter: ColorFilter.mode(C.b(0.55), Skin.now.light ? BlendMode.srcOver : BlendMode.darken)),
            ),
            child: child,
          );
        },
      );
}

class Shell extends StatelessWidget {
  const Shell({super.key, required this.title, required this.children, this.actions, this.maxWidth = 1100, this.overlay});
  final String title;
  final List<Widget> children;
  final Widget? actions;
  final double maxWidth;
  final Widget? overlay; // fixed on top of the scrolling content (e.g. a save panel)

  @override
  Widget build(BuildContext context) => PageBackground(
        child: Row(children: [
          const Sidebar(),
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: _Scroll(
                  builder: (c) => SingleChildScrollView(
                    controller: c,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (title.isNotEmpty || actions != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Row(children: [
                                Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
                                const Spacer(),
                                ?actions,
                              ]),
                            ),
                          ...children,
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              ?overlay,
            ]),
          ),
        ]),
      );
}

/// The page scroll, with a controller that lives as long as the page.
class _Scroll extends StatefulWidget {
  const _Scroll({required this.builder});
  final Widget Function(ScrollController) builder;
  @override
  State<_Scroll> createState() => _ScrollState();
}

class _ScrollState extends State<_Scroll> {
  final _c = ScrollController();

  @override
  void initState() {
    super.initState();
    // screenshots of lower parts (--scroll): once the page has its content
    if (App.initialScroll > 0) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (_c.hasClients) _c.jumpTo(App.initialScroll.clamp(0, _c.position.maxScrollExtent));
      });
    }
  }
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(controller: _c, child: widget.builder(_c));
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 210,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: C.w(0.07))),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.b(0.55), C.b(0.4)]),
        ),
        child: ValueListenableBuilder<String>(
          valueListenable: App.route,
          builder: (context, route, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Brand(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(children: [for (final n in nav) _NavButton(item: n, on: _current(route, n.path))]),
            ),
            const Spacer(),
            const _Profile(),
          ]),
        ),
      );
}

class _Brand extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => App.go('/'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 12, 20),
            child: Row(children: [
              const Logo(height: 46),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  const Text('雲雀', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3.6)),
                  const SizedBox(width: 6),
                  Text('Hibari', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.emerald300, letterSpacing: 0.6)),
                ]),
                Text('AI 麻雀训练场', style: TextStyle(fontSize: 12, color: C.w(0.5), letterSpacing: 0.4)),
              ]),
            ]),
          ),
        ),
      );
}

class _NavButton extends StatefulWidget {
  const _NavButton({required this.item, required this.on});
  final NavItem item;
  final bool on;
  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () => App.go(widget.item.path),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: on
                  ? [C.emerald500.withValues(alpha: 0.34), C.emerald500.withValues(alpha: 0.06)]
                  : [C.w(_hover ? 0.07 : 0), C.w(_hover ? 0.03 : 0)]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(alignment: Alignment.centerLeft, children: [
              // the current page: a lit bar on the left edge
              if (on)
                Positioned(
                  left: 0,
                  top: 9,
                  bottom: 9,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: C.emerald,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [BoxShadow(color: C.emerald.withValues(alpha: 0.7), blurRadius: 8)],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Icon(widget.item.icon, size: 19, color: on ? C.emerald300 : C.w(0.45)),
                  const SizedBox(width: 12),
                  Text(widget.item.label,
                      style: TextStyle(
                          fontSize: 15, letterSpacing: 0.6, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on || _hover ? C.white : C.w(0.6))),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: C.w(0.1)))),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: ValueListenableBuilder<Settings?>(
          valueListenable: App.settings,
          builder: (context, s, _) => s == null
              ? Text('后端未连接', style: TextStyle(fontSize: 12, color: C.w(0.35)))
              : MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => App.go('/user'),
                    child: Row(children: [
                      Avatar(url: App.avatarUrl(s, 'avatar_player'), name: s.playerName, size: 36),
                      const SizedBox(width: 10),
                      Expanded(child: Text(s.playerName, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: C.w(0.85)))),
                    ]),
                  ),
                ),
        ),
      );
}
