/// 終われる季節小セット(issue #73)。季節ごとに「集め切れる」小さな組を図鑑に出す。
///
/// 守ること(交渉不能の5原則):
///  - **罰しない**: 会った記録(`discovered` / `observed`)は季節が過ぎても消えない。セットの数え方は
///    「その組のうち、これまでに会った鳥」なので、**減らない**。季節外のセットも消さず、
///    「次の○に、また会えます」と言う。取り逃し・期限・連続日数・赤い印は無い。
///  - **生態に誠実**: 組に入る鳥は、データから決める(新しい生態の主張を作らない)。
///      (1) 今の土地の鳥(`biome_pref`)で、
///      (2) 実(`part` = fruit)を食べる記録がある植物が、その季節の気温で育つ土地にあり、
///      (3) 鳥自身の適温(`temp_fit`)が、その季節の平均気温でよく合う(適合度 [kFitBar] 以上)。
///    つまり「その季節に**会いやすい**、実を食べる鳥」。**実が成る時期のデータは持っていない**ので、
///    「その季節に実が成る」とは言わない(題も「冬に会いやすい・実を食べる鳥」)。
///  - 2羽に満たない季節は組を作らない(夏の京都は該当なし = 何も出さない)。
///  - 来訪の確率・到来の仕組みには触れない(見せ方だけ)。
library;

import 'package:toris_core/toris_core.dart' as core;

import '../i18n.dart';
import 'garden_state.dart';

/// 鳥の適温がその季節の平均気温にこれ以上合うとき、その季節の組に入れる。
const double kFitBar = 0.9;

/// 組を作る最小の羽数(これ未満の季節は出さない)。
const int kMinSetSize = 2;

enum SeasonName { spring, summer, autumn, winter }

/// 季節ごとの月(北半球の呼び名)。南半球の土地は半年ずらす(`core.currentTemperature` と同じ)。
const Map<SeasonName, List<int>> kSeasonMonths = {
  SeasonName.spring: [3, 4, 5],
  SeasonName.summer: [6, 7, 8],
  SeasonName.autumn: [9, 10, 11],
  SeasonName.winter: [12, 1, 2],
};

/// その土地での [month] の季節。南半球は半年ずらす。
SeasonName seasonOfMonth(int month, {bool south = false}) {
  final m = south ? ((month - 1 + 6) % 12) + 1 : month;
  return kSeasonMonths.entries.firstWhere((e) => e.value.contains(m)).key;
}

/// 小さな1組。
class SeasonSet {
  final SeasonName season;

  /// 組の鳥(ID順で固定)。
  final List<String> birds;
  const SeasonSet(this.season, this.birds);
}

bool _isSouth(Garden g) => (g.data.biomes[g.biomeId] as Map?)?['hemisphere'] == 'south';

/// いまの土地の、季節ごとの小セット(2羽以上あるものだけ。季節の順)。
List<SeasonSet> seasonSets(Garden g) {
  final out = <SeasonSet>[];
  final south = _isSouth(g);
  for (final s in SeasonName.values) {
    // その季節の平均気温(3か月の平均)。
    final months = kSeasonMonths[s]!;
    final temp = months
            .map((m) => core.currentTemperature(
                g.biomeId, south ? ((m - 1 + 6) % 12) + 1 : m, g.data.biomes, g.data.seasonOffset))
            .reduce((a, b) => a + b) /
        months.length;
    final birds = <String>[];
    for (final b in core.landBirds(g.biomeId, g.data.birds)) {
      final bird = (g.data.birds[b] as Map?) ?? const {};
      if (core.temperatureFit(temp, bird['temp_fit'] as List?) < kFitBar) continue;
      final eatsFruitHere = [
        for (final p in (bird['eats_plants'] as List? ?? const []))
          if (g.data.parts['$b|$p'] == 'fruit') '$p'
      ].any((p) {
        final plant = (g.data.plants[p] as Map?) ?? const {};
        final biomes = (plant['biome'] as List?) ?? const [];
        return biomes.contains(g.biomeId) &&
            core.temperatureFit(temp, plant['temp_fit'] as List?) >= 0.05;
      });
      if (eatsFruitHere) birds.add(b);
    }
    birds.sort();
    if (birds.length >= kMinSetSize) out.add(SeasonSet(s, birds));
  }
  return out;
}

/// 会ったことのある鳥か(**減らない**記録。季節が過ぎても残る)。
bool metBird(Garden g, String id) => g.discovered.contains(id) || (g.observed[id] ?? 0) > 0;

/// 組のうち、これまでに会った鳥の数。
int metCount(Garden g, SeasonSet s) => s.birds.where((b) => metBird(g, b)).length;

/// 組の状態(**責めない**: 空欄も「まだ」と言うだけ)。
enum SetState { notStarted, started, complete }

SetState stateOf(Garden g, SeasonSet s) {
  final n = metCount(g, s);
  if (n == 0) return SetState.notStarted;
  return n >= s.birds.length ? SetState.complete : SetState.started;
}

/// いまがその季節か。
bool inSeason(Garden g, SeasonSet s, DateTime now) =>
    seasonOfMonth(now.month, south: _isSouth(g)) == s.season;

// ── 文言(言語の切り替えに従う) ──────────────────────────────────

String seasonWord(SeasonName s) {
  switch (s) {
    case SeasonName.spring:
      return L10n.lang.value == Lang.ja ? '春' : 'Spring';
    case SeasonName.summer:
      return L10n.lang.value == Lang.ja ? '夏' : 'Summer';
    case SeasonName.autumn:
      return L10n.lang.value == Lang.ja ? '秋' : 'Autumn';
    case SeasonName.winter:
      return L10n.lang.value == Lang.ja ? '冬' : 'Winter';
  }
}

String setTitle(SeasonSet s) => L10n.lang.value == Lang.ja
    ? '${seasonWord(s.season)}に会いやすい・実を食べる鳥'
    : '${seasonWord(s.season)}: fruit-eaters that visit easily';

/// 会った種数だけ(分母は出さない。issue #142)。
String setCount(int met) => L10n.lang.value == Lang.ja ? '$met種' : '$met species';

/// 状態の一言。季節外でも消えない・また来年会える、を言う。
String setNote(Garden g, SeasonSet s, DateTime now) {
  final here = inSeason(g, s, now);
  final st = stateOf(g, s);
  final season = seasonWord(s.season);
  if (st == SetState.complete) {
    return L10n.lang.value == Lang.ja ? 'そろいました。記録はずっと残ります。' : 'Complete. This record stays for good.';
  }
  if (here) {
    return st == SetState.notStarted
        ? (L10n.lang.value == Lang.ja ? 'いま会いやすい季節です。' : 'It is the easy season to meet them.')
        : (L10n.lang.value == Lang.ja ? 'いま会いやすい季節です。のんびり待てば大丈夫。' : 'The easy season for them. No hurry.');
  }
  return L10n.lang.value == Lang.ja
      ? '今は季節の外です。会えた分は残ります。次の$seasonに、また会えます。'
      : 'Out of season. What you met stays. You can meet them again next ${season.toLowerCase()}.';
}
