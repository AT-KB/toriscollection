/// 週の手紙の「生態レポート」部分(issue #73): 今週の因果のハイライトと、次の一手。
///
/// 守ること:
///  - **ハイライトは、その週に実際に来た鳥**(記録 `WeekLetter.visited`)だけから選ぶ。因果の文は
///    `receiptSentence`(食物網でつながるときだけ)。つながりが無ければ何も言わない。
///  - **次の一手は提案**。「来るかもしれません」と言い、約束しない。まだ会っていない鳥は**名前を明かさず数だけ**
///    (図鑑の「???」と同じ)。選び方は、植えられる植物のうち、まだ会っていない鳥につながる数が多いもの
///    (`birdsForPlant` = 植栽プレビューと同じ食物網)。**来訪の確率・たねの値段には触れない**。
///  - 採点・連続日数・「やっていない」の表示は無い。読まなくても何も失わない。
library;

import '../i18n.dart';
import 'attachment.dart';
import 'first_bird.dart' show birdsForPlant;
import 'garden_state.dart';
import 'why_came.dart';

/// 今週の因果のハイライト(1つ)。推しが来ていれば推しを、なければ来た順で最初の、つながりのある鳥。無ければ null。
({String bird, String sentence})? weekHighlight(Garden g, WeekLetter l) {
  final order = [
    if (g.favorite != null && l.visited.contains(g.favorite)) g.favorite!,
    ...l.visited,
  ];
  for (final b in order) {
    if (!g.data.birds.containsKey(b)) continue;
    final s = receiptSentence(g, b);
    if (s != null) return (bird: b, sentence: s);
  }
  return null;
}

/// 次の一手(植えると、まだ会っていない鳥が来るかもしれない植物を1つ)。庭がいっぱい・該当なしなら null。
({String plant, int fresh})? nextStep(Garden g) {
  if (g.planted.length >= g.maxPlants) return null;
  String? best;
  var bestFresh = 0;
  for (final p in g.availablePlants) {
    if (g.planted.contains(p)) continue;
    final fresh = birdsForPlant(g, p)
        .where((b) => !(g.discovered.contains(b) || (g.observed[b] ?? 0) > 0))
        .length;
    if (fresh > bestFresh || (fresh == bestFresh && fresh > 0 && p.compareTo(best!) < 0)) {
      best = p;
      bestFresh = fresh;
    }
  }
  return best == null ? null : (plant: best, fresh: bestFresh);
}

/// 手紙に添える段落(生態レポート)。無ければ空。
List<String> ecoParagraphs(Garden g, WeekLetter l) {
  final out = <String>[];
  final h = weekHighlight(g, l);
  if (h != null) {
    out.add(L10n.lang.value == Lang.ja ? '🌿 今週のつながり\n${h.sentence}' : '🌿 This week\'s connection\n${h.sentence}');
  }
  final n = nextStep(g);
  if (n != null) {
    final plant = nameOf(g.data.plants[n.plant], n.plant);
    out.add(L10n.lang.value == Lang.ja
        ? '🌱 次の一手\n$plantを植えると、まだ会っていない鳥(${n.fresh}種)が来るかもしれません。'
        : '🌱 A next step\nPlant $plant, and ${n.fresh} bird${n.fresh == 1 ? '' : 's'} you have not met may come.');
  }
  return out;
}
