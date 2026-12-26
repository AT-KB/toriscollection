/// 最初の1羽をその場で迎える / 声が聞こえた / 植える前の関係プレビュー(issue #49)。
///
/// 守ること: **でっち上げない**(来る鳥・プレビューに出る鳥は、食物網で本当につながる鳥だけ)/
/// 初回の1回だけ/ 2羽目以降は今のペース/ 失敗も罰も無い。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/why_came.dart';
import 'package:toris_app/garden/first_bird.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/garden/silhouette.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// 植物 → つながる鳥(データだけで引いた答え合わせ。engine を通さない)。
Set<String> _linkedByData(GardenData d, String plant) {
  final out = <String>{};
  d.birds.forEach((b, raw) {
    final bird = raw as Map;
    if (((bird['eats_plants'] as List?) ?? const []).contains(plant)) out.add(b);
    for (final i in ((bird['eats_insects'] as List?) ?? const [])) {
      final ins = d.insects['$i'] as Map?;
      if (ins != null && ((ins['eats_plants'] as List?) ?? const []).contains(plant)) {
        out.add(b);
      }
    }
  });
  return out;
}

void main() {
  final data = _real();

  Garden fresh(String land, List<String> plants) {
    final g = Garden(data, biomeId: land)..settleFeeders();
    for (final p in plants) {
      g.plant(p);
    }
    return g;
  }

  test('F1 最初の1羽は、植えたものとつながる鳥だけ。何千通りでも', () {
    for (final land in ['kyoto', 'charlotte']) {
      final plants = [
        for (final e in data.plants.entries)
          if ('${(e.value as Map)['biome']}'.contains(land)) e.key
      ];
      var landed = 0;
      for (var s = 0; s < 150; s++) {
        final rng = Random(s);
        final pick = [...plants]..shuffle(rng);
        final g = fresh(land, [pick[0], pick[1]]);
        final r = g.welcomeFirstBird(rng);
        if (r.birdId == null) continue; // F2 で別に確かめる
        final b = r.birdId!;
        expect(core.landBirds(land, data.birds), contains(b), reason: '土地の鳥');
        expect(g.arrivalOf(b).probability, greaterThan(0),
            reason: '$land $pick → $b: 来られない鳥は来させない');
        final linked = {..._linkedByData(data, pick[0]), ..._linkedByData(data, pick[1])};
        expect(linked, contains(b), reason: '$pick と $b にデータ上のつながりが無い');
        expect(g.discovered, {b});
        expect(g.visiting, [b]);
        expect(r.viaPlant, isNotNull);
        expect(_linkedByData(data, r.viaPlant!), contains(b), reason: '「なぜ来たか」の植物も本当につながる');
        landed++;
      }
      expect(landed, greaterThan(100), reason: '$land: ふつうの植え方なら、ほぼ必ず迎えられる');
    }
  });

  test('F1b 初回の1回だけ。2羽目以降は迎えない(今のペースに戻す)。遊んでいる人には出ない', () {
    final g = fresh('kyoto', ['enoki', 'yamazakura'].where(data.plants.containsKey).toList());
    expect(g.firstBirdDue, isTrue);
    final r = g.welcomeFirstBird(Random(1));
    expect(r.birdId, isNotNull);
    expect(g.firstBirdDue, isFalse);
    expect(g.welcomeFirstBird(Random(2)).birdId, isNull, reason: '2回目は来ない');
    expect(g.discovered.length, 1);
    // すでに図鑑がある人(いまの利用者)には、そもそも出ない。
    final old = fresh('kyoto', ['enoki'])..discovered.add('suzume');
    expect(old.firstBirdDue, isFalse);
    expect(old.welcomeFirstBird(Random(3)).birdId, isNull);
    // 何も植えていなければ出ない。
    expect(Garden(data, biomeId: 'kyoto').firstBirdDue, isFalse);
  });

  test('F2 つながる鳥が居ない植物だけなら、来させない。印は付かず、植え足せばまた迎えられる', () {
    // 食べる鳥が居ない植物を、実データに1つ足して確かめる(いまの月の実データには無い)。
    final plants = {
      ...data.plants,
      'zz_nobody': {
        'biome': ['kyoto'],
        'english': 'Nobody Plant',
        'icon': '🌱',
        'name': 'だれも来ない草',
        'temp_fit': [-10, 40],
      },
    };
    final d = GardenData(data.birds, plants, data.insects, data.biomes,
        data.seasonOffset, data.predators);
    final g = Garden(d, biomeId: 'kyoto')..settleFeeders();
    g.plant('zz_nobody');
    expect(comingBirds(g), isEmpty);
    expect(birdsForPlant(g, 'zz_nobody'), isEmpty, reason: 'プレビューも何も出さない');
    expect(g.welcomeFirstBird(Random(1)).birdId, isNull);
    expect(g.discovered, isEmpty);
    expect(g.visiting, isEmpty);
    expect(g.firstBirdDue, isTrue, reason: '印は付かない(罰ではなく、まだ迎えていないだけ)');
    final ok = [
      for (final e in data.plants.entries)
        if ('${(e.value as Map)['biome']}'.contains('kyoto') &&
            comingBirds(Garden(d, biomeId: 'kyoto')..planted.add(e.key)).isNotEmpty)
          e.key
    ].first;
    g.plant(ok);
    expect(g.welcomeFirstBird(Random(1)).birdId, isNotNull);
  });

  test('F3 植える前のプレビュー: 出る鳥は、データ上つながる鳥と一致する。間違った組み合わせを出さない', () {
    for (final land in ['kyoto', 'charlotte']) {
      for (final e in data.plants.entries) {
        if (!'${(e.value as Map)['biome']}'.contains(land)) continue;
        final g = Garden(data, biomeId: land)..settleFeeders();
        final shown = birdsForPlant(g, e.key).toSet();
        final linked = _linkedByData(data, e.key);
        expect(linked.containsAll(shown), isTrue,
            reason: '$land ${e.key}: データに無いつながり ${shown.difference(linked)}');
        for (final b in shown) {
          expect(core.landBirds(land, data.birds), contains(b));
        }
      }
    }
  });

  test('F4 声が聞こえた: 痕跡だけ。図鑑・来訪は変わらない。来られない鳥・見た鳥は対象外', () {
    final g = fresh('kyoto', ['enoki']);
    final can = comingBirds(g).keys.toSet();
    expect(can, isNotEmpty);
    expect(hearVoices(g, 0, Random(1)), isEmpty, reason: '時間が進んでいなければ何も起きない');
    final heardAll = <String>{};
    for (var s = 0; s < 400; s++) {
      heardAll.addAll(hearVoices(g, 4, Random(s)));
    }
    expect(heardAll, isNotEmpty);
    expect(can.containsAll(heardAll), isTrue, reason: '来られない鳥の声は聞こえない');
    expect(g.discovered, isEmpty, reason: '登録は変えない');
    expect(g.visiting, isEmpty);
    expect(g.observed, isEmpty);
    // 姿を見た鳥・居る鳥は、声の対象にならない。
    final seen = heardAll.first;
    g.heard.clear();
    g.discovered.add(seen);
    for (var s = 0; s < 400; s++) {
      expect(hearVoices(g, 4, Random(s)), isNot(contains(seen)));
    }
  });

  test('F5 来たら声だけの痕跡は外れる(カラー登録へ)', () {
    final g = fresh('kyoto', ['enoki']);
    final b = comingBirds(g).keys.first;
    g.heard.add(b);
    g.shownHints.clear();
    // 最初の1羽として来たら外れる。
    final g2 = fresh('kyoto', ['enoki']);
    final only = comingBirds(g2).keys.toList();
    for (final x in only) {
      g2.heard.add(x);
    }
    final r = g2.welcomeFirstBird(Random(5));
    expect(g2.heard, isNot(contains(r.birdId)));
    expect(g2.discovered, {r.birdId});
  });

  testWidgets('F6 シルエット: 見た鳥はカラー、まだは影。名前は出さない', (tester) async {
    final g = fresh('kyoto', ['enoki']);
    await tester.pumpWidget(MaterialApp(
        home: Row(children: [
      BirdChip(g, 'suzume', seen: true),
      BirdChip(g, 'aoji', seen: false),
    ])));
    expect(find.byKey(const ValueKey('chip_suzume')), findsOneWidget);
    expect(find.byKey(const ValueKey('shadow_aoji')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('shadow_aoji')), matching: find.byType(ColorFiltered)),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('chip_suzume')), matching: find.byType(ColorFiltered)),
        findsNothing);
  });

  testWidgets('F7 迎えの板: 「○○が来てくれた!」と、なぜ来たか(食物網の辺だけ)', (tester) async {
    final g = fresh('kyoto', ['enoki']);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (ctx) => ElevatedButton(
              onPressed: () => showFirstBirdPopup(ctx, g, 'suzume', plant: 'エノキ'),
              child: const Text('open'))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('first_bird_popup')), findsOneWidget);
    expect(find.textContaining('came to visit'), findsOneWidget);
    // 来訪レシート(issue #73)と同じ言い方(食物網で引いた、つながる植物・虫)。引数の植物名は使わない。
    final receipt = receiptSentence(g, 'suzume')!;
    expect(find.text(receipt), findsOneWidget);
    expect(receipt, contains('Chinese Hackberry'));
  });

  testWidgets('F8 おかえりの板: 声が聞こえたことは一行だけ。出すかどうかは変えない', (tester) async {
    const quiet = AwayReport(
        hoursAway: 5, arrivals: [], departures: [], lostPlants: [], heard: 1);
    expect(quiet.worthShowing, isFalse, reason: '声だけでは板を出さない(増やさない)');
    final g = fresh('kyoto', ['enoki']);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (ctx) => ElevatedButton(
              onPressed: () => showWelcomeBackPopup(
                  ctx,
                  g,
                  const AwayReport(
                      hoursAway: 5,
                      arrivals: [MetBird('suzume', true)],
                      departures: [],
                      lostPlants: [],
                      heard: 1)),
              child: const Text('open'))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A voice you do not know'), findsOneWidget);
    expect(find.textContaining('suzume'), findsNothing, reason: '声の鳥の名前は明かさない');
  });
}
