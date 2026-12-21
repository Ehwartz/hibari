// mjai tile strings: 1m..9m, 1p..9p, 1s..9s, E S W N P F C, red fives 5mr 5pr 5sr.
// Labels: the same tables as frontend/src/lib/labels.ts.

const honors = ['E', 'S', 'W', 'N', 'P', 'F', 'C'];
const _honorFace = {'E': 'Ton', 'S': 'Nan', 'W': 'Shaa', 'N': 'Pei', 'P': 'Haku', 'F': 'Hatsu', 'C': 'Chun'};
const _suitFace = {'m': 'Man', 'p': 'Pin', 's': 'Sou'};
const _num = ['一', '二', '三', '四', '五', '六', '七', '八', '九'];
const _suitName = {'m': '万', 'p': '筒', 's': '索'};
const _honorName = {'E': '东', 'S': '南', 'W': '西', 'N': '北', 'P': '白', 'F': '发', 'C': '中'};
const windName = ['东', '南', '西', '北'];

/// Every tile kind with a face of its own (the red fives included).
final allTiles = [
  for (final s in ['m', 'p', 's']) ...[for (var n = 1; n <= 9; n++) '$n$s', '5${s}r'],
  ...honors,
];

bool isAka(String t) => t.length == 3 && t.endsWith('r');

int kind(String t) {
  final h = honors.indexOf(t);
  if (h >= 0) return 27 + h;
  return 'mps'.indexOf(t[1]) * 9 + int.parse(t[0]) - 1;
}

/// Sort key: by kind, a red five before the plain fives.
int order(String t) => kind(t) * 2 + (isAka(t) ? 0 : 1);

String faceFile(String t) => _honorFace[t] ?? '${_suitFace[t[1]]}${t[0]}${isAka(t) ? '-Dora' : ''}';

String tileCn(String t) => _honorName[t] ?? '${isAka(t) ? '赤' : ''}${_num[int.parse(t[0]) - 1]}${_suitName[t[1]]}';

const yakuCn = {
  'Riichi': '立直', 'Double Riichi': '两立直', 'Ippatsu': '一发', 'Menzen Tsumo': '门前清自摸和',
  'Pinfu': '平和', 'Tanyao': '断幺九', 'Iipeiko': '一杯口', 'Ryanpeikou': '二杯口',
  'Yakuhai (haku)': '役牌 白', 'Yakuhai (hatsu)': '役牌 发', 'Yakuhai (chun)': '役牌 中',
  'Yakuhai (round wind east)': '场风 东', 'Yakuhai (round wind south)': '场风 南',
  'Yakuhai (round wind west)': '场风 西', 'Yakuhai (round wind north)': '场风 北',
  'Yakuhai (seat wind east)': '自风 东', 'Yakuhai (seat wind south)': '自风 南',
  'Yakuhai (seat wind west)': '自风 西', 'Yakuhai (seat wind north)': '自风 北',
  'Haitei Raoyue': '海底摸月', 'Houtei Raoyui': '河底捞鱼', 'Rinshan Kaihou': '岭上开花',
  'Chankan': '抢杠', 'Chantai': '混全带幺九', 'Junchan': '纯全带幺九', 'Ittsu': '一气通贯',
  'Sanshoku Doujun': '三色同顺', 'Sanshoku Doukou': '三色同刻', 'Toitoi': '对对和',
  'San Ankou': '三暗刻', 'San Kantsu': '三杠子', 'Chiitoitsu': '七对子', 'Honroutou': '混老头',
  'Shou Sangen': '小三元', 'Honitsu': '混一色', 'Chinitsu': '清一色', 'Dora': '宝牌',
  'Aka Dora': '赤宝牌', 'Ura Dora': '里宝牌', 'Nagashi Mangan': '流局满贯',
  'Kokushi Musou': '国士无双', 'Kokushi Musou Juusanmen Matchi': '国士无双十三面',
  'Suu Ankou': '四暗刻', 'Suu Ankou Tanki': '四暗刻单骑', 'Daisangen': '大三元',
  'Shousuushii': '小四喜', 'Dai Suushii': '大四喜', 'Tsuu Iisou': '字一色', 'Ryuuiisou': '绿一色',
  'Chinroutou': '清老头', 'Chuuren Poutou': '九莲宝灯', 'Daburu Chuuren Poutou': '纯正九莲宝灯',
  'Suu Kantsu': '四杠子', 'Tenhou': '天和', 'Chiihou': '地和',
};

const ryukyokuCn = {
  'exhaustive': '荒牌流局', 'nagashi_mangan': '流局满贯', 'kyuushu_kyuuhai': '九种九牌',
  'suufon_renda': '四风连打', 'suucha_riichi': '四家立直', 'suukaikan': '四杠散了', 'sanchahou': '三家和了',
};

const yakuman = {
  'Kokushi Musou', 'Kokushi Musou Juusanmen Matchi', 'Suu Ankou', 'Suu Ankou Tanki', 'Daisangen',
  'Shousuushii', 'Dai Suushii', 'Tsuu Iisou', 'Ryuuiisou', 'Chinroutou', 'Chuuren Poutou',
  'Daburu Chuuren Poutou', 'Suu Kantsu', 'Tenhou', 'Chiihou',
};

String limitName(int han, int fu, bool isYakuman) {
  if (isYakuman) return han >= 26 ? '${han ~/ 13}倍役满' : '役满';
  if (han >= 13) return '累计役满';
  if (han >= 11) return '三倍满';
  if (han >= 8) return '倍满';
  if (han >= 6) return '跳满';
  if (han >= 5 || (han == 4 && fu >= 40) || (han == 3 && fu >= 70)) return '满贯';
  return '';
}
