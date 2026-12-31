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

  /// 鳥がその植物の**どの部位**を食べるか(fruit / seed / nectar / bud)。分からない・虫を通すときは null
  /// (null のときは部位を言わない)。出典は `GardenData.parts`(`bird_plant_links.json` の part)。
  final String? part;
  const WhyLink(this.plantId, {this.insectId, this.part});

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
  if (bestPlant != null) {
    return WhyLink(bestPlant.id, part: g.data.parts['$birdId|${bestPlant.id}']);
  }
  if (bestInsect != null) {
    final eats = [...?w.insectLinks[bestInsect.id]]..sort();
    final plant = eats.firstWhere(g.planted.contains, orElse: () => eats.first);
    return WhyLink(plant, insectId: bestInsect.id);
  }
  return null;
}

/// いまの庭で、[birdId] が食べる虫が付いている植えた物(食物網の `birdLinks` × `insectLinks`)。
/// 庭の絵で、鳥をその植物に寄せるのに使う(CEO 2026-12-30)。つながりが無ければ空。
Set<String> insectPlantsOf(Garden g, String birdId) {
  final w = g.web;
  return {
    for (final l in w.birdLinks[birdId] ?? const <core.FoodLink>[])
      if (l.kind == 'insect')
        for (final p in w.insectLinks[l.id] ?? const <String>[])
          if (g.planted.contains(p)) p,
  };
}

/// つながりの言い方(文にする前の部品)。例: 「ナンテンにつく アブラムシ」「ナンテン」。
String _plantName(Garden g, String id) => nameOf(g.data.plants[id], id);
String _insectName(Garden g, String id) => nameOf(g.data.insects[id], id);

/// 部位の言い方(「実」「種」「蜜」「芽」)。未知・null は null(言わない)。
String? partWord(String? part, {bool? ja}) {
  final isJa = ja ?? L10n.lang.value == Lang.ja;
  final w = const {'fruit': ('実', 'fruit'), 'seed': ('種', 'seeds'), 'nectar': ('蜜', 'nectar'), 'bud': ('芽', 'buds')}[part];
  return w == null ? null : (isJa ? w.$1 : w.$2);
}

/// 植物名に部位を足した言い方。日本語「ナンテンの実」/ 英語「fruit of your Nandina」。部位が無ければ植物名だけ。
String _plantWithPart(String plant, String? part) {
  final w = partWord(part);
  if (w == null) return plant;
  return L10n.lang.value == Lang.ja ? '$plantの$w' : '$w of your $plant';
}

/// ポストカードの「なぜ来たか」一文。[here] = いま庭にいる鳥か。
/// つながりが無ければ null(**何も言わない**)。
String? whySentence(Garden g, String birdId, {required bool here}) {
  final l = whyLink(g, birdId);
  if (l == null) return null;
  final ja = L10n.lang.value == Lang.ja;
  final plant = _plantName(g, l.plantId);
  final insect = l.insectId == null ? null : _insectName(g, l.insectId!);
  if (ja) {
    final target = insect == null ? _plantWithPart(plant, l.part) : '$plantにつく$insect';
    return here
        ? (insect == null ? '$targetを食べに、来てくれました。' : '$targetを目当てに、来てくれました。')
        : (insect == null
            ? 'いまの庭では、$targetとつながっています。'
            : 'いまの庭では、$targetを通してつながっています。');
  }
  final target = insect == null ? plant : '$insect on your $plant';
  final eaten = _plantWithPart(plant, l.part);
  return here
      ? (insect == null
          ? (l.part == null ? 'It came to eat your $plant.' : 'It came to eat the $eaten.')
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

/// **来訪レシート**(issue #73)。「ナンテンの実を食べに、ヒヨドリが来ました。」のように、
/// 植えたもの → 食べたもの → 来た鳥 を1文で言う。来訪の記録(おかえりの板・朝の1枚)と図鑑で使う。
///
/// 根拠は [whyLink] と同じ食物網だけ(根拠の無い因果は書かない)。つながりが無ければ null(黙る)。
/// 来た理由の記録そのものは残していないので、「いまの庭で実際につながっているもの」から言う
/// (植栽プレビュー `birdsForPlant` と同じ食物網なので、プレビューで「来るかも」と出た鳥がレシートで同じ植物を言う)。
String? receiptSentence(Garden g, String birdId) {
  final l = whyLink(g, birdId);
  if (l == null) return null;
  final bird = nameOf(g.data.birds[birdId], birdId);
  final plant = _plantName(g, l.plantId);
  if (l.insectId != null) {
    final insect = _insectName(g, l.insectId!);
    return L10n.lang.value == Lang.ja
        ? '$plantにつく$insectを目当てに、$birdが来ました。'
        : '$bird came for the $insect on your $plant.';
  }
  return L10n.lang.value == Lang.ja
      ? '${_plantWithPart(plant, l.part)}を食べに、$birdが来ました。'
      : '$bird came to eat the ${_plantWithPart(plant, l.part)}.';
}

/// 因果を一目で見せる短い形。「🌳 ナンテン → 実 → ヒヨドリ」。図鑑の1ページ用。無ければ null。
String? receiptChain(Garden g, String birdId) {
  final l = whyLink(g, birdId);
  if (l == null) return null;
  final ja = L10n.lang.value == Lang.ja;
  final icon = '${g.data.plants[l.plantId]?['icon'] ?? '🌱'}';
  final plant = _plantName(g, l.plantId);
  final bird = nameOf(g.data.birds[birdId], birdId);
  final mid = l.insectId != null
      ? '🐛 ${_insectName(g, l.insectId!)}'
      : partWord(l.part, ja: ja);
  return [
    '$icon $plant',
    ?mid,
    '🐦 $bird',
  ].join(' → ');
}
