/// 「なぜ来たか」(issue #53)。図鑑の1行と、ポストカードの一文に使う。
///
/// **新しい生態の主張を作らない。** 使うのは、庭の到来確率がすでに使っている食物網
/// (`Garden.web` の `birdLinks` / `insectLinks`。GloBI ベースのデータ)だけ。
/// つながりが無い鳥には、**何も言わない**(でっち上げない)。
///
/// 正直さの線(原則4):
///  - 「いま庭にいる」鳥は「〜を目当てに来てくれました」と言う(いまの庭で実際につながっているので)。
///  - 庭にいない鳥(図鑑にだけいる)は、過去の来訪の理由は記録していないので
///    「いまの庭では〜とつながっています」と、**いまの事実**だけを言う。
///  - いまの庭に何もつながりが無い鳥は、種として好むもの(`birdProfile` の likes)を
///    「好きなもの」として言う。「来た理由」とは言わない。
library;

import 'package:toris_core/toris_core.dart' as core;

import '../i18n.dart';
import 'garden_state.dart';

/// いまの庭で、その鳥とつながっている植物(と、あれば虫)。
class WhyLink {
  /// 植えている植物のID(どの植物とつながるか)。
  final String plantId;

  /// 植物そのものではなく、その植物につく虫を通してつながるときの虫のID。null = 植物を直接食べる。
  final String? insectId;
  const WhyLink(this.plantId, {this.insectId});

  bool get viaInsect => insectId != null;
}

/// いまの庭で [birdId] とつながる植物(直接食べる植物を優先。無ければ虫を通して)。
/// つながりが無ければ null。重みの大きい順で決める(同じ庭なら毎回同じ答え)。
WhyLink? whyLink(Garden g, String birdId) {
  final w = g.web;
  final links = w.birdLinks[birdId] ?? const <core.FoodLink>[];
  core.FoodLink? bestPlant;
  core.FoodLink? bestInsect;
  for (final l in links) {
    if (l.kind == 'plant' && g.planted.contains(l.id)) {
      if (bestPlant == null ||
          l.weight > bestPlant.weight ||
          (l.weight == bestPlant.weight && l.id.compareTo(bestPlant.id) < 0)) {
        bestPlant = l;
      }
    } else if (l.kind == 'insect') {
      final eats = w.insectLinks[l.id];
      if (eats == null || eats.isEmpty) continue;
      if (bestInsect == null ||
          l.weight > bestInsect.weight ||
          (l.weight == bestInsect.weight && l.id.compareTo(bestInsect.id) < 0)) {
        bestInsect = l;
      }
    }
  }
  if (bestPlant != null) return WhyLink(bestPlant.id);
  if (bestInsect != null) {
    final eats = [...?w.insectLinks[bestInsect.id]]..sort();
    final plant = eats.firstWhere(g.planted.contains, orElse: () => eats.first);
    return WhyLink(plant, insectId: bestInsect.id);
  }
  return null;
}

/// つながりの言い方(文にする前の部品)。例: 「ナンテンにつく アブラムシ」「ナンテン」。
String _plantName(Garden g, String id) => nameOf(g.data.plants[id], id);
String _insectName(Garden g, String id) => nameOf(g.data.insects[id], id);

/// ポストカードの「なぜ来たか」一文。[here] = いま庭にいる鳥か。
/// つながりが無ければ null(**何も言わない**)。
String? whySentence(Garden g, String birdId, {required bool here}) {
  final l = whyLink(g, birdId);
  if (l == null) return null;
  final ja = L10n.lang.value == Lang.ja;
  final plant = _plantName(g, l.plantId);
  final insect = l.insectId == null ? null : _insectName(g, l.insectId!);
  if (ja) {
    final target = insect == null ? plant : '$plantにつく$insect';
    return here
        ? (insect == null ? '$targetを食べに、来てくれました。' : '$targetを目当てに、来てくれました。')
        : (insect == null
            ? 'いまの庭では、$targetとつながっています。'
            : 'いまの庭では、$targetを通してつながっています。');
  }
  final target = insect == null ? plant : '$insect on your $plant';
  return here
      ? (insect == null
          ? 'It came to eat your $plant.'
          : 'It came for the $target.')
      : (insect == null
          ? 'In your garden, it is linked to your $plant.'
          : 'In your garden, it is linked through the $target.');
}

/// 図鑑の1行。つながりが無いときは、種として好むものを「好きなもの」として言う
/// (来た理由とは言わない)。何も無ければ null。
String? whyDexLine(Garden g, String birdId) {
  final ja = L10n.lang.value == Lang.ja;
  final here = g.visiting.contains(birdId);
  final s = whySentence(g, birdId, here: here);
  if (s != null) return s;
  final b = (g.data.birds[birdId] as Map?)?.cast<String, dynamic>();
  if (b == null) return null;
  final prof = core.buildBirdProfile(
    birdId: birdId,
    bird: b,
    plants: g.data.plants,
    insects: g.data.insects,
    biomes: g.data.biomes,
    predatorsData: g.data.predators,
  );
  final names = <String>[
    for (final l in prof.likes.take(2))
      l.kind == 'plant' ? _plantName(g, l.id) : _insectName(g, l.id),
  ];
  if (names.isEmpty) return null;
  return ja
      ? '好きなもの: ${names.join('・')}(いまの庭には無いもの)'
      : 'Likes: ${names.join(', ')} (not in your garden now)';
}
