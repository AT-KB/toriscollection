/// 植物の季節の姿(蕾・花・実・紅葉・冬)の試作(issue #71、設計
/// `docs/team/proposals/2026-12-26_植物の季節状態とニッチ表示の試作_設計とコスト.md`)。
///
/// **既定オン**(issue #106。オフに戻す開発用: `--dart-define=PLANT_SEASONS=false`)。見た目と情報だけ。
/// **季節の姿を出すのは `sure: true`(2出典で月が合った)の種だけ。** `sure: false` の種は一年中ふつうの緑のまま(花・実・紅葉を主張しない)。**来訪・到来確率・図鑑・食物網は1行も変えない**
/// (到来の季節性は、もとから `temp_fit` と月の気温で決まっている。ここはそれに触れない)。
///
/// ## 嘘の季節を作らない
/// 各植物の12か月は「その月の、いちばん目立つ姿」の1つ。**根拠が無い・見た目が変わらない植物は表に入れない**
/// (`kSeasonExcluded` と理由)。表の月は一般的な植物学の知見(北半球の温帯。京都・シャーロットとも)で、
/// 月の裏取り(issue #81)は設計文書「§裏取り結果」。**2出典で花・実の月が合った種だけ `sure: true`**、
/// 合わない・出典が足りない種は `sure: false` のまま(理由も設計文書)。
library;

import 'dart:ui' show Color;

/// その月の姿。
enum SeasonState {
  /// 冬の休み(葉が落ちている・地上部が枯れている)。
  dormant,

  /// 芽ぶき・蕾。
  bud,

  /// 花。
  bloom,

  /// ふつうの緑。
  green,

  /// 実・種(葉はある)。
  fruit,

  /// 紅葉。
  colour,

  /// 葉が落ちたあとも実が残っている。
  fruitBare,
}

/// 開発用フラグ(**既定オン**、issue #106)。オフに戻す: `--dart-define=PLANT_SEASONS=false`。
const bool kPlantSeasons = bool.fromEnvironment('PLANT_SEASONS', defaultValue: true);

/// 見た目を確かめるための月の固定(0 = 今月)。`--dart-define=PLANT_SEASON_MONTH=11`。
const int kPlantSeasonMonth = int.fromEnvironment('PLANT_SEASON_MONTH');

/// 月(1〜12)。開発用の固定があればそれ。
int seasonMonthNow([DateTime? now]) =>
    (kPlantSeasonMonth >= 1 && kPlantSeasonMonth <= 12)
    ? kPlantSeasonMonth
    : (now ?? DateTime.now()).month;

/// 12か月の1文字: d 休み / b 芽・蕾 / f 花 / g 緑 / r 実 / c 紅葉 / R 葉が落ちて実だけ。
class PlantPhenology {
  const PlantPhenology(
    this.months, {
    this.bloom,
    this.fruit,
    this.autumn,
    this.bloomBeforeLeaves = false,
    this.sure = true,
  });

  /// 1月〜12月。
  final String months;

  /// 花・実・紅葉の色。**実物の色が分かるものだけ**(null なら、その月も緑で描く)。
  final Color? bloom, fruit, autumn;

  /// 葉より先に花が咲く(サクラ・ウメ・コブシ・ハナズオウ・アメリカハナノキ)。
  final bool bloomBeforeLeaves;

  /// 月の根拠が「よく知られた時期」(true)か、「おおよそ」(false。裏取りを先に)か。
  final bool sure;

  SeasonState at(int month) => switch (months[(month - 1) % 12]) {
    'd' => SeasonState.dormant,
    'b' => SeasonState.bud,
    'f' => SeasonState.bloom,
    'r' => SeasonState.fruit,
    'c' => SeasonState.colour,
    'R' => SeasonState.fruitBare,
    _ => SeasonState.green,
  };
}

