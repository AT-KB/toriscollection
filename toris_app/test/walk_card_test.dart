/// 庭の歩みのポストカード(issue #97): 日付のある記録だけ・日付を作らない・因果を言わない・
/// 記録が無ければ入口を出さない・共有は任意(開いただけでは送らない)・日英。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/postcard.dart' show walkCardShareText;
import 'package:toris_app/garden/garden_walk_page.dart';
import 'package:toris_app/garden/walk_card.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  final birds = data.birds.keys.toList()..sort();
  setUp(() => L10n.lang.value = Lang.ja);

  Garden withRecords() {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    for (var i = 0; i < 5; i++) {
      g.birdDays[birds[i]] = 1;
      g.firstMetDay[birds[i]] = '2026-12-0${i + 1}';
    }
    g.birdDays[birds[7]] = 2; // 日付なし
    return g;
  }

  Widget host(Widget w) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w)));

  test('載せる行は日付のある新しい順の先頭5件・鳥は最大3羽で重複なし', () {
    final g = withRecords();
    final es = walkCardEntries(g);
    expect(es.length, kWalkCardLines);
    expect(es.first.day, '2026-12-05');
    expect(es.every((e) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e.day)), isTrue);
    final ids = walkCardBirds(g, es);
    expect(ids.length, kWalkCardBirds);
    expect(ids.toSet().length, ids.length);
  });

  test('作っても庭は変わらない(読むだけ)', () {
    final g = withRecords();
    final before = jsonEncode([g.birdDays, g.firstMetDay, g.planted]);
    walkCardEntries(g);
    walkCardBirds(g, walkCardEntries(g));
    expect(jsonEncode([g.birdDays, g.firstMetDay, g.planted]), before);
  });

  testWidgets('記録が無ければ入口を出さず、板も開かない', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    await tester.pumpWidget(MaterialApp(home: GardenWalkPage(g: g)));
    expect(find.byKey(const ValueKey('walk_card_door')), findsNothing);
    await tester.pumpWidget(MaterialApp(home: Builder(
        builder: (c) => TextButton(onPressed: () => showWalkCardSheet(c, g), child: const Text('x')))));
    await tester.tap(find.text('x'));
    await tester.pump();
    expect(find.byKey(const ValueKey('walkcard_dialog')), findsNothing);
  });

  testWidgets('入口は1か所・板を開いただけでは共有しない・共有ボタンで画像が出る・日英', (tester) async {
    final g = withRecords();
    await tester.pumpWidget(MaterialApp(home: GardenWalkPage(g: g)));
    expect(find.byKey(const ValueKey('walk_card_door')), findsOneWidget);
    var shared = 0;
    await tester.pumpWidget(MaterialApp(home: Builder(
        builder: (c) => TextButton(
            onPressed: () => showWalkCardSheet(c, g, sharer: (png, t) async {
                  shared++;
                  expect(t, walkCardShareText());
                  expect(t, contains('#TorisCollection'));
                  expect(png.isNotEmpty, isTrue);
                }),
            child: const Text('x')))));
    await tester.tap(find.text('x'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('walkcard_dialog')), findsOneWidget);
    expect(shared, 0);
    expect(find.byKey(const ValueKey('walkcard_line_0')), findsOneWidget);
    expect(find.textContaining('おかげ'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('walkcard_share')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(shared, 1);
    await tester.tap(find.text('とじる'));
    await tester.pumpAndSettle();
    L10n.lang.value = Lang.en;
    await tester.pumpWidget(host(WalkCard(g: g, width: 320)));
    expect(find.textContaining('Garden walk'), findsOneWidget);
    expect(find.textContaining('Met '), findsWidgets);
  });

  testWidgets('日付の無い記録に日付は作らない(日付なしの種は行に出ない)', (tester) async {
    final g = withRecords();
    await tester.pumpWidget(host(WalkCard(g: g, width: 320)));
    final undated = nameOf(data.birds[birds[7]], birds[7]);
    expect(find.textContaining(undated), findsNothing);
  });

  testWidgets('植えた日だけの庭でもカードになる(代役・ちびドット無しで破綻しない)', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final p = data.plants.keys.first;
    g.planted.add(p);
    g.plantedOn[p] = '2026-12-20';
    expect(walkCardBirds(g, walkCardEntries(g)), isEmpty);
    await tester.pumpWidget(host(WalkCard(g: g, width: 320)));
    expect(find.byKey(const ValueKey('walkcard_line_0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
