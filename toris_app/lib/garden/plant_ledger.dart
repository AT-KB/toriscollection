/// 植えた植物の台帳(issue #87)。植栽シートの、植わっている植物の行にだけ出す。
///
/// **実際に記録にあることだけ**を言う(#73 の来訪レシートと同じ規律):
/// - 植えた日・植えてから何日: `Garden.plantedOn` にあるときだけ。無いものは日付を作らず「前の版からある植物です」。
/// - 来た鳥: その植物と**食物網で直接つながる**(`birds.json` の `eats_plants`、または出典のある部位)鳥のうち、
///   庭で会った記録(`birdDays > 0`)のある鳥だけ。月に依らない(来訪の判定とは別。**確率には一切触れない**)。
/// - 部位: `bird_plant_parts` に出典のある組だけ。無ければ言わない。
/// - 「この植物を食べた」とは言わない。言えるのは「食べに来る鳥が、庭に来てくれました」まで。
/// - 会えた日数・最初の日は、その鳥の**庭全体の記録**(この植物のおかげとは言わない)。
/// - まだ来ていない鳥は**名前も数も出さない**(追い立てない)。
library;

import 'garden_state.dart';
import '../i18n.dart';
import 'why_came.dart' show partWord;

class LedgerBird {
  final String birdId;
  final String name;
  /// 常連さんの名前(あれば)。
  final String? regularName;
  /// 出典のある部位(実・種・蜜・芽)。無ければ null。
  final String? part;
  final int daysMet;
  /// 最初に会った日(`yyyy-MM-dd`)。記録が無ければ null。
  final String? firstDay;
  const LedgerBird(this.birdId, this.name, this.regularName, this.part,
      this.daysMet, this.firstDay);
}

class PlantLedger {
  final String plantId;
  final String? plantedOn;
  final int? days;
  final List<LedgerBird> birds;
  const PlantLedger(this.plantId, this.plantedOn, this.days, this.birds);

  /// 植えた日の記録が無い(前の版からある)。
  bool get legacy => days == null;
}

/// [plantId] と食物網でつながり、庭で会った記録のある鳥(会えた日数の多い順)。
/// 植わっているかどうかに依らない・読むだけ(確率・状態には触れない)。
List<LedgerBird> metBirdsForPlant(Garden g, String plantId) {
  final out = <LedgerBird>[];
  for (final b in g.data.birds.keys) {
    final eats = (g.data.birds[b]?['eats_plants'] as List?) ?? const [];
    final part = g.data.parts['$b|$plantId'];
    if (!eats.contains(plantId) && part == null) continue;
    final d = g.birdDays[b] ?? 0;
    if (d <= 0) continue;
    out.add(LedgerBird(
      b,
      nameOf(g.data.birds[b], b),
      g.book.nameOf(b),
      part,
      d,
      g.firstMetDay[b],
    ));
  }
  out.sort((a, c) {
    final k = c.daysMet.compareTo(a.daysMet);
    return k != 0 ? k : a.birdId.compareTo(c.birdId);
  });
  return out;
}

/// 植わっている [plantId] の台帳。植わっていなければ null。
PlantLedger? plantLedger(Garden g, String plantId, [DateTime? now]) {
  if (!g.planted.contains(plantId)) return null;
  final days = g.daysPlanted(plantId, now);
  return PlantLedger(plantId, days == null ? null : g.plantedOn[plantId], days,
      metBirdsForPlant(g, plantId));
}

/// まだ植えていない植物の「これまでの記録」(issue #91)。植栽候補の行にだけ出す。
/// 会った鳥が居なければ null(何も足さない・責めない)。**記録であって推薦ではない**:
/// 順位・「当たり」・「あと○種」は出さず、会っていない鳥の名前も出さない。
List<LedgerBird>? plantRecord(Garden g, String plantId) {
  if (g.planted.contains(plantId)) return null; // 植わっているものは台帳(#87)
  final r = metBirdsForPlant(g, plantId);
  return r.isEmpty ? null : r;
}

/// 候補の記録の見出し。推薦ではなく記録だと伝える。
String recordHeadline() => t(
    'Birds linked to this plant that have visited your garden (a record, not a recommendation):');

/// 日付行。「植えた日 2026-12-01(植えてから 26 日)」。記録が無ければ「前の版からある植物です」。
String ledgerDateLine(PlantLedger l) {
  if (l.legacy) return t('From an earlier version');
  final ja = L10n.lang.value == Lang.ja;
  return ja
      ? '${l.plantedOn} に植えました(${l.days}日)'
      : 'Planted ${l.plantedOn} (${l.days} days)';
}

/// 見出し(1文)。来た鳥が居なければ null(黙る)。
String? ledgerHeadline(PlantLedger l) {
  if (l.birds.isEmpty) return null;
  return t('Birds that come for this plant have visited your garden:');
}

/// 鳥1羽の行。「ヒヨドリ(実) · ミカンさん · 会えた 12日 · 最初 2026-12-01」。
String ledgerBirdLine(LedgerBird b) {
  final ja = L10n.lang.value == Lang.ja;
  final w = partWord(b.part);
  final parts = <String>[
    w == null ? b.name : '${b.name}($w)',
    if (b.regularName != null && b.regularName!.isNotEmpty) b.regularName!,
    ja ? '会えた${b.daysMet}日' : '${b.daysMet} days met',
    if (b.firstDay != null) (ja ? '最初 ${b.firstDay}' : 'first ${b.firstDay}'),
  ];
  return parts.join(' · ');
}
