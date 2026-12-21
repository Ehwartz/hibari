// App-wide state: the backend and its API, the shared settings, the current page.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'backend.dart';

class App {
  static late Backend backend;
  static late Api api;

  /// Shared settings (null until loaded); pages listen to it.
  static final settings = ValueNotifier<Settings?>(null);

  /// The current page, as a path: "/", "/logs", "/replay/{id}", ...
  static final route = ValueNotifier<String>('/');
  static void go(String path) => route.value = path;

  /// Start offset of the page scroll (screenshots of lower parts: --scroll).
  static double initialScroll = 0;

  static Future<Settings> reloadSettings() async {
    final s = await api.settings();
    settings.value = s;
    return s;
  }

  /// URL of an uploaded asset (cache-busted by its version), or null if none.
  static String? assetUrl(Settings? s, String name) {
    final v = s?.assets[name];
    return v == null || v == 0 ? null : api.url('/api/assets/$name?v=$v').toString();
  }

  /// An avatar: the uploaded one, else (AI-A/B/C) the matching preset from the bot folder.
  static String? avatarUrl(Settings? s, String asset) {
    final up = assetUrl(s, asset);
    if (up != null) return up;
    final ai = const ['avatar_ai1', 'avatar_ai2', 'avatar_ai3'].indexOf(asset);
    final presets = s?.avatarPresets ?? const [];
    return ai >= 0 && ai < presets.length ? api.url(presets[ai]).toString() : null;
  }

  /// A file or folder from the web frontend's public folder (tile art, logo), shared until the
  /// web frontend is retired; the release ships it in frontend/dist.
  static String? resource(String rel) {
    final root = backend.root ?? findRoot();
    if (root == null) return null;
    for (final dir in ['frontend/public', 'frontend/dist']) {
      final path = '$root/$dir/$rel';
      if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound) return path;
    }
    return null;
  }

  /// Open a page of the web frontend (served by the same backend) in the browser:
  /// for the pages not moved to this app yet.
  static Future<void> openWeb(String hash) async {
    final url = api.url('/#$hash').toString();
    if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else {
      await Process.run('xdg-open', [url]);
    }
  }
}
