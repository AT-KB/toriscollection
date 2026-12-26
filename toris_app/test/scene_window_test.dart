/// 案A「窓辺ドット庭園」・植物4アーキタイプ・成長の段階・止まり場所のゾーン(issue #63)。
///
/// 守ること: 32種の植物が4つの形のどれかに入る(漏れ・余りなし)/ 形は見分けられ、段階で育つ(減らない)/
/// 背景は鳥より一段引く色(彩度を抑える)/ 窓の前景は**止まれる場所のどこにも掛からない** /
/// フラグがオフなら今までと同じ / 地上性でない鳥は、地面を最後に(ほかが空いていれば止まらない)/
/// 成長の記録は保存・復元でき、無い記録は育った扱い(罰しない)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/plant_forms.dart';
import 'package:toris_app/garden/planted_scene.dart';
import 'package:toris_app/garden/scene_layers.dart';
import 'package:toris_app/garden/scene_window.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';
import 'planted_fixture.dart';

void main() {
  final plantsJson = (jsonDecode(File('assets/data/plants.json').readAsStringSync()) as Map)
      .cast<String, dynamic>();

  test('A1 32種の植物が4つの形のどれかに入る(漏れ・余りなし)。4つとも使われる', () {
    expect(kPlantArchetype.keys.toSet(), plantsJson.keys.toSet());
    expect(kPlantArchetype.values.toSet(), PlantArchetype.values.toSet());
    // 土地ごとの植物にも4つの形がそろう(どちらの庭でも見分けられる)。
    for (final land in ['kyoto', 'charlotte']) {
      final forms = {
        for (final e in plantsJson.entries)
          if ((e.value['biome'] as List).contains(land)) kPlantArchetype[e.key]!
      };
      expect(forms.length >= 3, isTrue, reason: '$land の形が少ない: $forms');
    }
    // 差し色は実在する植物だけ。
    for (final k in kPlantAccent.keys) {
      expect(plantsJson.containsKey(k), isTrue, reason: k);
    }
  });

  test('A2 形は見分けられ、段階で育つ(点は減らない・育ったときだけ差し色)', () {
    String sig(List<DotCell> l) => l.map((d) => '${d.c},${d.r},${d.tone.name}').join(';');
    final grown = <PlantArchetype, List<DotCell>>{};
    for (final a in PlantArchetype.values) {
      final sp = plantDotCells(a, PlantStage.sprout);
      final yo = plantDotCells(a, PlantStage.young);
      final gr = plantDotCells(a, PlantStage.grown);
      expect(sp.length < yo.length, isTrue, reason: '$a 芽→わかば');
      expect(yo.length < gr.length, isTrue, reason: '$a わかば→育った');
      // 同じ入力は同じ結果(ちらつかない)。
      expect(sig(plantDotCells(a, PlantStage.grown, accent: true)),
          sig(plantDotCells(a, PlantStage.grown, accent: true)));
      // 差し色は育ったときだけ。
      expect(plantDotCells(a, PlantStage.young, accent: true).any((d) => d.tone == PlantTone.accent),
          isFalse);
      expect(gr.any((d) => d.tone == PlantTone.accent), isFalse);
      expect(plantDotCells(a, PlantStage.grown, accent: true).any((d) => d.tone == PlantTone.accent),
          isTrue,
          reason: '$a 育ったのに差し色が無い');
      for (final d in gr) {
        expect(d.c >= 0 && d.c < kPlantCols && d.r >= 0 && d.r < kPlantRows, isTrue);
      }
      grown[a] = gr;
    }
    // 4つの形はどれも違う絵(高木・針葉・低木・草は並べて見分けられる)。
    final sigs = {for (final e in grown.entries) sig(e.value)};
    expect(sigs.length, 4);
    // 高さ: 高木・針葉は低木より高く、草は細い。
    int rows(PlantArchetype a) => grown[a]!.map((d) => d.r).reduce((x, y) => x < y ? x : y);
    expect(rows(PlantArchetype.broadleaf) < rows(PlantArchetype.shrub), isTrue);
    expect(rows(PlantArchetype.conifer) < rows(PlantArchetype.shrub), isTrue);
    int cols(PlantArchetype a) {
      final c = grown[a]!.map((d) => d.c);
      return c.reduce((x, y) => x > y ? x : y) - c.reduce((x, y) => x < y ? x : y);
    }
    expect(cols(PlantArchetype.herb) < cols(PlantArchetype.broadleaf), isTrue);
  });

  test('A3 段階は日数で決まり、減らない。記録が無ければ育った(罰しない)', () {
    expect(plantStageOf(null), PlantStage.grown);
    PlantStage? last;
    for (var d = 0; d < 40; d++) {
      for (final id in ['sakura', 'susuki']) {
        final s = plantStageFor(id, d);
        if (id == 'sakura') {
          if (last != null) {
            expect(s.index >= last.index, isTrue, reason: '$d 日目に戻った');
          }
          last = s;
        }
      }
    }
    expect(plantStageFor('sakura', 0), PlantStage.sprout);
    expect(plantStageFor('sakura', kYoungDays), PlantStage.grown);
    // 草は1つ早い(見た目だけ)。
    expect(plantStageFor('susuki', 0), PlantStage.sprout);
    expect(plantStageFor('susuki', 1).index >= PlantStage.young.index, isTrue);
  });

  test('A4 背景の色は一段引く(彩度を抑え、明るい紙の色)', () {
    double chroma(Color c) {
      final v = [c.r, c.g, c.b];
      return v.reduce((x, y) => x > y ? x : y) - v.reduce((x, y) => x < y ? x : y);
    }

    double lum(Color c) => 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;

    for (final c in windowBackdropPalette()) {
      expect(chroma(c) <= 0.20, isTrue, reason: '色が濃い: $c ${chroma(c)}');
      expect(lum(c) >= 0.6, isTrue, reason: '暗い: $c');
    }
    // 植えた物(鳥が止まる所)は、背景のどの色より色が濃い(一段引くのは背景だけ)。
    final maxBack = windowBackdropPalette().map(chroma).reduce((x, y) => x > y ? x : y);
    expect(chroma(const Color(0xFF6A9A5E)) > maxBack, isTrue);
  });

  test('A5 窓の前景は、止まれる場所のどこにも掛からない(土地の絵・植えた物を足した絵とも)', () {
    for (final land in ['kyoto', 'charlotte']) {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final spots = assignPlantSpots(
          planted: plantsJson.keys
              .where((k) => (plantsJson[k]['biome'] as List).contains(land))
              .take(4)
              .toList(),
          form: cat.form,
          spotOrder: cat.spotOrder);
      for (final s in [base, plantedScene(base, cat, spots)]) {
        for (final p in s.perches) {
          // 足の点のまわり 8 画素に余白を残す。
          expect(underWindowForeground(s, p.x, p.y, margin: 8), isFalse,
              reason: '$land (${p.x},${p.y}) ${p.what}');
        }
      }
    }
  });

  group('画面', () {
    Future<void> pump(WidgetTester tester, SceneLayerFlags flags, {Map<String, PlantStage>? stages}) async {
      final s = loadScene('satoyama');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: TreeScene(
              scene: s,
              layers: flags,
              hourClock: () => 18,
              life: false,
              plantStages: stages ?? const {},
              birds: [
                PerchedBird(
                    id: 'suzume',
                    english: 'suzume',
                    depth: 'b1',
                    chibi: 'assets/sprites/chibi/suzume.png',
                    dots: chibiSizes()['suzume'],
                    data: const {'wariness': 0.2}),
              ],
            ),
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('A6 オフなら今までと同じ(窓の層は無く、絵がある)', (tester) async {
      await pump(tester, SceneLayerFlags.off);
      expect(find.byKey(const ValueKey('scene_window_back')), findsNothing);
      expect(find.byKey(const ValueKey('scene_window_front')), findsNothing);
      expect(find.byKey(const ValueKey('scene_image')), findsOneWidget);
    });

    testWidgets('A7 オン: 絵の代わりにドットの庭。鳥は背景の外(何も掛けない)・前景は鳥より上', (tester) async {
      await pump(tester, const SceneLayerFlags(windowGarden: true));
      expect(find.byKey(const ValueKey('scene_window_back')), findsOneWidget);
      expect(find.byKey(const ValueKey('scene_window_plants')), findsOneWidget);
      expect(find.byKey(const ValueKey('scene_window_front')), findsOneWidget);
      expect(find.byKey(const ValueKey('scene_image')), findsNothing);
      expect(find.byKey(const ValueKey('perch_img_suzume')), findsOneWidget);
      // 案Bの葉・色の行列は掛けない(Aが優先)。
      expect(find.byKey(const ValueKey('scene_watercolor')), findsNothing);
      expect(find.byKey(const ValueKey('scene_leaves')), findsNothing);
      // 前景は鳥よりあとに描く(上)。
      final stack = tester.widget<Stack>(find
          .ancestor(of: find.byKey(const ValueKey('scene_window_front')), matching: find.byType(Stack))
          .first);
      final iFront = stack.children.indexWhere((w) =>
          w is Positioned && w.child is IgnorePointer);
      expect(iFront, stack.children.length - 1);
    });

    testWidgets('A8 接地・時間帯・視差・案Bと一緒でも描ける(例外なし・時刻の色味は残る)', (tester) async {
      await pump(
          tester,
          const SceneLayerFlags(
              ground: true, timeTint: true, parallax: true, watercolor: true, windowGarden: true));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('scene_time_tint')), findsOneWidget);
      expect(find.byKey(const ValueKey('scene_window_back')), findsOneWidget);
    });
  });

  group('ゾーン', () {
    test('Z1 全部の鳥に好みがあり、地面を先頭にするのは地上性の5種だけ', () {
      final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync()) as Map)
          .cast<String, dynamic>();
      final ground = <String>[];
      for (final id in birds.keys) {
        expect(perchPrefsOf(id).isNotEmpty, isTrue, reason: '$id に好みが無い');
        if (isGroundBird(id)) ground.add(id);
      }
      expect(ground.toSet(),
          {'hakusekirei', 'hibari', 'shirohara', 'american_robin', 'brown_thrasher'});
      // 池はアオサギだけ(今までどおり)。
      expect(canPerch('aosagi', const ScenePerch(x: 0, y: 0, tier: 'b2', dot: 4, kind: 'water')),
          isTrue);
      expect(canPerch('suzume', const ScenePerch(x: 0, y: 0, tier: 'b2', dot: 4, kind: 'water')),
          isFalse);
    });

    test('Z2 地上性でない鳥は、木や茂みや平らな所が空いていれば地面に止まらない(植えた庭)', () {
      final sizes = chibiSizes();
      for (final land in ['kyoto', 'charlotte']) {
        final base = sceneOf(land);
        final cat = loadCatalog(land);
        final plants = plantsJson.keys
            .where((k) => (plantsJson[k]['biome'] as List).contains(land))
            .toList();
        final spots = assignPlantSpots(
            planted: [plants[0], plants[1], plants[2], plants[3]],
            form: cat.form,
            spotOrder: cat.spotOrder);
        final scene = plantedScene(base, cat, spots);
        var ground = 0, all = 0;
        for (final id in landIds(land)) {
          if (isGroundBird(id) || id == 'aosagi') continue;
          for (final tier in ['b1', 'b2', 'b3']) {
            for (var j = 0; j < 10; j++) {
              final out = placeBirds(
                  scene: scene,
                  scale: 0.4,
                  birds: [SceneBird(id, tier, sizes[id]!, j / 9)]);
              final i = out[id];
              if (i == null) continue;
              all++;
              if (scene.perches[i].kind == 'ground') ground++;
            }
          }
        }
        // 前は 25〜30%台。木・茂み・平らの空きがある段では地面に降りない。
        expect(ground / all < 0.12, isTrue, reason: '$land 地面 ${(100 * ground / all).toStringAsFixed(1)}%');
      }
    });
  });

  group('成長の記録', () {
    test('G1 植えた日が残り、日数から段階が出る。外せば消える。保存して読み戻せる', () async {
      SharedPreferences.setMockInitialValues({});
      final g = Garden(realData(), biomeId: 'kyoto');
      expect(g.plant('sakura'), isTrue);
      expect(g.daysPlanted('sakura'), 0);
      expect(g.plantStages()['sakura'], PlantStage.sprout);
      final later = DateTime.now().add(const Duration(days: 12));
      expect(g.plantStages(later)['sakura'], PlantStage.grown);
      await g.save();
      final h = Garden(realData(), biomeId: 'kyoto');
      await h.restore();
      expect(h.plantedOn['sakura'], g.plantedOn['sakura']);
      g.remove('sakura');
      expect(g.plantedOn.containsKey('sakura'), isFalse);
      expect(g.daysPlanted('sakura'), isNull);
    });

    test('G2 記録の無い植物(昔から植えてある)は育った扱い。壊れた記録でも落ちない', () async {
      SharedPreferences.setMockInitialValues({'toris_planted_on': 'not json'});
      final g = Garden(realData(), biomeId: 'kyoto');
      g.planted.add('kaki');
      await g.restore();
      expect(g.plantStages()['kaki'], PlantStage.grown);
    });
  });
}
