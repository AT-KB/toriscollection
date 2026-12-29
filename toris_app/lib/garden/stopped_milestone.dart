/// 鳥の声で止めた朝の節目(issue #154)。7・30・100・365回目に止めた日を庭の歩みに1行。
/// 残り回数・進捗・達成率・連続は出さない(累計だけ。#148 と同じ線)。
///
/// **保存しない。** 元はネイティブの「止めた朝」台帳(`stopped_days`、止めるボタンを押した日の集合)だけ。
/// 日付の集合を昇順に並べた N 番目が「N回目に届いた日」と証明できるので、読むたびに導く
/// (新しい保存キーなし・移行なし・開き直しても増えない)。保存を始める前の朝は数えないので、
/// 過去の日付を作ることもない。読めない・旧ネイティブ・壊れた値のときは何も出さない。
library;

const List<int> kStoppedMilestones = [7, 30, 100, 365];

class StoppedMilestone {
  final int n;
  final String day;
  const StoppedMilestone(this.n, this.day);
}

final RegExp _ymdM = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 節目に届いた日(読むだけ)。[days] は渡された順に依らず、日付の形のものだけ重複なし昇順にして数える。
List<StoppedMilestone> stoppedMilestones(Iterable<String> days) {
  final sorted = (<String>{
    for (final d in days)
      if (_ymdM.hasMatch(d)) d,
  }).toList()
    ..sort();
  return [
    for (final n in kStoppedMilestones)
      if (sorted.length >= n) StoppedMilestone(n, sorted[n - 1]),
  ];
}

/// 事実だけ。「起きた」「がんばった」・残り・達成率は言わない。
String stoppedMilestoneText(int n, {required bool ja}) =>
    ja ? '鳥の声で止めた朝が、$n回になりました' : 'Mornings stopped with the birds reached $n';
