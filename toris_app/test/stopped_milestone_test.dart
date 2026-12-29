/// 止めた朝の節目 7/30/100/365(issue #154)。事実だけ・保存しない・到達日は昇順N番目・読めなければ出ない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/alarm.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/garden_walk_page.dart';
import 'package:toris_app/garden/stopped_milestone.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

void _mock(Future<Object?> Function(MethodCall) h) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('toris/alarm'), h);
}

/// 2030-01-01 から [n] 日ぶんの昇順の日付。
List<String> _days(int n) => [
      for (var i = 0; i < n; i++)
        DateTime(2030, 1, 1 + i).toIso8601String().substring(0, 10)
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final data = _real();
  setUp(() => L10n.lang.value = Lang.ja);
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('toris/alarm'), null);
  });

  List<WalkEntry> rows(Garden g, List<String> d) => gardenWalk(g, stoppedDays: d)
      .entries
      .where((e) => e.kind == WalkKind.stopped)
      .toList();

  test('節目は 7/30/100/365 の4段', () {
    expect(kStoppedMilestones, [7, 30, 100, 365]);
  });

  test('6回では出ない・7回目に止めた日(昇順7番目)に1行', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(rows(g, _days(6)), isEmpty);
    final r = rows(g, _days(7));
    expect(r.length, 1);
    expect(r.single.day, _days(7)[6]);
    expect(r.single.detail, '7');
  });

  test('届いた節目ごとに1行・到達日は N 番目の日', () {
    final g = Garden(data, biomeId: 'kyoto');
    final d = _days(120);
    final r = rows(g, d);
    expect(r.map((e) => e.detail), unorderedEquals(['7', '30', '100']));
    expect(r.firstWhere((e) => e.detail == '30').day, d[29]);
    expect(r.firstWhere((e) => e.detail == '100').day, d[99]);
    expect(rows(g, _days(365)).length, 4);
    expect(rows(g, _days(365)).firstWhere((e) => e.detail == '365').day, _days(365)[364]);
  });

  test('昇順でない・重複・壊れた値が混ざっても、数えるのは正しい日付だけ', () {
    final g = Garden(data, biomeId: 'kyoto');
    final d = _days(7).reversed.toList()..addAll([d0(), 'xxxx', '2030-1-1', '']);
    final r = rows(g, d);
    expect(r.single.day, _days(7)[6]);
    // 壊れた値を足して7に届かせない
    expect(rows(g, [..._days(6), 'abc', '2030-01-01', '20300107']), isEmpty);
  });

  test('保存しない: 日付一覧を渡さなければ行は無く、Garden の保存形式は変わらない', () {
    final g = Garden(data, biomeId: 'kyoto');
    final before = g.toState().toString();
    expect(gardenWalk(g).entries.where((e) => e.kind == WalkKind.stopped), isEmpty);
    rows(g, _days(30));
    expect(g.toState().toString(), before);
  });

  test('文言は事実だけ(日英)。残り・進捗・達成率・評価の語を使わない', () {
    final g = Garden(data, biomeId: 'kyoto');
    final e = rows(g, _days(30)).firstWhere((e) => e.detail == '30');
    expect(walkLine(e, g), '鳥の声で止めた朝が、30回になりました');
    L10n.lang.value = Lang.en;
    expect(walkLine(e, g), 'Mornings stopped with the birds reached 30');
    for (final n in kStoppedMilestones) {
      for (final ja in [true, false]) {
        final t = stoppedMilestoneText(n, ja: ja);
        for (final w in ['あと', '残り', '達成', '%', '％', '起きた', 'がんばっ', '連続', 'left', 'more', 'streak', 'woke', 'progress']) {
          expect(t.contains(w), isFalse, reason: '$t に $w');
        }
      }
    }
  });

  group('Dart の読み口(days)', () {
    test('ネイティブの days を読む。昇順・重複なし', () async {
      _mock((c) async => {'count': 3, 'first': '2030-01-01', 'days': ['2030-01-01', '2030-01-02', '2030-01-03']});
      final r = await Alarm.stoppedMornings();
      expect(r.count, 3);
      expect(r.days, ['2030-01-01', '2030-01-02', '2030-01-03']);
      _mock((c) async => {'count': 2, 'first': 'x', 'days': ['2030-01-02', '2030-01-01', '2030-01-02']});
      expect((await Alarm.stoppedMornings()).days, ['2030-01-01', '2030-01-02']);
    });

    test('旧ネイティブ(days が無い)・失敗・型違いは空。count/first は従来どおり', () async {
      _mock((c) async => {'count': 3, 'first': '2030-01-01'});
      var r = await Alarm.stoppedMornings();
      expect(r.count, 3);
      expect(r.first, '2030-01-01');
      expect(r.days, isEmpty);
      _mock((c) async => throw MissingPluginException());
      expect((await Alarm.stoppedMornings()).days, isEmpty);
      _mock((c) async => throw PlatformException(code: 'x'));
      expect((await Alarm.stoppedMornings()).days, isEmpty);
      _mock((c) async => {'count': 3, 'first': null, 'days': 'abc'});
      expect((await Alarm.stoppedMornings()).days, isEmpty);
      _mock((c) async => {'count': 0, 'first': null, 'days': ['2030-01-01']});
      expect((await Alarm.stoppedMornings()).days, isEmpty);
      _mock((c) async => {'count': 2, 'days': [1, null, {}, '2030-01-01']});
      expect((await Alarm.stoppedMornings()).days, ['2030-01-01']);
    });
  });

  group('ネイティブ(コードを読む)', () {
    final sched = File('android/app/src/main/kotlin/com/toriscollection/toris_app/AlarmScheduler.kt')
        .readAsStringSync();
    test('読み口に昇順の days を足し、count/first は残す。失敗時は空', () {
      final r = sched.substring(sched.indexOf('fun stoppedMornings'));
      final body = r.substring(0, r.indexOf('private fun dayKey'));
      expect(body.contains('"count" to days.size'), isTrue);
      expect(body.contains('"first" to days.minOrNull()'), isTrue);
      expect(body.contains('"days" to days.sorted()'), isTrue);
      expect(body.contains('"days" to emptyList<String>()'), isTrue);
    });
    test('書き込み側は読み口の追加で変わっていない', () {
      final rec = sched.substring(sched.indexOf('fun recordStoppedToday'), sched.indexOf('fun stoppedMornings'));
      expect(rec.contains('HashSet(p.getStringSet(K_STOPPED_DAYS, emptySet())'), isTrue);
      expect(rec.contains('.apply()'), isTrue);
      expect(rec.contains('sorted'), isFalse);
    });
  });

  group('庭の歩みの画面', () {
    Widget host(Garden g, StoppedDaysLoader l) =>
        MaterialApp(home: GardenWalkPage(g: g, loadStoppedDays: l));

    testWidgets('7回以上で節目の行が出る', (tester) async {
      final g = Garden(data, biomeId: 'kyoto');
      await tester.pumpWidget(host(g, () async => _days(7)));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('鳥の声で止めた朝が、7回になりました'), findsOneWidget);
    });

    testWidgets('6回・読み取り失敗では出ず、画面は壊れない', (tester) async {
      final g = Garden(data, biomeId: 'kyoto');
      await tester.pumpWidget(host(g, () async => _days(6)));
      await tester.pump();
      expect(find.textContaining('鳥の声で止めた朝'), findsNothing);
      await tester.pumpWidget(host(g, () async => throw StateError('x')));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('鳥の声で止めた朝'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

String d0() => '2030-01-01';
