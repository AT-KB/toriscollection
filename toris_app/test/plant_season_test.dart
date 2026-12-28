/// 植物の季節の姿(蕾・花・実・紅葉・冬)とニッチ表示の試作(issue #71)。
///
/// 守ること: 表は嘘を言わない(常緑は冬に枯れない・「花」の月には花の色が、「実」の月には実の色がある)/
/// 季節の姿を付けない植物は理由つきで分けてある(32種で過不足なし)/ 点の一覧は決まっていてちらつかない /
/// 案A・案Bの両方で12か月とも描ける / **見た目だけ**(来訪・食物網・保存に触れない)/ 既定オフ。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/plant_forms.dart';
import 'package:toris_app/garden/plant_niche.dart';
import 'package:toris_app/garden/plant_season.dart';
import 'package:toris_app/garden/planted_scene.dart';
import 'package:toris_app/garden/scene_layers.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_core/toris_core.dart' as core;

import 'garden_scene_fixture.dart';
import 'planted_fixture.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final plants = _j('plants');
  final birds = _j('birds');
  final insects = _j('insects');

  test('S1 32種は「季節の姿あり」か「付けない(理由つき)」のどちらか。過不足なし', () {
    final withSeason = kPlantPhenology.keys.toSet();
    final excluded = kSeasonExcluded.keys.toSet();
    expect(withSeason.intersection(excluded), isEmpty);
    expect(withSeason.union(excluded), plants.keys.toSet());
    for (final e in kSeasonExcluded.entries) {
      expect(e.value.length > 10, isTrue, reason: '${e.key} の理由が無い');
    }
    // 付けない2種はどちらも常緑の針葉樹(季節で見た目が変わらない)。
    for (final k in excluded) {
      expect(kPlantArchetype[k], PlantArchetype.conifer);
    }
  });

  test('S2 表は嘘を言わない: 12文字・常緑は冬に枯れない・花の月には花の色・実の月には実の色・紅葉の月には秋の色', () {
    const evergreen = {'nanten', 'camellia', 'sazanka', 'magnolia', 'sweetbay', 'red_cedar'};
    for (final e in kPlantPhenology.entries) {
      final p = e.value;
      expect(p.months.length, 12, reason: e.key);
      expect(RegExp(r'^[dbfgrcR]{12}$').hasMatch(p.months), isTrue, reason: e.key);
      for (var m = 1; m <= 12; m++) {
        final s = p.at(m);
        if (s == SeasonState.bloom) expect(p.bloom, isNotNull, reason: '${e.key} $m月の花');
        if (s == SeasonState.fruit || s == SeasonState.fruitBare) {
          expect(p.fruit, isNotNull, reason: '${e.key} $m月の実');
        }
        if (s == SeasonState.colour) expect(p.autumn, isNotNull, reason: '${e.key} $m月の紅葉');
        if (evergreen.contains(e.key)) {
          expect(s != SeasonState.dormant && s != SeasonState.colour && s != SeasonState.fruitBare,
              isTrue,
              reason: '${e.key}(常緑)が $m月に $s');
        }
      }
      // 「葉が落ちて実だけ」は、その前に実の月がある(いきなり実が付かない)。
      if (p.months.contains('R')) expect(p.months.contains('r'), isTrue, reason: e.key);
      // 1年に、少なくとも1つ「緑」か「花」か「実」がある(一年じゅう枯れ・休みではない)。
      expect(p.months.split('').any((c) => 'gfr'.contains(c)), isTrue, reason: e.key);
    }
    // いくつかは、広く知られた時期どおり(目印)。
    expect(seasonStateOf('sakura', 4), SeasonState.bloom);
    expect(seasonStateOf('ume', 2), SeasonState.bloom);
    expect(seasonStateOf('momiji', 11), SeasonState.colour);
    expect(seasonStateOf('kaki', 10), SeasonState.fruit);
    expect(seasonStateOf('kaki', 12), SeasonState.fruitBare);
    expect(seasonStateOf('dogwood', 4), SeasonState.bloom);
    expect(seasonStateOf('sunflower', 8), SeasonState.bloom);
    expect(seasonStateOf('susuki', 9), SeasonState.bloom);
    expect(seasonStateOf('pine', 4), isNull);
    // 北半球の温帯の2土地。南半球は無い(だから月をそのまま使える)。
    for (final v in plants.values) {
      for (final b in v['biome'] as List) {
        expect(['kyoto', 'charlotte'].contains(b), isTrue);
      }
    }
  });

  test('S3 点の一覧: 同じ入力は同じ(ちらつかない)・芽は季節で変わらない・冬は葉が減る・紅葉は点を変えない', () {
    String sig(List<DotCell> l) => l.map((d) => '${d.c},${d.r},${d.tone.name}').join(';');
    for (final e in kPlantPhenology.entries) {
      final a = kPlantArchetype[e.key]!;
      for (final st in PlantStage.values) {
        for (var m = 1; m <= 12; m++) {
          final s = e.value.at(m);
          List<DotCell> f() => plantDotCells(a, st,
              season: s,
              bloomBeforeLeaves: e.value.bloomBeforeLeaves,
              hasBloomColour: e.value.bloom != null,
              hasFruitColour: e.value.fruit != null);
          expect(sig(f()), sig(f()), reason: '${e.key} $st $m');
          for (final d in f()) {
            expect(d.c >= 0 && d.c < kPlantCols && d.r >= 0 && d.r < kPlantRows, isTrue);
          }
          if (st == PlantStage.sprout) {
            // 芽は、季節に関わらず今までの双葉。
            expect(sig(f()), sig(plantDotCells(a, st)), reason: '${e.key} 芽');
          }
        }
      }
    }
    // 冬の高木・低木は葉の点が減る(幹は残る)。紅葉は点の位置を変えない。
    for (final a in [PlantArchetype.broadleaf, PlantArchetype.shrub]) {
      final green = plantDotCells(a, PlantStage.grown, season: SeasonState.green);
      final winter = plantDotCells(a, PlantStage.grown, season: SeasonState.dormant);
      final autumn = plantDotCells(a, PlantStage.grown, season: SeasonState.colour);
      expect(winter.length < green.length * 0.5, isTrue, reason: '$a 冬');
      expect(sig(autumn), sig(green), reason: '$a 紅葉');
      if (a == PlantArchetype.broadleaf) {
        expect(winter.any((d) => d.tone == PlantTone.trunk), isTrue);
      }
    }
    // 花・実は育ったときだけ。わかばでは出ない。
    expect(
        plantDotCells(PlantArchetype.broadleaf, PlantStage.young,
                season: SeasonState.bloom, hasBloomColour: true)
            .any((d) => d.tone == PlantTone.bloom),
        isFalse);
    expect(
        plantDotCells(PlantArchetype.broadleaf, PlantStage.grown,
                season: SeasonState.bloom, hasBloomColour: true)
            .any((d) => d.tone == PlantTone.bloom),
        isTrue);
    expect(
        plantDotCells(PlantArchetype.shrub, PlantStage.grown,
                season: SeasonState.fruit, hasFruitColour: true)
            .any((d) => d.tone == PlantTone.fruit),
        isTrue);
    // 季節を渡さなければ今までと同じ点。
    expect(sig(plantDotCells(PlantArchetype.herb, PlantStage.grown, accent: true)),
        sig(plantDotCells(PlantArchetype.herb, PlantStage.grown, accent: true, season: null)));
  });

  test('S4 ニッチ: 全32種に層が付く(根拠は見た目の分類と名前)。水辺はイネだけ。つるは出さない', () {
    final layers = {for (final k in plants.keys) k: nicheLayerOf(k, plants)};
    expect(layers.values.toSet(), NicheLayer.values.toSet());
    expect(layers.entries.where((e) => e.value == NicheLayer.water).map((e) => e.key), ['rice']);
    expect(layers['sakura'], NicheLayer.tree);
    expect(layers['nanten'], NicheLayer.shrub);
    expect(layers['sunflower'], NicheLayer.herb);
    // 数えるのはデータの中の「食べる」だけ。
    expect(birdsEating('sunflower', birds.keys, birds), 7);
    expect(insectHosts('sakura', insects), 5);
    expect(birdsEating('no_such_plant', birds.keys, birds), 0);
    // 土地の鳥だけに絞れば、全体以下。
    final kyoto = core.landBirds('kyoto', birds);
    expect(birdsEating('sakura', kyoto, birds) <= birdsEating('sakura', birds.keys, birds), isTrue);
  });

  test('S5 既定オン(#106)・見た目だけ(保存・来訪に触れない・季節の姿を付けない植物は入らない)', () async {
    expect(kPlantSeasons, isTrue, reason: '#106 で既定オン(オフに戻す: PLANT_SEASONS=false)');
    expect(SceneLayerFlags.dev.windowGarden, isFalse, reason: 'フィールド既定は案Bのまま');
    final g = Garden(realData());
    g.planted..add('sakura')..add('pine')..add('kaki');
    final before = g.toState().toString();
    expect(g.plantSeasons(4).keys.toSet(), {'sakura', 'kaki'}); // 松は付けない
    expect(g.plantSeasons(4)['sakura'], SeasonState.bloom);
    expect(g.plantSeasons(12)['kaki'], SeasonState.fruitBare);
    expect(g.toState().toString(), before);
    // 来る鳥の確率は月の気温だけで決まる(季節の姿の表を読むのは、見た目と、初花暦 long_record の記録だけ)。
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      if (src.contains('plant_season.dart') || src.contains('plant_season_overlay.dart')) {
        expect(
            [
              'garden_page', 'garden_state', 'long_record', 'plant_forms', 'plant_season', 'plant_season_overlay',
              'scene_window', 'tree_scene'
            ].any(f.path.contains),
            isTrue,
            reason: '${f.path} が季節の姿を読んでいる(見た目だけの約束)');
      }
    }
    final core0 = Directory('../toris_core/lib').listSync(recursive: true).whereType<File>();
    for (final f in core0) {
      expect(f.readAsStringSync().contains('plant_season'), isFalse);
    }
  });

  test('S7 (#106) sure:false の種は季節で変わらない(緑のまま・帯も出さない)。sure:true は変わる', () {
    final unsure = {for (final e in kPlantPhenology.entries) if (!e.value.sure) e.key};
    final sure = kPlantPhenology.keys.toSet().difference(unsure);
    // issue #116: 8種を裏取りし直し、5種を確定(コブシ・クヌギ・ヨウシュヤマゴボウ・サービスベリー・ヒメタイサンボク)。
    expect(unsure, {'enoki', 'kuwa', 'murasaki_shikibu'});
    expect(sure.length, 27);
    final g = Garden(realData());
    g.planted.addAll(unsure);
    for (var m = 1; m <= 12; m++) {
      expect(g.plantSeasons(m), isEmpty, reason: '$m月に裏取り未了の種が季節を主張した');
    }
    for (final id in unsure) {
      expect(seasonStateOf(id, 4), isNull, reason: id);
      expect(seasonYearOf(id), isNull, reason: id);
    }
    // 裏取り済みは月で変わる。
    for (final id in sure) {
      expect({for (var m = 1; m <= 12; m++) seasonStateOf(id, m)}.length, greaterThan(1), reason: id);
    }
  });

  test('S8 (#116) 再裏取りで確定した5種の月は、出典に合わせた表のとおり(出典と矛盾する月を入れると落ちる)', () {
    // 設計: docs/team/proposals/2026-12-28_季節状態sureFalse8種の再裏取り_設計.md §3(出典表)
    const pinned = {
      'kobushi': 'dbffgggrrrgd', // 花3〜4月(野田市)・実は8月から目立ち9月中旬に裂開(我孫子市鳥の博物館)。紅葉は出典が割れるので言わない
      'kunugi': 'cccbgggggrcc', // どんぐり10月(神奈川県)・枯れ葉は冬も枝に残る(積水ハウス・NC State)
      'pokeweed': 'dddbggffrrrd', // 花7〜9月(NC State。野田市6〜10月)・実は晩夏〜11月(NC State)
      'service_berry': 'dbffgrgggccd', // 花3〜4月(Clemson・Purdue)・実6月(Purdue・UConn)
      'sweetbay': 'ggggffggrrgg', // 花5〜6月(Purdue・Penn State)・実は秋(Purdue 7〜10月・NC State)
    };
    for (final e in pinned.entries) {
      final p = kPlantPhenology[e.key]!;
      expect(p.months, e.value, reason: e.key);
      expect(p.sure, isTrue, reason: e.key);
    }
    // コブシは紅葉を言わない(出典が割れている)。
    expect(kPlantPhenology['kobushi']!.months.contains('c'), isFalse);
    // クヌギ: 冬の月は「葉が落ちた休み」でなく茶色の葉のまま。
    for (final m in [12, 1, 2, 3]) {
      expect(seasonStateOf('kunugi', m), SeasonState.colour, reason: '$m月');
    }
  });

  group('画面(案A・案B)', () {
    for (final mode in ['A', 'B']) {
      testWidgets('S6 案$mode: 12か月とも、植えた物が例外なく描ける', (tester) async {
        const land = 'kyoto';
        final base = sceneOf(land);
        final cat = loadCatalog(land);
        final ids = ['sakura', 'kaki', 'nanten', 'susuki'];
        final spots = assignPlantSpots(planted: ids, form: cat.form, spotOrder: cat.spotOrder);
        final scene = plantedScene(base, cat, spots);
        final flags = mode == 'A'
            ? const SceneLayerFlags(windowGarden: true)
            : const SceneLayerFlags(watercolor: true);
        for (var m = 1; m <= 12; m++) {
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: TreeScene(
                  scene: scene,
                  layers: flags,
                  life: false,
                  plantSeasons: {for (final i in ids) i: seasonStateOf(i, m)!},
                  birds: const [],
                ),
              ),
            ),
          ));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '案$mode $m月');
        }
        if (mode == 'B') {
          expect(find.byKey(const ValueKey('scene_plant_season_sakura')), findsOneWidget);
        } else {
          expect(find.byKey(const ValueKey('scene_window_plants')), findsOneWidget);
        }
      });
    }

    testWidgets('S7 季節を渡さなければ、案Bの植えた物に何も足さない(今までと同じ)', (tester) async {
      final base = sceneOf('kyoto');
      final cat = loadCatalog('kyoto');
      final scene = plantedScene(
          base, cat, assignPlantSpots(planted: ['sakura'], form: cat.form, spotOrder: cat.spotOrder));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
              width: 400,
              child: TreeScene(
                  scene: scene,
                  layers: const SceneLayerFlags(watercolor: true),
                  life: false,
                  birds: const [])),
        ),
      ));
      await tester.pump();
      expect(find.byKey(const ValueKey('scene_plant_season_sakura')), findsNothing);
    });
  });
}
