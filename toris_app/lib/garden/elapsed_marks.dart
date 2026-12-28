/// 「はじめて会ってから◯日」の節目(issue #118)。
///
/// **保存しない・書き込まない**。台帳の「はじめて会った日」(`Regular.firstDay`)と今日の日付から、
/// 到達済みの節目を**読むだけ**で出す。だから到達の瞬間に何も起きない(通知・ポップアップ・赤い印は無い)。
/// 次に図鑑を開いたとき、すでに過ぎている節目のカードが、静かにつくれるようになっているだけ。
///
/// 守ること:
///  - 数えるのは**経過日数**(はじめて会った日 → 今日)。来なかった日で数え直さない(ストリークではない)。
///  - 365日は固定(うるう年で揺らさない)。「1年」と呼んでよいが、判定は365日。
///  - はじめて会った日が記録に無い・壊れている個体は対象外(日付も節目も作らない)。
///  - 未到達の節目は返さない(カウントダウン・一覧・達成率の材料を作らない)。
///  - 節目の日は「はじめて会った日から数えた日」。**その日に鳥が来たとは言わない**。
///  - 確率・来訪・登録・たね・なかよしには触れない(読み取りだけ)。
///
/// 既存の「会えた日が◯日になった」(`days10/50/100`)は**来た日の数**で、これとは別物(経過日数ではない)。
library;

import '../i18n.dart';

/// 節目(経過日数)。4つ。
const List<int> kElapsedMarks = [10, 50, 100, 365];

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

DateTime? _parse(String? s) {
  if (s == null || !_ymd.hasMatch(s)) return null;
  final p = s.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p[2]);
  // 2月30日のような壊れた値は、ずれた日付にせず捨てる。
  if (d.year != p[0] || d.month != p[1] || d.day != p[2]) return null;
  return d;
}

String _fmt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 到達済みの節目1つ。[day] は「はじめて会った日 + [days] 日」(`yyyy-MM-dd`)。
class ElapsedMark {
  final int days;
  final String day;
  const ElapsedMark(this.days, this.day);
}

/// [firstDay](はじめて会った日)と [today] から、**到達済み**の節目だけを小さい順に返す。
/// 日付が無い・壊れている・今日より未来なら空(何も作らない)。
List<ElapsedMark> elapsedMarksOf(String? firstDay, DateTime today) {
  final f = _parse(firstDay);
  if (f == null) return const [];
  final t = DateTime.utc(today.year, today.month, today.day);
  final elapsed = t.difference(f).inDays;
  return [
    for (final m in kElapsedMarks)
      if (elapsed >= m) ElapsedMark(m, _fmt(f.add(Duration(days: m)))),
  ];
}

/// 「1年」の節目を、経過365日の計算日で**もう見せられる**か(issue #120)。
/// はじめて会った日があり、365日を過ぎているときだけ true。このとき、既存の `year1`(気づいた日の保存)は
/// **表示だけ**畳む(同じ節目を二重に並べない)。保存値は消さない・書き換えない。
/// はじめて会った日が無い・壊れている個体は false(`year1` の記録が残っていれば従来どおり見せる)。
bool year1ShownByElapsed(String? firstDay, DateTime today) =>
    elapsedMarksOf(firstDay, today).any((m) => m.days == 365);

bool get _ja => L10n.lang.value == Lang.ja;

/// 「はじめて会ってから100日」。365日だけ「(1年)」を添える。
String elapsedMarkText(int days) => _ja
    ? 'はじめて会ってから$days日${days == 365 ? '(1年)' : ''}'
    : '$days days since first meeting${days == 365 ? ' (1 year)' : ''}';

String elapsedCardEntryLabel() => _ja ? '📮 はじめて会ってからの日のカードをつくる' : '📮 Make a "days together" card';
String elapsedCardTitle() => _ja ? '📮 はじめて会ってからの日' : '📮 Days since first meeting';
String elapsedCardLine(String label, int days) => _ja
    ? '$labelに、はじめて会ってから$days日がたちました。'
    : 'It has been $days days since you first met $label.';
String elapsedCardDateLine(String date) => _ja ? '節目の日: $date' : 'Milestone day: $date';
String elapsedCardHonesty() => _ja
    ? 'はじめて会った日から数えた日です。この日に来たとは限りません。'
    : 'Counted from the day you first met. It does not mean they visited that day.';
String elapsedCardNote() => _ja
    ? '共有は、えらんだときだけ。しなくても、記録はなくなりません。'
    : 'Sharing is only if you choose. Your records stay either way.';
