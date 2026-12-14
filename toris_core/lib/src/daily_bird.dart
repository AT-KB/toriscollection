/// きょうの一羽(戦略 統合版 P1、CEO 2026-11-19「今日の1羽はOK」)。
///
/// 1日1問の鳴き声の当てっこ。**同じ日・同じ土地なら、だれでも同じ鳥**。
/// アプリの毎日の理由と、毎朝の投稿動画(`tools/daily_bird.py` →
/// `tools/video_build/build_daily15.py`)を**同じ鳥にする**ため、選び方は
/// Python と1ビットも違わないように書く(乱数も自前の LCG。言語の乱数は使わない)。
/// 突き合わせは `toris_core/test/fixtures/daily_bird.json`(Python が書く)。
///
/// 決まりごと:
///  - 答えになるのは、**その土地の鳥で、ちびドット・写真・録音の3つがそろい、
///    その月の適温の幅に入る鳥**([dailyEligible])。季節外れの鳥は出さない(原則4)。
///    答え合わせは「ちびドット+本物の写真」で、問いは本物の録音なので、
///    どれかが欠ける鳥は出せない。**大きい絵の有無は問わない**
///    (2026-11-29「庭の見た目」§9 Q1。それまでは「小さい絵と大きい絵の両方がある鳥」で、
///    京都26種のうち半分しか出せず、録音の無い鳥(イカル)まで出していた)。
///  - いちばん長く出ていない鳥を選ぶ(候補を1巡するまで、同じ鳥は出ない)。
///  - 選択肢は、答え + 同じ土地の鳥から3つ(絵の有無は問わない)。
library;

import 'engine.dart' show currentTemperature, temperatureFit;

/// 日の番号の起点。ここからの日数で「何日目」を数える。
final DateTime kDailyEpoch = DateTime.utc(2026, 1, 1);

/// その月に「来る季節」と見なす気温の当てはまり。**これより大きい**とき
/// (適温の幅の内側。幅の端ちょうどは外す)。
const double kDailyFitMin = 0.5;



/// 起点からの日数。**端末の暦の日付**で数える(時差・夏時間に左右されない)。
int dailyIndex(DateTime localDay) =>
    DateTime.utc(localDay.year, localDay.month, localDay.day)
        .difference(kDailyEpoch)
        .inDays;

/// Python と同じ 31 倍の文字列ハッシュ(2^31 で丸める)。ASCII だけを渡す。
int dailyHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) % 0x80000000;
  }
  return h;
}

/// Python と同じ線形合同法。言語の乱数を使わないのは、両方で同じ並びにするため。
class DailyRng {
  int _s;
  DailyRng(int seed) : _s = seed % 0x80000000;
  int nextInt(int n) {
    _s = (_s * 1103515245 + 12345) % 0x80000000;
    return _s % n;
  }

  /// Fisher–Yates(後ろから)。
  List<T> shuffled<T>(List<T> xs) {
    final a = [...xs];
    for (var i = a.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = a[i];
      a[i] = a[j];
      a[j] = t;
    }
    return a;
  }
}

class DailyBirdQuiz {
  final int dayIndex;
  final String biomeId;
  final String answer;

  /// 4択(答えを含む)。並びも決まっている。
  final List<String> choices;
  const DailyBirdQuiz(this.dayIndex, this.biomeId, this.answer, this.choices);
}

/// その土地の鳥(ID の昇順)。
List<String> landBirds(String biomeId, Map<String, dynamic> birds) {
  final ids = [
    for (final e in birds.entries)
      if (((e.value as Map)['biome_pref'] as List? ?? const [])
          .map((x) => '$x')
          .contains(biomeId))
        e.key
  ]..sort();
  return ids;
}

/// 答えになれる鳥:**ちびドット・写真・録音の3つがそろう鳥**(土地と季節は問わない)。
///
/// 材料は Python(`tools/daily_bird.py` の `eligible_ids()`)と同じ3つ:
/// `assets/sprites/chibi/` の絵 / `assets/data/photo_credits.json`(撮影者・ライセンス・
/// 出典がそろう写真)/ `assets/birds/_credits.json`(録音者のある録音)。
/// 大きい絵(`_detail.png`)は材料に入れない(Q1: 大きい絵を消しても候補が同じ)。
Set<String> dailyEligible({
  required Iterable<String> chibi,
  required Iterable<String> photos,
  required Iterable<String> recordings,
}) =>
    chibi.toSet().intersection(photos.toSet()).intersection(recordings.toSet());

/// 答えの候補(ID の昇順):その土地・[eligible](ちびドット・写真・録音)・その月の適温。
List<String> dailyPool({
  required String biomeId,
  required int month,
  required Map<String, dynamic> birds,
  required Map<String, dynamic> biomes,
  required Map<String, dynamic> seasonOffset,
  required Set<String> eligible,
}) {
  final temp = currentTemperature(biomeId, month, biomes, seasonOffset);
  return [
    for (final id in landBirds(biomeId, birds))
      if (eligible.contains(id) &&
          temperatureFit(temp, (birds[id] as Map)['temp_fit'] as List?) >
              kDailyFitMin)
        id
  ];
}

/// その日の答え。**いちばん長く出ていない鳥**を選ぶ(起点の日から順に数える)。
///
/// まだ一度も出ていない鳥 → 最後に出た日が古い鳥、の順。同じなら、その日の並びで先の鳥。
/// 月が変わって候補が変わっても、間が詰まらない。Python の `answer_for` と同じ。
String? dailyAnswer({
  required int dayIndex,
  required String biomeId,
  required Map<String, dynamic> birds,
  required Map<String, dynamic> biomes,
  required Map<String, dynamic> seasonOffset,
  required Set<String> eligible,
}) {
  final last = <String, int>{};
  String? ans;
  for (var i = 0; i <= dayIndex; i++) {
    final day = kDailyEpoch.add(Duration(days: i));
    final p = dailyPool(
        biomeId: biomeId,
        month: day.month,
        birds: birds,
        biomes: biomes,
        seasonOffset: seasonOffset,
        eligible: eligible);
    if (p.isEmpty) {
      ans = null;
      continue;
    }
    final order = DailyRng(dailyHash('$biomeId|$i')).shuffled(p);
    String? best;
    var bestLast = 0, bestPos = 0;
    for (var k = 0; k < order.length; k++) {
      final l = last[order[k]] ?? -1;
      if (best == null || l < bestLast || (l == bestLast && k < bestPos)) {
        best = order[k];
        bestLast = l;
        bestPos = k;
      }
    }
    ans = best;
    last[best!] = i;
  }
  return ans;
}

/// きょうの一羽。候補が無ければ null。
DailyBirdQuiz? dailyBirdQuiz({
  required DateTime day,
  required String biomeId,
  required Map<String, dynamic> birds,
  required Map<String, dynamic> biomes,
  required Map<String, dynamic> seasonOffset,
  required Set<String> eligible,
}) {
  final d = dailyIndex(day);
  if (d < 0) return null;
  final answer = dailyAnswer(
      dayIndex: d,
      biomeId: biomeId,
      birds: birds,
      biomes: biomes,
      seasonOffset: seasonOffset,
      eligible: eligible);
  if (answer == null) return null;

  final rng = DailyRng(dailyHash('$biomeId|$d|c'));
  final others = rng.shuffled([
    for (final b in landBirds(biomeId, birds))
      if (b != answer) b
  ]);
  final choices = rng.shuffled([...others.take(3), answer]);
  return DailyBirdQuiz(d, biomeId, answer, choices);
}
