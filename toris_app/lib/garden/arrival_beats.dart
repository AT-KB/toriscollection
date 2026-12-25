/// 声→着地の2コマ(issue #51)と、おかえりの「知っている顔の一文」。
///
/// **到来の仕組みは1行も変えない。** 鳥が来るか・誰が来るか・図鑑の登録は、これまでどおり
/// `Garden.catchUp`(`core.evolveWhileAway`)が決める。ここは**もう起きた来訪の見せ方**だけを決める:
///
///  - 1コマ目「♪ 声が聞こえます…」(シルエット)→ 2コマ目「着地」(カラー・名前)。
///  - **長さは来訪の重さで変える**: 新種(初回を含む)は丁寧に([kFullBeatMs])、
///    知っている鳥が1羽だけなら短く([kShortBeatMs])、何羽もいれば省く(待たせない)。
///  - 1回に2コマにするのは**1羽だけ**。タップでいつでも飛ばせる。来なかった回には何も出ない
///    (見逃し・失敗の体験は作らない)。
///  - 言い方は「来ていました」。留守のうちに起きたことを、いま知らせる形(リアルタイムの予告ではない)。
///  - 一文は**実際に起きた来訪・庭にいる顔・鳥のデータ(description)だけ**から組む。でっち上げない。
library;

import '../i18n.dart';
import 'garden_state.dart';
import 'popups.dart';

/// 新種のときの1コマ目の長さ(ミリ秒)。声は3秒ほど鳴らす(消音でもシルエットと文言で伝わる)。
const int kFullBeatMs = 2400;

/// 知っている鳥が1羽だけのときの1コマ目の長さ(声は鳴らさない)。
const int kShortBeatMs = 800;

/// 声を鳴らす秒数(新種のときだけ)。
const double kBeatVoiceSeconds = 3;

enum BeatKind { none, short, full }

/// 来訪の見せ方。[birdId] の鳥だけ2コマにする。
class ArrivalBeat {
  final BeatKind kind;
  final String? birdId;
  const ArrivalBeat(this.kind, this.birdId);

  static const ArrivalBeat none = ArrivalBeat(BeatKind.none, null);

  /// 1コマ目の長さ。none は 0。
  int get firstFrameMs => switch (kind) {
        BeatKind.full => kFullBeatMs,
        BeatKind.short => kShortBeatMs,
        BeatKind.none => 0,
      };

  /// 声を鳴らすか(新種だけ。ラジオが鳴っているときは呼び出し側が鳴らさない)。
  bool get withVoice => kind == BeatKind.full;
}

/// 留守のあいだの来訪から、2コマにする1羽を決める。
/// - 新種(図鑑に新しく載った)がいれば、最初の1羽を丁寧に。
/// - いなければ、来た鳥がちょうど1羽のときだけ短く。2羽以上の知っている鳥は省く。
ArrivalBeat planArrivalBeat(List<MetBird> arrivals) {
  if (arrivals.isEmpty) return ArrivalBeat.none;
  for (final a in arrivals) {
    if (a.first) return ArrivalBeat(BeatKind.full, a.id);
  }
  if (arrivals.length == 1) return ArrivalBeat(BeatKind.short, arrivals.single.id);
  return ArrivalBeat.none;
}

/// 鳥のデータ(description)の最初の一文。無ければ null。
String? _charm(Garden g, String id) {
  final m = g.data.birds[id] as Map?;
  if (m == null) return null;
  final ja = L10n.lang.value == Lang.ja;
  final s = '${(ja ? m['description'] : (m['description_en'] ?? m['description'])) ?? ''}'
      .trim();
  if (s.isEmpty) return null;
  final cut = ja ? s.indexOf('。') : s.indexOf('. ');
  if (cut < 0) return s;
  return s.substring(0, cut + 1);
}

/// 鳥のデータの魅力の一文(ホームウィジェットでも使う)。無ければ null。
String? birdCharm(Garden g, String id) => _charm(g, id);

/// 「おかえり」の板に出す、**知っている顔の一文**。出せる事実が無ければ null。
///
/// 使う事実(どれも実際に起きたこと):
///  1. 知っている鳥が留守のうちに来ていた → 「○○がまた来てくれていました。{その鳥の魅力(description の一文目)}」。
///     会えた日数が2日以上なら「(会えた日 n日目)」を添える(`birdDays` の実数)。
///  2. 新種はいないが、いま庭に知っている鳥がいる → 「○○が、まだ庭にいます。」/ 2羽以上なら
///     「○○と△△が、いっしょに庭にいます。」(いま同じ庭にいることは事実。やっていた行動は言わない)。
/// 鳥同士の関係(寄り添い・追い払い)は、庭で実際に起きたと記録していないので言わない。
String? familiarLine(Garden g, List<MetBird> arrivals) {
  final ja = L10n.lang.value == Lang.ja;
  String name(String id) => g.labelFor(id);
  final known = [for (final a in arrivals) if (!a.first) a.id];
  if (known.isNotEmpty) {
    // 会えた日が多い顔を先に(なじみを大事にする)。同数なら来た順。
    final id = known.reduce(
        (a, b) => (g.birdDays[b] ?? 0) > (g.birdDays[a] ?? 0) ? b : a);
    final days = g.birdDays[id] ?? 0;
    final charm = _charm(g, id);
    final dayNote = days >= 2
        ? (ja ? '(会えた日 $days日目)' : ' (day $days of meeting)')
        : '';
    if (ja) {
      return '${name(id)}がまた来てくれていました。${charm ?? ''}$dayNote';
    }
    return '${name(id)} had come by again.${charm == null ? '' : ' $charm'}$dayNote';
  }
  final here = [for (final b in g.visiting) if (g.discovered.contains(b)) b];
  if (here.isEmpty) return null;
  if (here.length == 1) {
    return ja
        ? '${name(here.first)}が、まだ庭にいます。'
        : '${name(here.first)} is still in your garden.';
  }
  return ja
      ? '${name(here[0])}と${name(here[1])}が、いっしょに庭にいます。'
      : '${name(here[0])} and ${name(here[1])} are in your garden together.';
}
