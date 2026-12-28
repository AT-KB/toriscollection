/// 植えてから、初めて来てくれた日の一文(issue #132)。来訪の板の、その鳥の行にだけ出す。
///
/// **順序と実績までしか言わない。** 「○○を植えてから、初めて△△が来てくれました」。
/// 植物がその1羽を呼んだ・確率が上がった・必ず来る、とは言わない(来訪は確率)。
/// 条件は全部、既存の記録から導く(新しい保存キーは作らない・過去分を作らない):
///  - 鳥が**今回の開いた回で図鑑に新しく載った**(`lastFirstTimers`)。植える前から来ていた鳥は対象外。
///  - その鳥の初めて会った日(`firstMetDay`)が今日で、会えた日数が1。
///  - 植物の植えた日(`plantedOn`)があり、初めて会った日以前。無い旧セーブは出さない。
///  - 食物網のつながり(`log.links` の `鳥|p:植物`)が**今日**初めて成立した。つながりの記録が無ければ出さない。
///    虫を通すつながり(`鳥|i:虫`)は植物との間に一段挟むので対象にしない。
///  - 複数の植物が当てはまるときは、植えた日が早い順 → 植物ID順で1つだけ(決定的)。
///    複数の鳥が当てはまるときも同じ順で、板に出すのは1文だけ。
/// 読むだけ。確率・状態・保存には触れない。
library;

import '../i18n.dart';
import 'garden_state.dart';

class PlantedFirst {
  final String birdId;
  final String plantId;
  final String plantedOn;
  const PlantedFirst(this.birdId, this.plantId, this.plantedOn);
}

/// 条件を満たす (鳥, 植物) を1つ。無ければ null。
/// [firstTimers] は今回新しく図鑑に載った鳥(板に出る順)、[today] は `yyyy-MM-dd`。
PlantedFirst? plantedFirstVisit(Garden g, Iterable<String> firstTimers, String today) {
  final cands = <PlantedFirst>[];
  for (final b in firstTimers) {
    if (!g.data.birds.containsKey(b)) continue;
    if (g.firstMetDay[b] != today || (g.birdDays[b] ?? 0) != 1) continue;
    for (final p in g.planted) {
      final on = g.plantedOn[p];
      if (on == null || on.compareTo(today) > 0) continue;
      if (g.log.links['$b|p:$p'] != today) continue;
      cands.add(PlantedFirst(b, p, on));
    }
  }
  if (cands.isEmpty) return null;
  cands.sort((a, c) {
    var k = a.plantedOn.compareTo(c.plantedOn);
    if (k == 0) k = a.plantId.compareTo(c.plantId);
    if (k == 0) k = a.birdId.compareTo(c.birdId);
    return k;
  });
  return cands.first;
}

/// 板に出す一文。鳥の呼び名は既存の名前表示(`Garden.labelFor`)に従う。
String plantedFirstSentence(Garden g, PlantedFirst f) => plantedFirstText(
    nameOf(g.data.plants[f.plantId], f.plantId), g.labelFor(f.birdId));
