/// 庭の歩み(issue #93): 実際に日付のある記録だけ・日付を作らない・因果を言わない・読むだけ。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/garden_walk_page.dart';
import 'package:toris_app/garden/long_record_page.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

void main() {
  keeperWalkTests();
  final data = _real();
  final birds = data.birds.keys.toList()..sort();
  final a = birds[0], b = birds[1];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Garden fresh() => Garden(data, biomeId: 'kyoto')..settleFeeders();

  test('記録が無ければ空で、日付なしの注記も出ない(責めない)', () {
    final w = gardenWalk(fresh());
    expect(w.entries, isEmpty);
    expect(w.hasUndated, isFalse);
  });

  test('日付のある記録だけ・新しい日が先・同じ日は種類順で固定', () {
    final g = fresh();
    g.birdDays[a] = 3;
    g.firstMetDay[a] = '2026-12-01';
    g.birdDays[b] = 1;
    g.firstMetDay[b] = '2026-12-20';
    g.book.noteFirst(a, '2026-12-01');
    g.book.regs[a]!.feathers.add(const Feather(1, '2026-12-03'));
    g.book.regs[a]!.marks['days10'] = '2026-12-20';
    final plant = data.plants.keys.first;
    g.planted.add(plant);
    g.plantedOn[plant] = '2026-12-20';
    g.longRec.bloomFirst[2027] = {plant: '2027-04-02'};
    final w = gardenWalk(g);
    expect([for (final e in w.entries) e.day], [
      '2027-04-02', '2026-12-20', '2026-12-20', '2026-12-20', '2026-12-03', '2026-12-01',
    ]);
    // 同じ日は firstMet → mark → planted の順。
    expect([for (final e in w.entries.skip(1).take(3)) e.kind],
        [WalkKind.firstMet, WalkKind.mark, WalkKind.planted]);
    expect(w.hasUndated, isFalse);
  });

  test('日付の無い記録に日付を作らない(前の版の羽根・会った日が無い鳥・植えた日の無い植物)', () {
    final g = fresh();
    g.birdDays[a] = 5; // 会ってはいるが初めての日の記録が無い
    g.book.regs[b] = Regular()..feathers.add(const Feather(2, ''));
    final plant = data.plants.keys.first;
    g.planted.add(plant); // plantedOn 無し
    final w = gardenWalk(g);
    expect(w.entries, isEmpty, reason: '日付の無いものは並べない・日付を作らない');
    expect(w.hasUndated, isTrue);
  });

  test('読むだけ: 状態も保存も変わらない', () {
    final g = fresh();
    g.birdDays[a] = 2;
    g.firstMetDay[a] = '2026-12-01';
    final before = g.toState().toString();
    final reg = g.book.toJsonString();
    final lr = g.longRec.toJsonString();
    gardenWalk(g);
    gardenWalk(g);
    expect(g.toState().toString(), before);
    expect(g.book.toJsonString(), reg);
    expect(g.longRec.toJsonString(), lr);
  });

  test('文言に因果・連続・期限・「あと」を含まない(日英)', () {
    final g = fresh();
    final plant = data.plants.keys.first;
    g.planted.add(plant);
    g.plantedOn[plant] = '2026-12-20';
    g.birdDays[a] = 1;
    g.firstMetDay[a] = '2026-12-20';
    g.book.regs[a] = Regular()
      ..name = 'ミカン'
      ..feathers.add(const Feather(1, '2026-12-21'))
      ..marks['year1'] = '2027-12-21';
    g.longRec.bloomFirst[2027] = {plant: '2027-04-02'};
    g.longRec.fruitFirst[2027] = {plant: '2027-10-02'};
    final ng = RegExp(r'おかげ|ため|あと\d|あと○|連続|期限|残り|because|thanks to|streak|left|remaining|missed');
    for (final lang in [Lang.ja, Lang.en]) {
      L10n.lang.value = lang;
      final lines = [
        for (final e in gardenWalk(g).entries) walkLine(e, g),
        walkEmpty(), walkUndatedNote(), walkEntrySub(), // walkNote は「おかげとは言わない」と否定で述べる
      ];
      for (final s in lines) {
        expect(ng.hasMatch(s), isFalse, reason: s);
      }
      expect(lines.take(5).every((s) => s.isNotEmpty), isTrue);
    }
  });

  testWidgets('こよみの入口は中身があるときだけ(#124)。開くと日付順に並び、空のページは静かな一文だけ', (t) async {
    final g = fresh();
    await t.pumpWidget(MaterialApp(home: LongRecordPage(g: g)));
    expect(find.byKey(const ValueKey('walk_door')), findsNothing); // 記録の無い庭に、空へ着く入口は出さない
    await t.pumpWidget(MaterialApp(home: GardenWalkPage(g: g)));
    expect(find.byKey(const ValueKey('walk_empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('walk_undated')), findsNothing);

    g.birdDays[a] = 1;
    g.firstMetDay[a] = '2026-12-01';
    await t.pumpWidget(MaterialApp(home: LongRecordPage(g: g)));
    expect(find.byKey(const ValueKey('walk_door')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('walk_door')));
    await t.pumpAndSettle();
    g.firstMetDay[a] = '2026-12-01';
    await t.pumpWidget(MaterialApp(home: GardenWalkPage(g: g)));
    expect(find.byKey(const ValueKey('walk_year_2026')), findsOneWidget);
    expect(find.byKey(const ValueKey('walk_0_firstMet')), findsOneWidget);
    expect(find.byKey(const ValueKey('walk_empty')), findsNothing);
  });
}

/// #114: 称号に届いた日は、日付のある分だけ年表に1行。
void keeperWalkTests() {
  final data = _real();
  Garden fresh() => Garden(data, biomeId: 'kyoto')..settleFeeders();
  List<WalkEntry> keepers(Garden g) =>
      gardenWalk(g).entries.where((e) => e.kind == WalkKind.keeper).toList();

  test('称号の行: 日付あり=出る / 日付なし・壊れた値・範囲外=出ない・日付を作らない', () {
    L10n.lang.value = Lang.ja;
    final g = fresh();
    g.book.keeperDays[1] = ''; // 記録前に届いていた
    g.book.keeperDays[2] = '2026-12-10';
    g.book.keeperDays[3] = 'bad';
    g.book.keeperDays[99] = '2026-12-11';
    final k = keepers(g);
    expect(k.length, 1);
    expect(k.single.day, '2026-12-10');
    expect(walkLine(k.single, g), '「庭守り」になりました');
    expect(gardenWalk(g).hasUndated, isFalse);
    L10n.lang.value = Lang.en;
    expect(walkLine(k.single, g), 'Became “Garden keeper”');
    L10n.lang.value = Lang.ja;
  });

  test('称号の行に 残り・次・達成率 の言葉が無い', () {
    for (final lang in [Lang.ja, Lang.en]) {
      L10n.lang.value = lang;
      final g = fresh();
      for (var t = 1; t <= 6; t++) {
        g.book.keeperDays[t] = '2026-12-1$t';
      }
      for (final e in keepers(g)) {
        expect(walkLine(e, g), isNot(matches(RegExp(r'あと|次|残り|%|％|left|next|remaining|more'))));
      }
    }
    L10n.lang.value = Lang.ja;
  });

  test('旧セーブ(kd無し)・壊れた kd でも落ちず、称号行は出ない', () {
    final old = RegularBook.fromJsonString('{"asked":[],"regs":{}}')!;
    expect(old.keeperDays, isEmpty);
    final bad = RegularBook.fromJsonString('{"kd":{"x":"y","1":5,"2":"2026-13-xx"},"regs":{}}')!;
    expect(bad.keeperDays.containsKey(1), isFalse);
    final g = fresh()..book.keeperDays.addAll(bad.keeperDays);
    expect(keepers(g), isEmpty);
  });

  test('同じ日は既存の種類の後ろに並ぶ(既存の順は動かない)', () {
    final g = fresh();
    final plant = data.plants.keys.first;
    g.planted.add(plant);
    g.plantedOn[plant] = '2026-12-20';
    g.book.keeperDays[2] = '2026-12-20';
    final kinds = [for (final e in gardenWalk(g).entries) e.kind];
    expect(kinds, [WalkKind.planted, WalkKind.keeper]);
  });
}
