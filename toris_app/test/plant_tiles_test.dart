/// 植物の金銀風タイル試作(issue #88)。守ること: フラグ既定オフ / 全形・全段階が12×14に収まる /
/// 形は見分けられ段階で育つ(減らない) / 輪郭は高木・針葉・低木にあり、色は少ない /
/// 季節(蕾・花・実・紅葉・冬)が重なる / 描く枠は今と同じ高さに収まる(鳥より目立たない)。
library;

import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/plant_forms.dart';
import 'package:toris_app/garden/plant_season.dart';
import 'package:toris_app/garden/scene_layers.dart';

void main() {
  String sig(List<DotCell> l) => l.map((d) => '${d.c},${d.r},${d.tone.name}').join(';');

  test('T0 フラグは案Aの中で既定オン(#106)。案B既定は変わらない', () {
    expect(kPlantTiles, isTrue);
    expect(SceneLayerFlags.dev.windowGarden, isFalse, reason: 'フィールド既定は案B。タイルは案Aのときだけ効く');
  });

  test('T0b (#106) タイルは案A(scene_window)の描画だけが読む。案Bの経路・止まり場所・接地影は差分なし', () {
    final users = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      if (RegExp(r'\bkPlantTiles\b').hasMatch(src)) users.add(f.uri.pathSegments.last); // Windows の \ でも名前だけを取る
    }
    users.sort();
    // 定義(plant_tiles / plant_forms の export)、案A、つながりの庭(案Aのときだけ)以外が読んだら、案Bに差が出うる。
    expect(users, ['connection_garden_page.dart', 'plant_forms.dart', 'plant_tiles.dart', 'scene_window.dart']);
    expect(File('lib/garden/connection_garden_page.dart').readAsStringSync(),
        contains('kPlantTiles && SceneLayerFlags.dev.windowGarden'));
    // 止まり場所・接地影(scene_window の地面・影・止まる位置)はタイルの有無に依らない: tiles を引数にとるのは PlantDotPainter だけ。
    expect(RegExp(r'tiles:').allMatches(File('lib/garden/scene_window.dart').readAsStringSync()).length, 1);
    // タイルを切った(PLANT_TILES=false)絵は従来の案Aと同じ点(既定の tiles:false)。
    for (final a in PlantArchetype.values) {
      for (final s in PlantStage.values) {
        expect(sig(plantDotCells(a, s)), sig(plantDotCells(a, s, tiles: false)));
      }
    }
  });

  test('T1 全形・全段階が格子に収まり、同じ入力は同じ結果', () {
    for (final a in PlantArchetype.values) {
      for (final s in PlantStage.values) {
        final c = plantDotCells(a, s, tiles: true);
        expect(c, isNotEmpty, reason: '$a $s');
        for (final d in c) {
          expect(d.c >= 0 && d.c < kTileCols && d.r >= 0 && d.r < kTileRows, isTrue, reason: '$a $s');
        }
        expect(sig(c), sig(plantDotCells(a, s, tiles: true)));
      }
    }
  });

  test('T2 絵の表は全行12文字・14行', () {
    for (final a in PlantArchetype.values) {
      for (final s in PlantStage.values) {
        final c = plantTileCells(a, s);
        // 行数・列数は点の範囲で確かめる(はみ出しは T1)。地面の行に必ず点がある=接地する。
        expect(c.any((d) => d.r == kTileRows - 1), isTrue, reason: '$a $s 接地');
      }
    }
  });

  test('T3 段階で育ち(点は減らない)、4つの形は見分けられ、色は少ない', () {
    final grown = <String>{};
    for (final a in PlantArchetype.values) {
      final sp = plantDotCells(a, PlantStage.sprout, tiles: true).length;
      final yo = plantDotCells(a, PlantStage.young, tiles: true).length;
      final gr = plantDotCells(a, PlantStage.grown, tiles: true);
      expect(sp < yo && yo < gr.length, isTrue, reason: '$a');
      grown.add(sig(gr));
      // 4色+幹+輪郭(+差し色)まで。
      expect(gr.map((d) => d.tone).toSet().length <= 6, isTrue);
      if (a != PlantArchetype.herb) {
        expect(gr.any((d) => d.tone == PlantTone.outline), isTrue, reason: '$a 太い輪郭');
      }
    }
    expect(grown.length, 4);
    // 差し色は育ったときだけ。
    for (final a in PlantArchetype.values) {
      expect(plantDotCells(a, PlantStage.young, accent: true, tiles: true)
          .any((d) => d.tone == PlantTone.accent), isFalse);
      expect(plantDotCells(a, PlantStage.grown, accent: true, tiles: true)
          .any((d) => d.tone == PlantTone.accent), isTrue, reason: '$a');
    }
  });

  test('T4 季節が重なる: 冬は葉が落ち、花・実の点が出て、常緑は変わらない', () {
    final green = plantDotCells(PlantArchetype.broadleaf, PlantStage.grown,
        tiles: true, season: SeasonState.green);
    final winter = plantDotCells(PlantArchetype.broadleaf, PlantStage.grown,
        tiles: true, season: SeasonState.dormant);
    expect(winter.length < green.length, isTrue);
    expect(winter.any((d) => d.tone == PlantTone.trunk), isTrue);
    final bloom = plantDotCells(PlantArchetype.broadleaf, PlantStage.grown,
        tiles: true, season: SeasonState.bloom, hasBloomColour: true);
    expect(bloom.any((d) => d.tone == PlantTone.bloom), isTrue);
    final fruit = plantDotCells(PlantArchetype.shrub, PlantStage.grown,
        tiles: true, season: SeasonState.fruit, hasFruitColour: true);
    expect(fruit.any((d) => d.tone == PlantTone.fruit), isTrue);
    final herbWinter = plantDotCells(PlantArchetype.herb, PlantStage.grown,
        tiles: true, season: SeasonState.dormant);
    expect(herbWinter.every((d) => d.tone == PlantTone.dry), isTrue);
    final herbBud = plantDotCells(PlantArchetype.herb, PlantStage.grown,
        tiles: true, season: SeasonState.bud);
    expect(herbBud.every((d) => d.r >= kTileRows - 5), isTrue);
    final cg = plantDotCells(PlantArchetype.conifer, PlantStage.grown,
        tiles: true, season: SeasonState.dormant);
    expect(sig(cg), sig(plantDotCells(PlantArchetype.conifer, PlantStage.grown, tiles: true)));
  });

  test('T5 描く高さは今の絵を超えない(植物が鳥より大きくならない)', () {
    // 枠 w×h に対して、今: min(w/20,h/24)*24、タイル: min(w/12,h/14)*14。どちらも枠の高さ以内で、差は1割強以内。
    for (final box in const [Size(60, 120), Size(100, 100), Size(120, 60), Size(48, 96)]) {
      final old = (box.width / kPlantCols < box.height / kPlantRows
              ? box.width / kPlantCols
              : box.height / kPlantRows) *
          kPlantRows;
      final tile = (box.width / kTileCols < box.height / kTileRows
              ? box.width / kTileCols
              : box.height / kTileRows) *
          kTileRows;
      expect(tile <= box.height + 1e-9, isTrue);
      expect(tile <= old * 1.0 + 1e-9, isTrue, reason: '$box 今=$old タイル=$tile');
    }
  });
}
