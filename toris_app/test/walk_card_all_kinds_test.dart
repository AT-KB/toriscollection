/// 庭の歩みの全種類の行が、共有ポストカード(issue #97)でも選べて、文言が歩みと同じか(issue #158)。
/// 種類を足したのにカードに出ない・カードだけ文言が盛られる、のどちらでも落ちる。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/walk_card.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  final birds = data.birds.keys.toList()..sort();
  final plants = data.plants.keys.toList()..sort();
  setUp(() => L10n.lang.value = Lang.ja);

  List<String> stopped(int n) =>
      [for (var i = 0; i < n; i++) DateTime.utc(2030, 1, 1).add(Duration(days: i)).toIso8601String().substring(0, 10)];

  /// その種類の行を1つだけ持つ庭と、止めた朝の日付。
  (Garden, List<String>) only(WalkKind k) {
    final g = Garden(data, biomeId: 'kyoto');
    var sd = <String>[];
    final a = birds[0], b = birds[1];
    switch (k) {
      case WalkKind.firstMet:
        g.birdDays[a] = 1;
        g.firstMetDay[a] = '2026-12-01';
      case WalkKind.bond:
        g.book.regs[a] = Regular()..feathers.add(const Feather(2, '2026-12-02'));
      case WalkKind.mark:
        g.book.regs[a] = Regular()..marks['days10'] = '2026-12-03';
      case WalkKind.bloom:
        g.longRec.bloomFirst[2026] = {plants[0]: '2026-12-04'};
      case WalkKind.fruit:
        g.longRec.fruitFirst[2026] = {plants[0]: '2026-12-05'};
      case WalkKind.planted:
        g.planted.add(plants[0]);
        g.plantedOn[plants[0]] = '2026-12-06';
      case WalkKind.companion:
        g.book.scenes.add(CompanionRecord('2026-12-07', a, b));
      case WalkKind.twin:
        g.book.twins.add(TwinRecord('2026-12-08', a));
      case WalkKind.keeper:
        g.book.keeperDays[1] = '2026-12-09';
      case WalkKind.reunion:
        g.book.regs[a] = Regular();
        g.book.reunions.add(ReunionRecord('2026-12-10', a, 40));
      case WalkKind.species:
        for (var i = 0; i < 5; i++) {
          g.birdDays[birds[i]] = 1;
          g.firstMetDay[birds[i]] = '2026-11-${(i + 1).toString().padLeft(2, '0')}';
        }
      case WalkKind.stopped:
        sd = stopped(7);
    }
    return (g, sd);
  }

  // 歩みの行の種類を足したら、ここも足さないと落ちる(試験の置き忘れ防止)。
  test('歩みの種類は12。全部この試験が扱っている', () {
    expect(WalkKind.values.length, 12);
  });

  for (final k in WalkKind.values) {
    for (final ja in [true, false]) {
      testWidgets('${k.name}(${ja ? "日" : "英"}): カードで選べて、文言は歩みの行と同じ', (tester) async {
        L10n.lang.value = ja ? Lang.ja : Lang.en;
        final (g, sd) = only(k);
        final walk = gardenWalk(g, stoppedDays: sd).entries.where((e) => e.kind == k).toList();
        expect(walk, isNotEmpty, reason: '${k.name} の行が歩みに出ない(試験の組み方)');
        final cardEs = walkCardEntries(g, stoppedDays: sd);
        expect(cardEs.map((e) => e.kind), contains(k), reason: '${k.name} がカードで選べない');
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: WalkCard(g: g, stoppedDays: sd)))));
        final i = cardEs.indexWhere((e) => e.kind == k);
        final t = tester.widget<Text>(find.byKey(ValueKey('walkcard_line_$i'))).data!;
        expect(t, '${calDay(cardEs[i].day)}  ${walkLine(cardEs[i], g)}');
        // 共有用に盛らない: 進捗・義務・断定を足さない。
        for (final w in ['あと', '残り', '達成', '%', 'がんばっ', '起きた', 'remaining', 'left to', 'streak']) {
          expect(t, isNot(contains(w)), reason: '${k.name}: $w');
        }
      });
    }
  }

  test('旧ネイティブ・壊れた値: 止めた朝の行はカードにも出ず、落ちない', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(walkCardEntries(g), isEmpty);
    expect(walkCardEntries(g, stoppedDays: stopped(6)), isEmpty);
    expect(walkCardEntries(g, stoppedDays: [...stopped(6), 'xxxx', '', '2030-1-1']), isEmpty);
  });
}
