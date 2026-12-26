/// 止まり場所の見直し(issue #63)の前後を測る道具。`flutter test tool/perch_zone_share_test.dart`。
///
/// 土地ごとに、鳥1羽ずつ・3つの段・ゆらぎ 0〜1 の20通りで [placeBirds] を回し、
/// 「地面(ground)に止まった割合」を数える。庭が空のとき(土地の絵だけ)と、
/// 木・低木・草を4つ植えたときの両方。数字(来訪・登録)には触れない。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/planted_scene.dart';

import '../test/garden_scene_fixture.dart';
import '../test/planted_fixture.dart';

const _plantSets = {
  'kyoto': ['sakura', 'kaki', 'nanten', 'susuki'],
  'charlotte': ['white_oak', 'dogwood', 'beautyberry', 'sunflower'],
};

Map<String, double> _share(GardenSceneData scene, String land) {
  final sizes = chibiSizes();
  final kinds = <String, int>{};
  var n = 0;
  final perBird = <String, List<int>>{};
  for (final id in landIds(land)) {
    final bird = birdsJson[id] as Map<String, dynamic>;
    final likes = eatsPlantsOf(bird);
    for (final tier in ['b1', 'b2', 'b3']) {
      for (var j = 0; j < 20; j++) {
        final out = placeBirds(
          scene: scene,
          scale: 0.4,
          birds: [SceneBird(id, tier, sizes[id]!, j / 19, likes: likes)],
        );
        final i = out[id];
        if (i == null) continue;
        final k = scene.perches[i].kind;
        kinds[k] = (kinds[k] ?? 0) + 1;
        n++;
        (perBird[id] ??= [0, 0])[1]++;
        if (k == 'ground') perBird[id]![0]++;
      }
    }
  }
  final out = {for (final e in kinds.entries) e.key: e.value / n};
  final ground = [
    for (final e in perBird.entries)
      if (e.value[0] / e.value[1] > 0.5) e.key
  ]..sort();
  stdout.writeln('  地面が半分を超える鳥(${ground.length}種): ${ground.join(' ')}');
  return out;
}

void main() {
  for (final land in ['kyoto', 'charlotte']) {
    test('地面の割合 $land', () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      stdout.writeln('== $land 庭が空(絵だけ)');
      final a = _share(base, land);
      stdout.writeln('  ${a.entries.map((e) => '${e.key} ${(e.value * 100).toStringAsFixed(1)}%').join(' / ')}');
      final spots = assignPlantSpots(
          planted: _plantSets[land]!, form: cat.form, spotOrder: cat.spotOrder);
      final planted = plantedScene(base, cat, spots);
      stdout.writeln('== $land 4つ植えた');
      final b = _share(planted, land);
      stdout.writeln('  ${b.entries.map((e) => '${e.key} ${(e.value * 100).toStringAsFixed(1)}%').join(' / ')}');
    });
  }
}
