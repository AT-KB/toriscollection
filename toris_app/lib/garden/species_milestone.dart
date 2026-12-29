/// 庭に来てくれた種の節目(issue #140)。5・10・15・20・25・30種目に達した日を庭の歩みに1行。
/// 分母・達成率・残り数・現在の種数は出さない(収集タスクにしない・追い立てない)。
///
/// **保存しない。** 元は既存の台帳 `Garden.firstMetDay`(種ごとの初めて会った日)と `birdDays` だけで、
/// 読むたびに導く(新しい保存キーなし・移行なし・開き直しても増えない・GardenLog の600件回転と無関係)。
/// 順序が証明できる分だけ導く:
///  - 日付のある種は、日付の記録を持ち始めた後に初めて会った種だけ(`catchUp` が `birdDays==1` のときだけ書く)。
///  - 日付の無い種(記録を持つ前に会っていた)は、日付のある種より**必ず前**に会っている。
/// よって、日付なしが u 種あるとき、N 種目の日は N>u のときだけ「日付のある種を日付順に並べた (N-u) 番目」の日。
/// N≤u の節目は日がわからないので作らない(推測しない)。
library;

import 'garden_state.dart';

const List<int> kSpeciesMilestones = [5, 10, 15, 20, 25, 30];

class SpeciesMilestone {
  final int n;
  final String day;
  const SpeciesMilestone(this.n, this.day);
}

final RegExp _ymdS = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 節目に達した日(読むだけ)。同じ日に複数の節目を跨いだら、跨いだ節目ごとに1行。
List<SpeciesMilestone> speciesMilestones(Garden g) {
  final dated = <String>[];
  var undated = 0;
  for (final e in g.birdDays.entries) {
    if (e.value <= 0) continue;
    final d = g.firstMetDay[e.key];
    if (d != null && _ymdS.hasMatch(d)) {
      dated.add(d);
    } else {
      undated++;
    }
  }
  dated.sort();
  final out = <SpeciesMilestone>[];
  for (final n in kSpeciesMilestones) {
    final i = n - undated - 1;
    if (i < 0) continue; // 日付の無い種のなかで届いた節目: 日がわからない
    if (i >= dated.length) break; // まだ届いていない
    out.add(SpeciesMilestone(n, dated[i]));
  }
  return out;
}

/// 事実だけ。珍しさ・感情・「あと○種」は言わない。
String speciesMilestoneText(int n, {required bool ja}) =>
    ja ? '庭に来てくれた鳥が$n種目になりました' : 'The garden has now been visited by $n bird species';
