/// 庭画面の記録の入口(#126): 記録があるときだけ・片方だけならその片方だけ・こよみと同じ条件。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/connection_garden.dart';
import 'package:toris_app/garden/long_record_page.dart';
import 'package:toris_app/garden/record_doors.dart';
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Future<void> pump(WidgetTester t, Garden g, Widget w) =>
      t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w))));

  Finder walk() => find.byKey(const ValueKey('garden_walk_link'));
  Finder conn() => find.byKey(const ValueKey('connection_garden_link'));

  testWidgets('記録の無い庭では入口が1つも増えない', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    expect(hasWalkRecord(g), isFalse);
    expect(hasConnectionRecord(g), isFalse);
    await pump(t, g, GardenRecordLinks(g: g));
    expect(walk(), findsNothing);
    expect(conn(), findsNothing);
  });

  testWidgets('つながりの線だけある庭では、その入口だけ出る・1タップで開く', (t) async {
    final g = Garden(data, biomeId: 'kyoto')..planted.add(plant);
    g.birdDays[bird] = 3;
    expect(hasConnectionRecord(g), isTrue);
    await pump(t, g, GardenRecordLinks(g: g));
    expect(conn(), findsOneWidget);
    expect(walk(), hasWalkRecord(g) ? findsOneWidget : findsNothing);
    await t.tap(conn());
    await t.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
    expect(conn(), findsNothing); // 別の画面に移った
  });

  testWidgets('庭画面の入口とこよみの入口は同じ条件(食い違わない)', (t) async {
    final g = Garden(data, biomeId: 'kyoto')..planted.add(plant);
    g.birdDays[bird] = 3;
    g.firstMetDay[bird] = '2026-12-01';
    g.book.noteFirst(bird, '2026-12-01');
    expect(hasWalkRecord(g), gardenWalk(g).entries.isNotEmpty);
    expect(hasConnectionRecord(g), !connectionGarden(g).isEmpty);
    await t.pumpWidget(MaterialApp(home: LongRecordPage(g: g)));
    expect(find.byKey(const ValueKey('walk_door')).evaluate().isNotEmpty,
        hasWalkRecord(g));
    expect(find.byKey(const ValueKey('conn_door')).evaluate().isNotEmpty,
        hasConnectionRecord(g));
    await pump(t, g, GardenRecordLinks(g: g));
    expect(walk().evaluate().isNotEmpty, hasWalkRecord(g));
    expect(conn().evaluate().isNotEmpty, hasConnectionRecord(g));
  });
}
