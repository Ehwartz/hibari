// Small UI switches kept between runs (the web frontend's localStorage): the display
// aids, the game's auto-play options, AI hints. One JSON file in the data folder.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'backend.dart';

class Prefs {
  static Map<String, dynamic> _data = {};
  static File? _file;

  /// Bumped on every change: widgets showing a switch listen to it.
  static final changed = ValueNotifier(0);

  static void load() {
    final root = App.backend.root ?? findRoot();
    if (root == null) return;
    _file = File('${dataDir(root)}/ui.json');
    try {
      _data = jsonDecode(_file!.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      _data = {};
    }
  }

  static bool flag(String key, bool def) => _data[key] is bool ? _data[key] as bool : def;

  static void setFlag(String key, bool on) {
    _data[key] = on;
    changed.value++;
    try {
      _file?.writeAsStringSync(jsonEncode(_data));
    } catch (_) {
      // read-only folder: this run only
    }
  }
}

/// The 辅助 switches, shared by the game and the replay.
class Aid {
  const Aid(this.key, this.label, this.def);
  final String key, label;
  final bool def;
  bool get on => Prefs.flag(key, def);
  set on(bool v) => Prefs.setFlag(key, v);

  static const sameTile = Aid('samehl', '同牌高亮', true);
  static const waits = Aid('waits', '听牌提示', true);
  static const furiten = Aid('furiten', '振听提示', true);
  static const danger = Aid('danger', '铳率', false);
  static const all = [sameTile, waits, furiten, danger];

  // replay only
  static const dealIn = Aid('dealin', '铳牌', true);
  static const otherWaits = Aid('otherwaits', '别家听牌', true);

  // the game's auto-play panel
  static const autoSort = Aid('auto.sort', '自动理牌', true);
  static const autoWin = Aid('auto.win', '自动和牌', false);
  static const noCalls = Aid('auto.nocalls', '不吃碰杠', false);
  static const autoTsumogiri = Aid('auto.tsumogiri', '自动摸切', false);

  static const hints = Aid('hints', 'AI 提示', true);
}
