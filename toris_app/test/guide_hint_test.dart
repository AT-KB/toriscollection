/// 図鑑の「???」に出す、呼ぶためのヒント(機能の戦略 F2、CEO 2026-11-18)。
///
/// 守ること: 計算は `core.suggestForBird` のまま(原則4)/ 鳥の名前は明かさない /
/// 来た鳥には出さない / 今の土地に来ない鳥には出さない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));

  String plantName(String id) => nameOf(data.plants[id], id);

  /// その鳥に `suggestForBird` が最初に勧める植物(画面と同じ入力)。
  String? firstSuggestion(Garden g, String bird) => core
      .suggestForBird(
        targetBirdId: bird,
        plantedPlants: g.planted,
        biomeId: g.biomeId,
        month: g.month,
        plantsData: data.plants,
        insectsData: data.insects,
        birdsData: data.birds,
        biomes: data.biomes,
        seasonOffset: data.seasonOffset,
      )
      ?.suggestions
      .firstOrNull
      ?.plantId;

  Future<void> pump(WidgetTester tester, Garden g) async {
    // 37種が全部描かれるよう、縦に長い画面にする(リストは見える分しか作らない)。
    tester.view.physicalSize = const Size(1080, 40000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
    await tester.pumpAndSettle();
  }

  testWidgets('まだ来ていない京都の鳥には、計算どおりの植物が出る', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final expected = <String>{
      for (final id in data.birds.keys)
        if ('${(data.birds[id] as Map)['biome_pref']}'.contains('kyoto'))
          if (firstSuggestion(g, id) case final p?) plantName(p)
    };
    expect(expected, isNotEmpty, reason: '勧める植物が1つはある');
    await pump(tester, g);
    for (final p in expected) {
      expect(find.textContaining(p), findsWidgets, reason: '$p が「???」の行に出る');
    }
    // 鳥の名前は明かさない(「???」のまま)。
    expect(find.text('???'), findsWidgets);
  });

  testWidgets('来た鳥・ほかの土地の鳥には、ヒントを出さない', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    // 京都の鳥を全部「来た」ことにする。
    for (final id in data.birds.keys) {
      if ('${(data.birds[id] as Map)['biome_pref']}'.contains('kyoto')) {
        g.discovered.add(id);
      }
    }
    await pump(tester, g);
    expect(find.textContaining('🌱'), findsNothing,
        reason: '残りの「???」はシャーロットの鳥だけ。京都の庭からは呼べない');
  });
}
