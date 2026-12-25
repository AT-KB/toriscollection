/// 最初の1羽をその場で迎える / 声が聞こえた / 植える前の関係プレビュー(issue #49)。
///
/// 3つとも**新しい生態の主張を作らない**。使うのは、すでに庭の到来確率が使っている食物網
/// (`core.buildFoodWeb`・`core.arrivalProbability`)だけ。つながりが無い鳥は、どこにも出ない。
///
///  - [Garden.welcomeFirstBird] — 初回の1回だけ、植えたものとつながる鳥を1羽、その場で迎える。
///    **来る鳥は到来確率 > 0 の鳥だけ**(確率で重みをつけて選ぶ)。つながる鳥が居なければ来させない。
///  - [hearVoices] — 来る前の「声が聞こえた」。図鑑に痕跡が残るだけで、来訪の確率や登録は変えない。
///  - [birdsForPlant] — 植える前に、その植物とつながる鳥(植栽画面のプレビュー)。
library;

import 'dart:math';

import 'package:toris_core/toris_core.dart' as core;

import 'garden_state.dart';

/// 最初の1羽を迎えたことの印([Garden.shownHints] に入れる。保存される)。
const String kFirstBirdHint = 'first_bird_landed';

/// 最初の1羽の結果。
class FirstBird {
  /// 来た鳥。null = つながる鳥が居ない(来させない)。
  final String? birdId;

  /// 来た鳥が、植えたもののどれとつながるか(`植物ID`)。「なぜ来たか」を言うため。
  final String? viaPlant;

  /// 植物ではなく、その植物につく虫を目当てに来たか。
  final bool viaInsect;
  const FirstBird(this.birdId, {this.viaPlant, this.viaInsect = false});
}

/// いまの庭(植えたもの・土地・今月)で**来られる鳥**(到来確率 > 0)とその確率。
/// 土地の鳥(`biome_pref`)だけ。`Garden.arrivalOf` と同じ式。
Map<String, double> comingBirds(Garden g) {
  final out = <String, double>{};
  for (final b in core.landBirds(g.biomeId, g.data.birds)) {
    final p = g.arrivalOf(b).probability;
    if (p > 0) out[b] = p;
  }
  return out;
}

extension FirstBirdGarden on Garden {
  /// 最初の1羽を迎える段階か。**初回だけ**: まだ図鑑が空・庭に鳥がおらず・一度も迎えていない・何か植えている。
  /// すでに遊んでいる人(図鑑がある)には出ない。
  bool get firstBirdDue =>
      discovered.isEmpty &&
      visiting.isEmpty &&
      planted.isNotEmpty &&
      !shownHints.contains(kFirstBirdHint);

