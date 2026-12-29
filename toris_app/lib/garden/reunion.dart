/// 久しぶりに会えた常連さんの一文(issue #136)。来訪の板の、その鳥の行にだけ出す。
///
/// **事実(会えた日の間隔)までしか言わない。** 「○○とは、○日ぶりに会えました」。
/// 待っていた・寂しかった・会えなかった理由(渡り・季節)は言わない。開かなかった日々を責めない。
/// 条件は全部、既存の記録から導く(新しい保存キーは作らない・過去分を作らない):
///  - 今回の開いた回で**実際に来た**(`lastArrivals`)常連さん(`book.regs`)。
///  - 前回会えた日の実記録がある(`lastMetDay` が更新される直前の値 = `lastPrevMet`)。
///    記録の無い旧セーブ・初めて会う鳥は出さない。
///  - 今日との差が [kReunionDays](30)日以上。
///  - 複数当てはまるときは、間隔が長い順 → 鳥ID順で1羽だけ(決定的)。
/// 読むだけ。確率・状態・保存には触れない。
library;

import '../i18n.dart';
import 'attachment.dart' show dayKeyOf;
import 'garden_state.dart';

/// 久しぶりと呼ぶ日数。1週間程度は通常の揺らぎ。30日は季節の移り変わりを感じる長さ。
const int kReunionDays = 30;

class Reunion {
  final String birdId;
  final int days;
  const Reunion(this.birdId, this.days);
}

int _dayNum(String ymd) {
  final p = ymd.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]).millisecondsSinceEpoch ~/ 86400000;
}

/// 条件を満たす全員(間隔が長い順 → 鳥ID順)。台帳(庭の歩み)用(#138)。
List<Reunion> reunionsFor(Garden g, Iterable<String> arrivals, {String? today}) {
  final t = today ?? dayKeyOf(DateTime.now());
  final cands = <Reunion>[];
  for (final b in arrivals) {
    if (!g.data.birds.containsKey(b) || !g.book.regs.containsKey(b)) continue;
    final prev = g.lastPrevMet[b];
    if (prev == null) continue;
    final d = _dayNum(t) - _dayNum(prev);
    if (d < kReunionDays) continue;
    cands.add(Reunion(b, d));
  }
  cands.sort((a, c) {
    final k = c.days.compareTo(a.days);
    return k != 0 ? k : a.birdId.compareTo(c.birdId);
  });
  return cands;
}

/// 条件を満たす1羽。無ければ null。[arrivals] は板に出る来訪(順序は問わない)。
Reunion? reunionVisit(Garden g, Iterable<String> arrivals, {String? today}) {
  final c = reunionsFor(g, arrivals, today: today);
  return c.isEmpty ? null : c.first;
}

/// 板に出す一文。鳥の呼び名は既存の名前表示(`Garden.labelFor`)に従う。
String reunionSentence(Garden g, Reunion r) =>
    reunionText(g.labelFor(r.birdId), r.days);

/// 板に出す再会の一文の選び方。#132(植えてから初めて来た日)の一文がある日は出さない
/// (1日に板の一文は1つだけ。#132 は一生に一度の出来事なので優先する)。
Reunion? reunionForBoard(Garden g, Iterable<String> arrivals,
        {required bool plantedFirstShown, String? today}) =>
    plantedFirstShown ? null : reunionVisit(g, arrivals, today: today);
