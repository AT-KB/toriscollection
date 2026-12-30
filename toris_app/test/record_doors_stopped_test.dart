/// 庭の歩みの入口を「行があるとき」と一致させる(#156)。止めた朝の節目だけでも入口が出る・節目未満は出ない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/garden_walk_page.dart' show StoppedDaysLoader;
import 'package:toris_app/garden/long_record_page.dart';
import 'package:toris_app/garden/record_doors.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

List<String> _days(int n) {
  final s = DateTime(2030, 1, 1);
  return [
    for (var i = 0; i < n; i++)
      DateTime(s.year, s.month, s.day + i).toIso8601String().substring(0, 10)
  ];
}

void main() {
  final data = _real();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Finder walk() => find.byKey(const ValueKey('garden_walk_link'));
  Finder door() => find.byKey(const ValueKey('walk_door'));
  Widget links(Garden g, StoppedDaysLoader l, [Key? k]) => MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
              child: GardenRecordLinks(key: k, g: g, loadStoppedDays: l))));

  test('hasWalkRecord は節目だけの庭で真・節目未満で偽・読めなければ偽', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(hasWalkRecord(g), isFalse);
    expect(hasWalkRecord(g, stoppedDays: _days(6)), isFalse);
    expect(hasWalkRecord(g, stoppedDays: _days(7)), isTrue);
    for (final d in [_days(0), _days(3), _days(7), _days(30), _days(100)]) {
      expect(hasWalkRecord(g, stoppedDays: d),
          gardenWalk(g, stoppedDays: d).entries.isNotEmpty);
    }
  });

  testWidgets('庭画面: 節目だけのセーブで入口が出る', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    await t.pumpWidget(links(g, () async => _days(7)));
    await t.pumpAndSettle();
    expect(walk(), findsOneWidget);
  });

  testWidgets('庭画面: 節目未満・読み取り失敗では入口が出ず画面も壊れない', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    await t.pumpWidget(links(g, () async => _days(6)));
    await t.pumpAndSettle();
    expect(walk(), findsNothing);
    await t.pumpWidget(links(g, () async => throw StateError('x'), const ValueKey('e')));
    await t.pumpAndSettle();
    expect(walk(), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('こよみ: 節目だけで入口が出る・節目未満は出ない', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    await t.pumpWidget(MaterialApp(
        home: LongRecordPage(key: const ValueKey('a'), g: g, loadStoppedDays: () async => _days(7))));
    await t.pumpAndSettle();
    expect(door(), findsOneWidget);
    await t.pumpWidget(MaterialApp(
        home: LongRecordPage(key: const ValueKey('b'), g: g, loadStoppedDays: () async => _days(6))));
    await t.pumpAndSettle();
    expect(door(), findsNothing);
  });

  testWidgets('既存の記録で入口が出ていた庭は、止めた朝が空でも変わらない', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    final bird = data.birds.keys.first;
    g.birdDays[bird] = 3;
    g.firstMetDay[bird] = '2026-12-01';
    expect(hasWalkRecord(g), isTrue);
    await t.pumpWidget(links(g, () async => const []));
    await t.pumpAndSettle();
    expect(walk(), findsOneWidget);
  });
}
