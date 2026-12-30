/// 共有ポストカードで庭の歩みの古い行も選べる(issue #160)。
/// 既定は最新5件のまま・古い行は任意の操作で・文言は歩みの行と同じ・件数や進捗は出さない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/walk_card.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  final birds = data.birds.keys.toList()..sort();
  setUp(() => L10n.lang.value = Lang.ja);

  /// 初めて会えた日の行が [n] 件(2026-01-01 から1日ずつ)。
  Garden withN(int n) {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    for (var i = 0; i < n; i++) {
      g.birdDays[birds[i]] = 1;
      g.firstMetDay[birds[i]] = '2026-01-${(i + 1).toString().padLeft(2, '0')}';
    }
    return g;
  }

  test('既定(offset 0)は今まで通り最新の先頭5件', () {
    final g = withN(12);
    final all = gardenWalk(g).entries;
    final def = walkCardEntries(g);
    expect(def.length, kWalkCardLines);
    expect(def.map((e) => e.day), all.take(5).map((e) => e.day));
    expect(def.first.day, '2026-01-12');
  });

  test('offset で古い行も選べる(最古の行に届く)・範囲外と負は安全', () {
    final g = withN(12); // 12種の行+種の節目の行
    final all = gardenWalk(g).entries;
    final n = all.length;
    expect(n, greaterThan(10));
    expect(walkCardEntries(g, offset: 5).map((e) => e.day), all.skip(5).take(5).map((e) => e.day));
    final lastOff = (n - 1) ~/ kWalkCardLines * kWalkCardLines;
    final last = walkCardEntries(g, offset: lastOff);
    expect(last.length, n - lastOff);
    expect(last.last.day, all.last.day);
    expect(last.last.day, '2026-01-01');
    expect(walkCardEntries(g, offset: n), isEmpty);
    expect(walkCardEntries(g, offset: 999), isEmpty);
    expect(walkCardEntries(g, offset: -3).map((e) => e.day), walkCardEntries(g).map((e) => e.day));
    expect(walkCardHasOlder(g), isTrue);
    expect(walkCardHasOlder(g, offset: 5), isTrue);
    expect(walkCardHasOlder(g, offset: lastOff), isFalse);
    expect(walkCardHasOlder(withN(4)), isFalse);
  });

  test('読むだけ(庭は変わらない)', () {
    final g = withN(12);
    final before = jsonEncode([g.birdDays, g.firstMetDay, g.planted]);
    walkCardEntries(g, offset: 5);
    walkCardHasOlder(g, offset: 5);
    expect(jsonEncode([g.birdDays, g.firstMetDay, g.planted]), before);
  });

  test('旧ネイティブ・壊れた値: 止めた朝の行は古い側にも出ず、落ちない', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(walkCardEntries(g, offset: 5, stoppedDays: ['xxxx', '', '2030-1-1']), isEmpty);
    expect(walkCardHasOlder(g, stoppedDays: ['xxxx']), isFalse);
  });

  testWidgets('ダイアログ: 5件以下なら「もっと前」は出ない', (tester) async {
    final g = withN(4);
    await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) => TextButton(onPressed: () => showWalkCardSheet(c, g), child: const Text('x')))));
    await tester.tap(find.text('x'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('walkcard_older')), findsNothing);
    expect(find.byKey(const ValueKey('walkcard_newer')), findsNothing);
  });

  for (final ja in [true, false]) {
    testWidgets('ダイアログ(${ja ? "日" : "英"}): 古い行のカードが作れて、戻れて、文言は歩みの行と同じ', (tester) async {
      L10n.lang.value = ja ? Lang.ja : Lang.en;
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final g = withN(12);
      final all = gardenWalk(g).entries;
      await tester.pumpWidget(MaterialApp(
          home: Builder(builder: (c) => TextButton(onPressed: () => showWalkCardSheet(c, g), child: const Text('x')))));
      await tester.tap(find.text('x'));
      await tester.pumpAndSettle();
      String line(int i) => tester.widget<Text>(find.byKey(ValueKey('walkcard_line_$i'))).data!;
      // 既定は最新から。「新しい日へ」は出ない。
      expect(line(0), '${calDay(all[0].day)}  ${walkLine(all[0], g)}');
      expect(find.byKey(const ValueKey('walkcard_newer')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('walkcard_older')));
      await tester.pumpAndSettle();
      expect(line(0), '${calDay(all[5].day)}  ${walkLine(all[5], g)}');
      var steps = 1;
      while (find.byKey(const ValueKey('walkcard_older')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('walkcard_older')));
        await tester.pumpAndSettle();
        steps++;
      }
      final lastOff = (all.length - 1) ~/ 5 * 5;
      final li = all.length - 1 - lastOff;
      expect(line(li), '${calDay(all.last.day)}  ${walkLine(all.last, g)}'); // 最古
      // 件数・進捗・義務の語は出さない。
      for (final w in ['あと', '残り', '達成', '%', 'remaining', 'left to', 'streak', '/']) {
        expect(line(li), isNot(contains(w)));
      }
      for (var i = 0; i < steps; i++) {
        await tester.tap(find.byKey(const ValueKey('walkcard_newer')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('walkcard_newer')), findsNothing);
      expect(line(0), '${calDay(all[0].day)}  ${walkLine(all[0], g)}');
    });
  }
}