/// 季節の姿を付けない植物と、その理由。(試験が `plants.json` と過不足なく一致を見る)
const Map<String, String> kSeasonExcluded = {
  'pine': 'Evergreen conifer. Only the pollen and the two-year cones change visibly with the season; the pixel art cannot show them accurately, so no seasonal look is added.',
  'loblolly': 'Evergreen conifer. Not added, for the same reason as the Japanese red pine.',
};

const _white = Color(0xFFF4EFE4);
const _red = Color(0xFFC8453B);

/// 植物ID → 12か月。**表に無い植物は季節の姿を出さない**。
const Map<String, PlantPhenology> kPlantPhenology = {
  // ── 京都 ──
  'sakura': PlantPhenology(
    'ddbfggggggcd',
    bloom: Color(0xFFE9A9B8),
    autumn: Color(0xFFD07A3E),
    bloomBeforeLeaves: true,
  ),
  'ume': PlantPhenology(
    'bffggrgggggd',
    bloom: Color(0xFFF0DCE0),
    fruit: Color(0xFFA8B84A),
    bloomBeforeLeaves: true,
  ),
  'kaki': PlantPhenology(
    'dddbgggggrrR',
    fruit: Color(0xFFE08A3C),
    autumn: Color(0xFFC8553D),
  ),
  'momiji': PlantPhenology('ddbgggggggcc', autumn: Color(0xFFC8553D)),
  'egonoki': PlantPhenology('dddbffgggggd', bloom: _white),
  'enoki': PlantPhenology(
    'dddbgggggrcd',
    fruit: Color(0xFFD9803C),
    autumn: Color(0xFFE0B84A),
    sure: false,
  ),
  // issue #116: 実は8月から目立ち(我孫子市鳥の博物館)、紅葉は出典が割れる(NC State「ほぼ無し」/UConn「黄」)ので言わず緑のまま。
  'kobushi': PlantPhenology(
    'dbffgggrrrgd',
    bloom: Color(0xFFF1EBDD),
    fruit: Color(0xFFC8553D),
    bloomBeforeLeaves: true,
  ),
  // issue #116: 枯れ葉は枝に付いたまま冬を越す(積水ハウス・NC State)ので、12〜3月は「休み」でなく茶色の葉のまま。
  'kunugi': PlantPhenology(
    'cccbgggggrcc',
    fruit: Color(0xFF8A6A4A),
    autumn: Color(0xFFB88A4A),
  ),
  'kuwa': PlantPhenology(
    'ddbbrrggggcd',
    fruit: Color(0xFF6E2A4A),
    autumn: Color(0xFFE0C050),
    sure: false,
  ),
  'nanten': PlantPhenology('rrgggfggggrr', bloom: _white, fruit: _red),
  'camellia': PlantPhenology('fffggggggggf', bloom: _red),
  'sazanka': PlantPhenology('gggggggggfff', bloom: Color(0xFFEBC9D2)),
  'murasaki_shikibu': PlantPhenology(
    'dddbgffgrrrR',
    bloom: Color(0xFFC9B3D9),
    fruit: Color(0xFF8E5BA8),
    sure: false,
  ),
  'noibara': PlantPhenology('dddbfggggrrR', bloom: _white, fruit: _red),
  'rice': PlantPhenology('ddddbgggrrdd', fruit: Color(0xFFD8C46A)),
  'susuki': PlantPhenology(
    'dddbggggffrd',
    bloom: Color(0xFFE4DCC0),
    fruit: Color(0xFFE8E4D4),
  ),
  // ── シャーロット ──
  'beautyberry': PlantPhenology(
    'dddbgffrrrrR',
    bloom: Color(0xFFC9B3D9),
    fruit: Color(0xFF8E5BA8),
  ),
  'buttonbush': PlantPhenology(
    'dddbbfffrrrR',
    bloom: _white,
    fruit: Color(0xFF8B5A3C),
  ),
  'dogwood': PlantPhenology(
    'ddbfggggrccd',
    bloom: _white,
    fruit: _red,
    autumn: Color(0xFFB8473E),
  ),
  'magnolia': PlantPhenology('ggggffggrrrg', bloom: _white, fruit: _red),
  // issue #116: 花は7〜9月(NC State。野田市は6〜10月)の共通の範囲、実は晩夏〜11月(NC State)。
  'pokeweed': PlantPhenology(
    'dddbggffrrrd',
    bloom: Color(0xFFE8EAD8),
    fruit: Color(0xFF6E3A66),
  ),
  'red_cedar': PlantPhenology('rrggggggrrrr', fruit: Color(0xFF5E7FA8)),
  'red_maple': PlantPhenology(
    'dffrgggggccd',
    bloom: _red,
    fruit: Color(0xFFC8553D),
    autumn: _red,
    bloomBeforeLeaves: true,
  ),
  'redbud': PlantPhenology(
    'dbffggggrrcR',
    bloom: Color(0xFFB24E8C),
    fruit: Color(0xFF8A6A4A),
    autumn: Color(0xFFD9B84A),
    bloomBeforeLeaves: true,
  ),
  'service_berry': PlantPhenology(
    'dbffgrgggccd',
    bloom: _white,
    fruit: Color(0xFF8E3A5A),
    autumn: Color(0xFFD9783C),
  ),
  // issue #144: 9月は実の月(#116・NC State: 蒴果は9〜10月)。実の色も同じ NC State の本文
  // "ripen to silver-gray in September and October"(同ページの色欄は Brown/Copper で割れる→本文の月つき記述を採る)。
  'sourwood': PlantPhenology(
    'dddbgffgrccd',
    bloom: _white,
    fruit: Color(0xFFB4B2A8),
    autumn: _red,
  ),
  'sunflower': PlantPhenology(
    'ddddbgffrrdd',
    bloom: Color(0xFFE9C23A),
    fruit: Color(0xFF6A4A30),
  ),
  'sweetbay': PlantPhenology('ggggffggrrgg', bloom: _white, fruit: _red),
  'tulip_tree': PlantPhenology(
    'dddbfggggrcd',
    bloom: Color(0xFFE3C060),
    fruit: Color(0xFFA68B5B),
    autumn: Color(0xFFE3C23A),
  ),
  'white_oak': PlantPhenology(
    'dddbggggrrcd',
    fruit: Color(0xFF8A6A4A),
    autumn: Color(0xFFA8523A),
  ),
};

