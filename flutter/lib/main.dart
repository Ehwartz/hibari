// Hibari desktop app: starts the Python backend, then shows the pages.
//
//   hibari.exe                       start the backend from the app folder
//   hibari.exe --backend <url>       use a backend that is already running
//   hibari.exe --page /settings      open on a page (with --shot: screenshot it)
//   hibari.exe --shot out.png        save a screenshot after loading, then exit
//   hibari.exe --skin sky            use this theme instead of the one in the settings
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/api.dart';
import 'app/app_state.dart';
import 'app/backend.dart';
import 'app/prefs.dart';
import 'app/skin.dart';
import 'app/theme.dart';
import 'pages/home.dart';
import 'pages/drill_page.dart';
import 'pages/logs_page.dart';
import 'pages/new_game_page.dart';
import 'pages/play_page.dart';
import 'pages/quiz_page.dart';
import 'pages/stats_page.dart';
import 'pages/replay_page.dart';
import 'pages/settings_page.dart';
import 'pages/user_page.dart';
import 'ui/widgets.dart';

Map<String, String> parseArgs(List<String> args) {
  final out = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--')) {
      final k = args[i].substring(2);
      out[k] = i + 1 < args.length && !args[i + 1].startsWith('--') ? args[++i] : '';
    }
  }
  return out;
}

void main(List<String> argv) {
  WidgetsFlutterBinding.ensureInitialized();
  final args = parseArgs(argv);
  if (args['skin'] != null) Skin.now = Skin.byId(args['skin']);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Ma Shan Zheng (马善政楷书)'], await rootBundle.loadString('assets/fonts/calls-OFL.txt'));
  });
  runApp(HibariApp(args: args));
}

class HibariApp extends StatefulWidget {
  const HibariApp({super.key, required this.args});
  final Map<String, String> args;
  @override
  State<HibariApp> createState() => _HibariAppState();
}

class _HibariAppState extends State<HibariApp> {
  String? _error;
  bool _ready = false;
  late final AppLifecycleListener _life;
  final _shotKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onExitRequested: _onExit);
    App.settings.addListener(_applySkin);
    _boot();
  }

  @override
  void dispose() {
    App.settings.removeListener(_applySkin);
    _life.dispose();
    super.dispose();
  }

  /// Switch to the theme in the settings. Colours are read from `Skin.now` everywhere, const
  /// widgets included, so every element rebuilds; pages keep their state.
  void _applySkin() {
    final next = Skin.byId(widget.args['skin'] ?? App.settings.value?.skin);
    if (next == Skin.now) return;
    setState(() => Skin.now = next);
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    context.visitChildElements(rebuild);
  }

  Future<ui.AppExitResponse> _onExit() async {
    if (_ready) await App.backend.stop();
    return ui.AppExitResponse.exit;
  }

  Future<void> _boot() async {
    setState(() => _error = null);
    try {
      final url = widget.args['backend'];
      App.backend = url != null && url.isNotEmpty ? await Backend.attach(url) : await Backend.start();
      App.api = Api(App.backend.base);
      Prefs.load();
      await App.reloadSettings();
      App.route.value = widget.args['page'] ?? '/';
      App.initialScroll = double.tryParse(widget.args['scroll'] ?? '') ?? 0;
      setState(() => _ready = true);
      final shot = widget.args['shot'];
      if (shot != null) unawaited(_screenshot(shot));
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  Future<void> _screenshot(String path) async {
    await Future.delayed(Duration(milliseconds: int.tryParse(widget.args['wait'] ?? '') ?? 2500));
    final b = _shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    await File(path).writeAsBytes(data!.buffer.asUint8List());
    await App.backend.stop();
    exit(0);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Hibari',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // the screenshot boundary wraps the navigator, so dialogs are in the picture
        builder: (context, child) => RepaintBoundary(key: _shotKey, child: child),
        home: Scaffold(
          body: _ready
              ? const PageRouter()
              : _Splash(error: _error, onRetry: _boot),
        ),
      );
}

/// Picks the page for App.route.
class PageRouter extends StatelessWidget {
  const PageRouter({super.key});

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.f5): () => App.reloadSettings()},
        child: ValueListenableBuilder<String>(
          valueListenable: App.route,
          builder: (context, r, _) => KeyedSubtree(key: ValueKey(r), child: _page(r)),
        ),
      );

  Widget _page(String r) {
    if (r == '/') return const HomePage();
    if (r.startsWith('/settings')) return const SettingsPage();
    if (r.startsWith('/user')) return const UserPage();
    if (r.startsWith('/new')) return const NewGamePage();
    if (r.startsWith('/play/')) return PlayPage(key: ValueKey(r), gameId: r.substring('/play/'.length).split('?').first);
    if (r.startsWith('/logs')) return const LogsPage();
    if (r.startsWith('/replay/')) return ReplayPage.fromRoute(r);
    if (r.startsWith('/drill/run')) return DrillRunPage.fromRoute(r);
    if (r.startsWith('/drill/wait')) return const WaitQuizPage();
    if (r.startsWith('/drill/score')) return const ScoreQuizPage();
    if (r.startsWith('/drill')) return const DrillPage();
    if (r.startsWith('/stats')) return const StatsPage();
    return const HomePage();
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.error, required this.onRetry});
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(radius: 1.2, colors: [Skin.now.page.first, Skin.now.page.last]),
        ),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('雲雀', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 8)),
          const SizedBox(height: 4),
          Text('Hibari', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.emerald300, letterSpacing: 2)),
          const SizedBox(height: 32),
          if (error == null) ...[
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: C.emerald)),
            const SizedBox(height: 16),
            Text('正在启动后端、加载 AI 模型…', style: TextStyle(fontSize: 14, color: C.w(0.6))),
          ] else ...[
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: ErrorBox(error!)),
            const SizedBox(height: 16),
            PrimaryButton(label: '重试', onPressed: onRetry),
          ],
        ]),
      );
}
