/// ニッチ表示(層 × 資源)の試作(issue #71)。**既存データから言える範囲だけ**。根拠の無いタグは付けない。
///
/// - 層: 見た目の4分類(`kPlantArchetype`)から 高木・低木・草花/地被。名前に「水田」がある物は水辺。
///   **つる**は32種に根拠のあるものが無いので出さない(ノイバラは「つる」と言い切れない)。
/// - 資源: **鳥が食べる**(`birds.json` の `eats_plants`。実か種かは区別しない)の羽数、
///   **虫の宿主**(`insects.json` の `eats_plants`)の種数。**蜜・隠れ家・巣材**はデータが無いので出さない。
library;

import 'package:toris_core/toris_core.dart' as core;

import 'garden_state.dart' show Garden;
import 'plant_forms.dart';

enum NicheLayer { tree, shrub, herb, water }

/// 層(根拠: 見た目の分類、または名前の「水田」)。
NicheLayer nicheLayerOf(String plantId, Map<String, dynamic> plants) {
  final name = (plants[plantId]?['name'] as String?) ?? '';
  if (name.contains('水田')) return NicheLayer.water;
  return switch (kPlantArchetype[plantId]) {
    PlantArchetype.broadleaf || PlantArchetype.conifer => NicheLayer.tree,
    PlantArchetype.shrub => NicheLayer.shrub,
    PlantArchetype.herb => NicheLayer.herb,
    null => NicheLayer.shrub,
  };
}

String nicheLayerKey(NicheLayer l) => switch (l) {
  NicheLayer.tree => 'Tree',
  NicheLayer.shrub => 'Shrub',
  NicheLayer.herb => 'Herb / groundcover',
  NicheLayer.water => 'Water',
};

/// この植物を食べる鳥の数(その土地の鳥 [landBirds] のうち)。
int birdsEating(
  String plantId,
  Iterable<String> landBirds,
  Map<String, dynamic> birds,
) {
  var n = 0;
  for (final b in landBirds) {
    final e = (birds[b]?['eats_plants'] as List?) ?? const [];
    if (e.contains(plantId)) n++;
  }
  return n;
}

/// この植物を食べる虫(宿主にする虫)の数。
int insectHosts(String plantId, Map<String, dynamic> insects) {
  var n = 0;
  for (final v in insects.values) {
    final e = ((v as Map)['eats_plants'] as List?) ?? const [];
    if (e.contains(plantId)) n++;
  }
  return n;
}

/// 庭 [g] の土地での、植物 [plantId] の(層、食べる鳥の数、虫の宿主の数)。
(NicheLayer, int, int) nicheOfPlant(Garden g, String plantId) => (
      nicheLayerOf(plantId, g.data.plants),
      birdsEating(plantId, core.landBirds(g.biomeId, g.data.birds), g.data.birds),
      insectHosts(plantId, g.data.insects),
    );