/// [plantId] の [month] の姿。季節の姿を付けない植物は null(**でっち上げない**)。
///
/// **`sure: false`(出典で月を確かめていない)の種は null = 季節で変えない(ふつうの緑)**(issue #106)。
SeasonState? seasonStateOf(String plantId, int month) {
  final p = kPlantPhenology[plantId];
  if (p == null || !p.sure) return null;
  return p.at(month);
}

/// 12か月の姿の一覧(植栽シートの帯用)。付けない植物は null。
List<SeasonState>? seasonYearOf(String plantId) {
  final p = kPlantPhenology[plantId];
  if (p == null || !p.sure) return null; // 裏取り未了の種は帯も出さない(月を言い切らない)
  return [for (var m = 1; m <= 12; m++) p.at(m)];
}

/// 帯の色(植栽シート)。
Color seasonSwatch(SeasonState s) => switch (s) {
  SeasonState.dormant => const Color(0xFFB9AE96),
  SeasonState.bud => const Color(0xFFC6DDA0),
  SeasonState.bloom => const Color(0xFFE9A9B8),
  SeasonState.green => const Color(0xFF6A9A5E),
  SeasonState.fruit => const Color(0xFFD9803C),
  SeasonState.colour => const Color(0xFFC8553D),
  SeasonState.fruitBare => const Color(0xFFB9783C),
};

/// 表示の鍵(英語。`t()` で引く)。
String seasonLabelKey(SeasonState s) => switch (s) {
  SeasonState.dormant => 'Resting',
  SeasonState.bud => 'Budding',
  SeasonState.bloom => 'In flower',
  SeasonState.green => 'Green',
  SeasonState.fruit => 'In fruit',
  SeasonState.colour => 'Autumn colour',
  SeasonState.fruitBare => 'Fruit on bare branches',
};
