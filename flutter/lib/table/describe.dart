// Words for events and AI action labels (ReplayViewer.tsx / ReviewDrawer.tsx).
import 'tiles.dart';

const _callName = {
  'reach': '立直',
  'chi_low': '吃',
  'chi_mid': '吃',
  'chi_high': '吃',
  'pon': '碰',
  'kan_select': '杠',
  'hora': '和',
  'ryukyoku': '流局',
  'none': '跳过',
};

/// A Mortal action label that is a call or pass (not a tile to discard): its name.
String? callName(String label) => _callName[label];

/// "打 一万" or the call's name.
String labelName(String label) => _callName[label] ?? '打 ${tileCn(label)}';

String roundName(Map<String, dynamic> e) => '${windName['ESWN'.indexOf(e['bakaze'])]}${e['kyoku']}局';

/// One line for the step at the bottom of the replay header.
String describe(Map<String, dynamic> ev, List<String> names) {
  final a = (ev['actor'] as num?)?.toInt();
  final who = a != null && a < names.length ? names[a] : '';
  final pai = ev['pai'] as String?;
  switch (ev['type']) {
    case 'tsumo':
      return '$who 摸牌${pai != null && pai != '?' ? ' ${tileCn(pai)}' : ''}';
    case 'dahai':
      return '$who 打 ${tileCn(pai!)}${ev['tsumogiri'] == true ? '（摸切）' : ''}';
    case 'chi':
      return '$who 吃 ${tileCn(pai!)}';
    case 'pon':
      return '$who 碰 ${tileCn(pai!)}';
    case 'daiminkan':
      return '$who 明杠 ${tileCn(pai!)}';
    case 'ankan':
      return '$who 暗杠';
    case 'kakan':
      return '$who 加杠';
    case 'reach':
      return '$who 立直';
    case 'reach_accepted':
      return '$who 立直成立';
    case 'hora':
      return '$who ${ev['actor'] == ev['target'] ? '自摸' : '荣和'}';
    case 'start_game':
      return '对局开始';
    case 'start_kyoku':
      return '${roundName(ev)} ${ev['honba']}本场 开始';
    case 'dora':
      return '新宝牌指示牌 ${tileCn(ev['dora_marker'])}';
    case 'ryukyoku':
      return ryukyokuCn[ev['reason'] ?? 'exhaustive'] ?? '流局';
    case 'end_kyoku':
      return '本局结束';
    case 'end_game':
      return '终局';
  }
  return '${ev['type']}';
}

/// The shout for a call on the table, or null.
String? calloutText(Map<String, dynamic> ev) => switch (ev['type']) {
      'chi' => '吃',
      'pon' => '碰',
      'daiminkan' || 'ankan' || 'kakan' => '杠',
      'reach' => '立直',
      'hora' => ev['actor'] == ev['target'] ? '自摸' : '荣和',
      _ => null,
    };

/// "东2局 1本场 5巡" for the decision replying to event `index`.
String whereIn(List<Map<String, dynamic>> events, int index, int seat) {
  var label = '';
  var turn = 0;
  for (var i = 0; i <= index && i < events.length; i++) {
    final e = events[i];
    if (e['type'] == 'start_kyoku') {
      label = '${roundName(e)}${(e['honba'] as num) > 0 ? ' ${e['honba']}本场' : ''}';
      turn = 0;
    } else if (e['type'] == 'tsumo' && e['actor'] == seat) {
      turn++;
    }
  }
  return turn > 0 ? '$label $turn巡' : label;
}

/// Every kyoku as "东1局 0本场 — outcome", with the index of its start_kyoku.
List<({int index, String label})> kyokuList(List<Map<String, dynamic>> events) {
  final out = <({int index, String label})>[];
  var names = <String>[];
  var done = true;
  for (var i = 0; i < events.length; i++) {
    final e = events[i];
    if (e['type'] == 'start_game') names = List<String>.from(e['names']);
    if (e['type'] == 'start_kyoku') {
      out.add((index: i, label: '${roundName(e)} ${e['honba']}本场'));
      done = false;
    }
    if (done || out.isEmpty) continue;
    final last = out.removeLast();
    if (e['type'] == 'hora') {
      final a = (e['actor'] as num).toInt();
      out.add((index: last.index, label: '${last.label} — ${a < names.length ? names[a] : ''} ${e['actor'] == e['target'] ? '自摸' : '荣和'}'));
      done = true;
    } else if (e['type'] == 'ryukyoku') {
      out.add((index: last.index, label: '${last.label} — ${ryukyokuCn[e['reason'] ?? 'exhaustive'] ?? '流局'}'));
      done = true;
    } else {
      out.add(last);
    }
  }
  return out;
}
