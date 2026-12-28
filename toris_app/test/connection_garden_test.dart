/// つながりの庭(issue #99): 会った鳥だけ・出典のある線だけ・因果と追い立てを言わない・読むだけ。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/connection_garden.dart';
import 'package:toris_app/garden/connection_garden_page.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/long_record_page.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

void main() {
  final data = _real();
  final pair = data.parts.keys.first.split('|');
  final bird = pair[0], plant = pair[1];
  // 植物と関係の無い鳥(来ていても線を引かない・来ていなければ名前も出さない)。
  final other = data.birds.keys.firstWhere((b) {
    final e = (data.birds[b]?['eats_plants'] as List?) ?? const [];
    return !e.contains(plant) && data.parts['$b|$plant'] == null;
  });
  // 植物とつながるが、まだ会っていない鳥。
  final unmet = data.birds.keys.firstWhere((b) =>
      b != bird &&
      (((data.birds[b]?['eats_plants'] as List?) ?? const []).contains(plant) ||
          data.parts['$b|$plant'] != null));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Garden mk() {
    final g = Garden(data, biomeId: 'kyoto');
    g.planted.add(plant);
    return g;
  }

  test('記録が無ければ空(責めない)', () {
    expect(connectionGarden(mk()).isEmpty, isTrue);
  });

  test('会った鳥だけが線になる。会っていない鳥・関係の無い鳥は出ない', () {
    final g = mk();
    g.birdDays[bird] = 3;
    g.birdDays[other] = 5; // 会ったが、この植物とは関係が無い
    final c = connectionGarden(g);
    expect(c.birds, [bird]);
    expect(c.birds, isNot(contains(unmet)));
    expect(c.birds, isNot(contains(other)));
    expect(c.plants, [plant]);
  });

  test('すべての線に出典(食物網のつながり)がある', () {
    final g = mk();
    for (final b in data.birds.keys) {
      g.birdDays[b] = 1;
    }
    final c = connectionGarden(g);
    expect(c.edges, isNotEmpty);
    for (final e in c.edges) {
      final eats = (data.birds[e.birdId]?['eats_plants'] as List?) ?? const [];
      expect(eats.contains(e.plantId) || data.parts['${e.birdId}|${e.plantId}'] != null, isTrue);
    }
  });

  test('植わっていない植物は出ない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.birdDays[bird] = 3;
    expect(connectionGarden(g).isEmpty, isTrue);
  });

  test('読むだけ: 組み立てても庭の状態が変わらない', () {
    final g = mk();
    g.birdDays[bird] = 3;
    final before = jsonEncode([g.planted.toList()..sort(), g.birdDays]);
    connectionGarden(g);
    connectionGarden(g);
    expect(jsonEncode([g.planted.toList()..sort(), g.birdDays]), before);
  });

  test('文言: 因果・追い立て・完成率を言わない(日英)', () {
    final g = mk();
    g.birdDays[bird] = 3;
    final c = connectionGarden(g);
    for (final lang in [Lang.ja, Lang.en]) {
      L10n.lang.value = lang;
      final s = [
        connEntryTitle(), connEntrySub(), connTitle(), connNote(), connEmpty(),
        connHint(), connSelectedLine(g, c, bird), connSelectedLine(g, c, plant),
      ].join('\n');
      for (final bad in ['おかげ', 'あと', '%', '％', '完成', 'because of', 'left', 'remaining', 'complete']) {
        expect(s.contains(bad), isFalse, reason: '$lang: $bad');
      }
      expect(connSelectedLine(g, c, bird).isNotEmpty, isTrue);
    }
  });

  testWidgets('庭のこよみに入口があり、開くと会った鳥だけが出る。タップで切り替わる。線が無い庭には入口を出さない(#124)', (tester) async {
    final g = mk();
    await tester.pumpWidget(MaterialApp(home: LongRecordPage(g: g)));
    expect(find.byKey(const ValueKey('conn_door')), findsNothing);
    g.birdDays[bird] = 3;
    await tester.pumpWidget(MaterialApp(home: LongRecordPage(g: g)));
    expect(find.byKey(const ValueKey('conn_door')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conn_door')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('conn_bird_$bird')), findsOneWidget);
    expect(find.byKey(ValueKey('conn_bird_$unmet')), findsNothing);
    expect(find.byKey(const ValueKey('conn_selected')), findsNothing);
    await tester.tap(find.byKey(ValueKey('conn_bird_$bird')));
    await tester.pump();
    expect(find.byKey(const ValueKey('conn_selected')), findsOneWidget);
  });

  testWidgets('記録ゼロは静かな案内', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ConnectionGardenPage(g: mk())));
    expect(find.byKey(const ValueKey('conn_empty')), findsOneWidget);
  });
}
