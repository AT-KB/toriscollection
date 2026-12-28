/// 植えてから初めて来てくれた日の一文(issue #132)。順序と実績だけ・条件を満たす日だけ・重ねない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/planted_first.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

const today = '2026-12-28';

void main() {
  final data = _real();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  /// 食物網で直接つながる (鳥, 植物たち)。複数の植物を植えて試せる鳥を探す。
  (String, List<String>) pick(int minPlants) {
    for (final b in data.birds.keys) {
      final g = Garden(data, biomeId: 'kyoto');
      final ps = <String>[];
      for (final p in data.plants.keys) {
        g.planted
          ..clear()
          ..add(p);
        if (linkKeysFor(g, b).contains('$b|p:$p')) ps.add(p);
        if (ps.length >= minPlants) return (b, ps);
      }
    }
    throw StateError('つながる組が見つからない');
  }

  final (bird, plants) = pick(2);
  final plant = plants[0], plant2 = plants[1];
  final unrelated = data.birds.keys.firstWhere((b) {
    final g = Garden(data, biomeId: 'kyoto')..planted.add(plant);
    return b != bird && linkKeysFor(g, b).isEmpty;
  });

  /// 「条件を満たす日」の庭: 植えた日=昨日、今日初めて会い、つながりが今日成立。
  Garden ok({List<String>? ps}) {
    final g = Garden(data, biomeId: 'kyoto');
    for (final p in ps ?? [plant]) {
      g.planted.add(p);
      g.plantedOn[p] = '2026-12-27';
    }
    g.discovered.add(bird);
    g.birdDays[bird] = 1;
    g.firstMetDay[bird] = today;
    g.visiting.add(bird);
    recordLinks(g, [bird], today);
    return g;
  }

  test('条件を満たす日: 一文が出る(日本語・英語)', () {
    final g = ok();
    final f = plantedFirstVisit(g, [bird], today)!;
    expect(f.birdId, bird);
    expect(f.plantId, plant);
    final ja = plantedFirstSentence(g, f);
    expect(ja, contains('を植えてから、初めて'));
    expect(ja, contains('来てくれました'));
    expect(ja, isNot(contains('呼'))); // 因果の言い過ぎをしない
    L10n.lang.value = Lang.en;
    final en = plantedFirstSentence(g, f);
    expect(en, contains('for the first time since you planted'));
    expect(en, isNot(contains('because')));
  });

  test('常連さんの名前があれば既存の名前表示(labelFor)に従う。無い名前は作らない', () {
    final g = ok();
    final f = plantedFirstVisit(g, [bird], today)!;
    final species = nameOf(data.birds[bird], bird);
    expect(plantedFirstSentence(g, f), contains(species));
    expect(plantedFirstSentence(g, f), contains(g.labelFor(bird)));
  });

  test('植える前から来ていた鳥(今回の新規ではない)には出さない', () {
    final g = ok();
    expect(plantedFirstVisit(g, const [], today), isNull);
    // 初めて会った日が植えた日より前(会えた日数も2以上)。
    g.firstMetDay[bird] = '2026-12-01';
    g.birdDays[bird] = 5;
    expect(plantedFirstVisit(g, [bird], today), isNull);
  });

  test('初めて会った日が今日でない/植えた日より前なら出さない', () {
    final g = ok();
    g.plantedOn[plant] = '2026-12-29'; // 植えた日が初めて会った日より後
    expect(plantedFirstVisit(g, [bird], today), isNull);
    final h = ok();
    h.firstMetDay[bird] = '2026-12-20';
    expect(plantedFirstVisit(h, [bird], today), isNull);
  });

  test('つながりが無い鳥には出さない(食物網に無い)', () {
    final g = ok();
    g.discovered.add(unrelated);
    g.birdDays[unrelated] = 1;
    g.firstMetDay[unrelated] = today;
    recordLinks(g, [unrelated], today);
    expect(plantedFirstVisit(g, [unrelated], today), isNull);
  });

  test('つながりの記録が今日でない/無いなら出さない', () {
    final g = ok();
    g.log.links.updateAll((k, v) => '2026-12-27');
    expect(plantedFirstVisit(g, [bird], today), isNull);
    g.log.links.clear();
    expect(plantedFirstVisit(g, [bird], today), isNull);
  });

  test('植えた日・初めて会った日の記録が無い旧セーブでは出さない(無いものは無いまま)', () {
    final g = ok();
    g.plantedOn.clear();
    expect(plantedFirstVisit(g, [bird], today), isNull);
    final h = ok();
    h.firstMetDay.clear();
    expect(plantedFirstVisit(h, [bird], today), isNull);
  });

  test('複数の植物が当てはまるときは、植えた日が早い方を1つだけ(決定的)', () {
    final g = ok(ps: [plant, plant2]);
    g.plantedOn[plant] = '2026-12-27';
    g.plantedOn[plant2] = '2026-12-20';
    expect(plantedFirstVisit(g, [bird], today)!.plantId, plant2);
    // 同じ日なら植物ID順。何度呼んでも同じ。
    g.plantedOn[plant2] = '2026-12-27';
    final first = ([plant, plant2]..sort()).first;
    for (var i = 0; i < 3; i++) {
      expect(plantedFirstVisit(g, [bird], today)!.plantId, first);
    }
  });

  test('同じ出来事は開き直しても重ならない(新規の鳥が居なければ出ない)・読むだけで状態を変えない', () {
    final g = ok();
    final before = [g.log.links.toString(), g.firstMetDay.toString(), g.birdDays.toString()];
    expect(plantedFirstVisit(g, [bird], today), isNotNull);
    expect(plantedFirstVisit(g, [bird], today), isNotNull); // 読むだけ
    expect([g.log.links.toString(), g.firstMetDay.toString(), g.birdDays.toString()], before);
    // 開き直し: 鳥はもう図鑑にいて、新規ではない。
    expect(plantedFirstVisit(g, const [], today), isNull);
    // 翌日以降に呼んでも出ない。
    expect(plantedFirstVisit(g, [bird], '2026-12-29'), isNull);
  });

  test('はじめたばかりの庭(何も植えていない/記録なし)では何も足さない', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(plantedFirstVisit(g, const [], today), isNull);
    expect(plantedFirstVisit(g, [bird], today), isNull);
  });

  testWidgets('板: 条件を満たす鳥は来訪レシートの代わりに一文が1行だけ出る。無ければ今まで通り', (tester) async {
    final g = ok();
    final f = plantedFirstVisit(g, [bird], today)!;
    Future<void> open(AwayReport r) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showWelcomeBackPopup(ctx, g, r),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(AwayReport(
      hoursAway: 8,
      arrivals: [MetBird(bird, true)],
      departures: const [],
      lostPlants: const [],
      plantedFirstBird: bird,
      plantedFirstLine: plantedFirstSentence(g, f),
    ));
    expect(find.byKey(ValueKey('planted_first_$bird')), findsOneWidget);
    expect(find.byKey(ValueKey('receipt_$bird')), findsNothing); // 重ねない
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();

    await open(AwayReport(
      hoursAway: 8,
      arrivals: [MetBird(bird, true)],
      departures: const [],
      lostPlants: const [],
    ));
    expect(find.byKey(ValueKey('planted_first_$bird')), findsNothing);
    expect(find.byKey(ValueKey('receipt_$bird')), findsOneWidget);
  });
}
