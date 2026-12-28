/// 「はじめて会ってから◯日」の節目(issue #118)。
///
/// 守ること: 日付なし・壊れた日付は対象外 / 未到達は出さない / 経過日数だけ(来なかった日で数え直さない)/
/// 365日固定(うるう年で揺らさない)/ 保存しない・台帳を変えない / 日英 / 「その日に来た」と言わない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/elapsed_card.dart';
import 'package:toris_app/garden/elapsed_marks.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/regulars_ui.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  setUp(() => L10n.lang.value = Lang.ja);

  List<int> days(String? first, DateTime t) => elapsedMarksOf(first, t).map((m) => m.days).toList();

  test('節目は4つ。到達済みだけ・小さい順(境界: ちょうどの日から)', () {
    expect(kElapsedMarks, [10, 50, 100, 365]);
    expect(days('2026-01-01', DateTime(2026, 1, 10)), isEmpty); // 9日
    expect(days('2026-01-01', DateTime(2026, 1, 11)), [10]); // 10日
    expect(days('2026-01-01', DateTime(2026, 2, 20)), [10, 50]); // 50日
    expect(days('2026-01-01', DateTime(2026, 4, 11)), [10, 50, 100]); // 100日
    expect(days('2026-01-01', DateTime(2027, 1, 1)), [10, 50, 100, 365]); // 365日
  });

  test('節目の日 = はじめて会った日 + N日。365日は固定(うるう年をまたいでも)', () {
    final m = elapsedMarksOf('2023-03-01', DateTime(2030, 1, 1));
    expect(m.map((x) => x.day).toList(), ['2023-03-11', '2023-04-20', '2023-06-09', '2024-02-29']);
    // 2024-02-29 はうるう日。365日後は 2025-02-28 ではなく固定で数える。
    final l = elapsedMarksOf('2024-02-29', DateTime(2030, 1, 1));
    expect(l.last.days, 365);
    expect(l.last.day, '2025-02-28');
  });

  test('日付が無い・壊れている・未来なら対象外(日付も節目も作らない)', () {
    final t = DateTime(2030, 1, 1);
    expect(elapsedMarksOf(null, t), isEmpty);
    expect(elapsedMarksOf('', t), isEmpty);
    expect(elapsedMarksOf('2026/01/01', t), isEmpty);
    expect(elapsedMarksOf('2026-02-30', t), isEmpty); // ずれた日付にしない
    expect(elapsedMarksOf('2031-01-01', t), isEmpty); // 時計が戻っても作らない
  });

  test('来なかった日で数え直さない: 経過日数だけ(会えた日数に依らない)', () {
    // 会えた日数が1日でも、はじめて会ってから100日たてば100日の節目。
    final g = Garden(data, biomeId: 'kyoto');
    g.book.noteFirst('x', '2026-01-01');
    g.book.regs['x']!.points = 0;
    g.birdDays['x'] = 1;
    expect(days(g.book.of('x')!.firstDay, DateTime(2026, 4, 11)), [10, 50, 100]);
  });

  test('読むだけ: 台帳・節目の記録を変えない', () {
    final b = RegularBook()..noteFirst('x', '2026-01-01');
    final before = b.toJsonString();
    elapsedMarksOf(b.of('x')!.firstDay, DateTime(2030, 1, 1));
    expect(b.toJsonString(), before);
    expect(b.of('x')!.marks, isEmpty);
    expect(b.fresh, isEmpty); // 到達の瞬間の出来事(おかえりの割り込み)も作らない
  });

  Garden gardenWith(String? first) {
    final g = Garden(data, biomeId: 'kyoto');
    final bird = (data.birds.keys.toList()..sort()).first;
    g.book.regs[bird] = Regular();
    if (first != null) g.book.noteFirst(bird, first);
    g.discovered.add(bird);
    g.birdDays[bird] = 1;
    return g;
  }

  Widget host(Widget Function(BuildContext) f) =>
      MaterialApp(home: Builder(builder: (c) => Scaffold(body: SingleChildScrollView(child: f(c)))));

  testWidgets('カード: 名前・種名・◯日・節目の日。「来た」とは言わない。日英', (tester) async {
    final g = gardenWith('2026-01-01');
    final id = g.book.regs.keys.first;
    g.book.setName(id, 'ピースケ');
    final mark = elapsedMarksOf('2026-01-01', DateTime(2026, 6, 1)).firstWhere((m) => m.days == 100);
    await tester.pumpWidget(host((_) => ElapsedCard(g: g, birdId: id, mark: mark, width: 320)));
    expect(tester.widget<Text>(find.byKey(const ValueKey('elapsed_name'))).data, 'ピースケ');
    expect(tester.widget<Text>(find.byKey(const ValueKey('elapsed_days'))).data, 'はじめて会ってから100日');
    expect(find.text('節目の日: 2026年4月11日'), findsOneWidget);
    expect(find.textContaining('来たとは限りません'), findsOneWidget);
    expect(find.textContaining('来てくれた'), findsNothing);
    L10n.lang.value = Lang.en;
    await tester.pumpWidget(host((_) => ElapsedCard(g: g, birdId: id, mark: mark, width: 320)));
    expect(tester.widget<Text>(find.byKey(const ValueKey('elapsed_days'))).data, '100 days since first meeting');
    expect(find.textContaining('Apr'), findsOneWidget);
    expect(elapsedMarkText(365), contains('1 year'));
  });

  testWidgets('入口: 過ぎた節目がある個体だけ。日付なし・未到達の個体には出ない', (tester) async {
    // 実時計(今日)で数える入口。はじめて会った日は十分昔 / 今日 / 日付なし。
    Future<void> pump(Garden g, String id) => tester.pumpWidget(host((_) => RegularCard(g, id, () async {})));
    final old = gardenWith('2000-01-01');
    final oid = old.book.regs.keys.first;
    await pump(old, oid);
    expect(find.byKey(ValueKey('elapsed_card_$oid')), findsOneWidget);

    final today = DateTime.now();
    final t = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final fresh = gardenWith(t);
    await pump(fresh, fresh.book.regs.keys.first);
    expect(find.byKey(ValueKey('elapsed_card_${fresh.book.regs.keys.first}')), findsNothing);

    final none = gardenWith(null);
    await pump(none, none.book.regs.keys.first);
    expect(find.byKey(ValueKey('elapsed_card_${none.book.regs.keys.first}')), findsNothing);
  });

  testWidgets('板: 到達済みの節目だけを選べる(未到達は並ばない)。節目が無ければ板を出さない', (tester) async {
    final g = gardenWith('2026-01-01');
    final id = g.book.regs.keys.first;
    late BuildContext ctx;
    await tester.pumpWidget(host((c) {
      ctx = c;
      return const SizedBox();
    }));
    showElapsedCardSheet(ctx, g, id, today: DateTime(2026, 3, 1)); // 59日 → 10, 50
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('elapsed_pick_10')), findsOneWidget);
    expect(find.byKey(const ValueKey('elapsed_pick_50')), findsOneWidget);
    expect(find.byKey(const ValueKey('elapsed_pick_100')), findsNothing);
    expect(find.byKey(const ValueKey('elapsed_pick_365')), findsNothing);
    expect(find.textContaining('あと'), findsNothing);
    await tester.tap(find.text('とじる'));
    await tester.pumpAndSettle();
    showElapsedCardSheet(ctx, g, id, today: DateTime(2026, 1, 5)); // 4日 → 何も出さない
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('elapsed_dialog')), findsNothing);
  });

  group('1年の一本化(#120)', () {
    Garden withYear1(String? first) {
      final g = gardenWith(first);
      g.book.regs.values.first.marks['year1'] = '2027-01-03'; // 気づいた日(計算日と数日ずれる)
      return g;
    }

    testWidgets('日付あり+year1保存あり: 札の「1年」行は畳まれ、保存値は残る。カード入口は1つ', (tester) async {
      L10n.lang.value = Lang.ja;
      final g = withYear1('2000-01-01');
      final id = g.book.regs.keys.first;
      await tester.pumpWidget(host((_) => RegularCard(g, id, () async {})));
      expect(find.textContaining('1年'), findsNothing);
      expect(find.byKey(ValueKey('elapsed_card_$id')), findsOneWidget);
      expect(g.book.of(id)!.marks['year1'], '2027-01-03', reason: '保存値は書き換えない・消さない');
      expect(gardenWalkHasYear1(g), isFalse, reason: '庭の歩みにも1年が二重に並ばない');
    });

    testWidgets('日付なし+year1のみ: 記録は従来どおり見え、計算節目は作らない', (tester) async {
      L10n.lang.value = Lang.ja;
      final g = withYear1(null);
      final id = g.book.regs.keys.first;
      await tester.pumpWidget(host((_) => RegularCard(g, id, () async {})));
      expect(find.textContaining('初めて会ってから1年'), findsOneWidget);
      expect(find.byKey(ValueKey('elapsed_card_$id')), findsNothing);
      expect(elapsedMarksOf(null, DateTime(2030, 1, 1)), isEmpty);
      expect(year1ShownByElapsed(null, DateTime(2030, 1, 1)), isFalse);
    });

    testWidgets('日付あり・365日未満+year1保存あり: 記録を隠さない', (tester) async {
      L10n.lang.value = Lang.ja;
      final today = DateTime.now();
      final t = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final g = withYear1(t);
      final id = g.book.regs.keys.first;
      await tester.pumpWidget(host((_) => RegularCard(g, id, () async {})));
      expect(find.textContaining('初めて会ってから1年'), findsOneWidget);
    });

    test('新しく year1 を保存しない。どちらも無い個体は何も出ない', () {
      final b = RegularBook()..noteDay('a', '2026-01-01');
      b.noteFirst('a', '2026-01-01');
      b.checkMarks('a', 3, '2028-01-01');
      expect(b.of('a')!.marks.containsKey('year1'), isFalse);
      expect(year1ShownByElapsed('2026-01-01', DateTime(2026, 12, 31)), isFalse, reason: '364日');
      expect(year1ShownByElapsed('2026-01-01', DateTime(2027, 1, 1)), isTrue, reason: '365日');
    });
  });
}

bool gardenWalkHasYear1(Garden g) =>
    gardenWalk(g).entries.any((e) => e.kind == WalkKind.mark && e.detail == 'year1');