  /// 植えた直後のその場で、最初の1羽を迎える。
  ///
  /// - 来る鳥は **植えたものと食物網でつながる鳥だけ**(到来確率 > 0)。確率が高い鳥ほど選ばれやすい。
  /// - つながる鳥が居ない(関係の無い植物だけ)ときは**来させない**。印は付けない(植え足せば、また迎えられる)。
  /// - 迎えたら図鑑に載り(`discovered`)、庭に居る(`visiting`)。**2羽目以降は今のペース**(この関数は1回きり)。
  /// - 数値(来訪確率・ペース)は何も変えない。足されるのは、最初の1羽が早く着くことだけ。
  FirstBird welcomeFirstBird(Random rng) {
    if (!firstBirdDue) return const FirstBird(null);
    final cand = comingBirds(this);
    if (cand.isEmpty) return const FirstBird(null);
    final ids = cand.keys.toList()..sort();
    final total = ids.fold<double>(0, (a, b) => a + cand[b]!);
    var x = rng.nextDouble() * total;
    var pick = ids.last;
    for (final id in ids) {
      x -= cand[id]!;
      if (x < 0) {
        pick = id;
        break;
      }
    }
    // どの植物とつながるか(食物網の辺。植物へ直接 / 虫を通して)。
    final links = web.birdLinks[pick] ?? const <core.FoodLink>[];
    String? via;
    var viaInsect = false;
    for (final l in links) {
      if (l.kind == 'plant' && planted.contains(l.id)) {
        via = l.id;
        viaInsect = false;
        break; // 直接食べる植物があれば、それを言う
      }
      if (l.kind == 'insect' && via == null) {
        final eats = web.insectLinks[l.id];
        if (eats != null && eats.isNotEmpty) {
          via = eats.first;
          viaInsect = true;
        }
      }
    }
    shownHints.add(kFirstBirdHint);
    discovered.add(pick);
    heard.remove(pick);
    visiting.add(pick);
    final n = pickVisitor(pick, rng);
    if (n != null) visitingName[pick] = n;
    lastFirstTimers
      ..clear()
      ..add(pick);
    // 会った日数(今日の1回目)。`catchUp` と同じ数え方。
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    if (lastMetDay[pick] != today) {
      lastMetDay[pick] = today;
      birdDays[pick] = (birdDays[pick] ?? 0) + 1;
      if (birdDays[pick] == 1) firstMetDay.putIfAbsent(pick, () => today);
    }
    return FirstBird(pick, viaPlant: via, viaInsect: viaInsect);
  }
}

/// 声が聞こえた(1段目)。留守のコマ [ticks] が進んだあとに呼ぶ。
///
/// - 対象は**いま来られる鳥**(到来確率 > 0 = 植えたものとつながる)で、**まだ姿を見ていない**鳥だけ。
/// - 1回に聞こえるのは最大1羽。確率は `min(0.35, 到来確率 × コマ数 × 0.5)`(来訪より少し控えめ)。
/// - **図鑑の登録・来訪・観察回数は変えない**。痕跡 [Garden.heard] に入るだけ。姿を見たら(来たら)外れてカラー登録になる。
/// - 失敗・罰は無い。聞こえなくても何も減らない。
List<String> hearVoices(Garden g, int ticks, Random rng) {
  if (ticks <= 0) return const [];
  final cand = comingBirds(g)
    ..removeWhere((b, _) => g.discovered.contains(b) || g.visiting.contains(b));
  final ids = cand.keys.toList()..sort();
  for (final b in ids) {
    final chance = min(0.35, cand[b]! * ticks * 0.5);
    if (rng.nextDouble() < chance) {
      final isNew = g.heard.add(b);
      return isNew ? [b] : const [];
    }
  }
  return const [];
}

/// 植える前の関係プレビュー: この植物を**植えたとき**につながる鳥(確率の高い順)。
///
/// 食物網を「この1本だけ植えた庭」で組んで、土地の鳥のうち到来確率 > 0 の鳥を返す
/// (`Garden.web` と同じ組み方なので、庭の判定とずれない)。気温が合わない植物・
/// 食べる鳥が居ない植物は空。ほかの植物との組み合わせの効果は、ここでは言わない。
List<String> birdsForPlant(Garden g, String plantId) {
  final w = core.buildFoodWeb(
    plantedPlants: [plantId],
    biomeId: g.biomeId,
    month: g.month,
    plantsData: g.data.plants,
    insectsData: g.data.insects,
    birdsData: g.data.birds,
    biomes: g.data.biomes,
    seasonOffset: g.data.seasonOffset,
  );
  final scored = <String, double>{};
  for (final b in core.landBirds(g.biomeId, g.data.birds)) {
    final p = core
        .arrivalProbability(
            birdId: b,
            web: w,
            biomeId: g.biomeId,
            birdsData: g.data.birds,
            raptors: g.chain.raptors)
        .probability;
    if (p > 0) scored[b] = p;
  }
  final ids = scored.keys.toList()
    ..sort((a, b) {
      final c = scored[b]!.compareTo(scored[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return ids;
}
