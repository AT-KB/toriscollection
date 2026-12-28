/// 名前を付けた日(issue #134)。今後付けた分だけ・最初の1回だけ・過去分は作らない・未命名では何も出さない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/regulars_ui.dart';
import 'package:toris_app/i18n.dart';

GardenData _data() => const GardenData(
      {'blue_jay': {'english': 'Blue Jay', 'name_ja': 'アオカケス'}},
      {}, {}, {'kyoto': {'name_en': 'Kyoto', 'max_plants': 4}}, {}, {},
    );

RegularBook _book() => RegularBook()..noteDay('blue_jay', '2026-12-01');
RegularBook _roundTrip(RegularBook b) => RegularBook.fromJsonString(b.toJsonString())!;

void main() {
  setUp(() => L10n.lang.value = Lang.ja);
  tearDown(() => L10n.lang.value = Lang.en);

  group('記録', () {
    test('新規命名: 初めて付けた日を書く', () {
      final b = _book()..setName('blue_jay', 'ピースケ', today: '2026-12-28');
      expect(b.of('blue_jay')!.namedDay, '2026-12-28');
    });

    test('改名・外す・付け直しで最初の命名日は変わらない', () {
      final b = _book()..setName('blue_jay', 'ピースケ', today: '2026-12-28');
      b.setName('blue_jay', 'モモ', today: '2027-01-05');
      expect(b.of('blue_jay')!.namedDay, '2026-12-28');
      b.setName('blue_jay', null, today: '2027-01-06');
      expect(b.of('blue_jay')!.name, isNull);
      expect(b.of('blue_jay')!.namedDay, '2026-12-28', reason: '外しても日は残る');
      b.setName('blue_jay', 'ソラ', today: '2027-02-01');
      expect(b.of('blue_jay')!.namedDay, '2026-12-28', reason: '付け直しで後退・上書きしない');
    });

    test('既に名前のある旧セーブ: 日付を作らない(改名・外す・付け直しでも)', () {
      final old = RegularBook.fromJsonString('{"regs":{"blue_jay":{"n":"ピースケ","p":3}}}')!;
      expect(old.of('blue_jay')!.namedDay, isNull);
      old.setName('blue_jay', 'モモ', today: '2026-12-28');
      expect(old.of('blue_jay')!.namedDay, '', reason: '昔から名前があった。日付は作らない');
      old.setName('blue_jay', null, today: '2026-12-29');
      old.setName('blue_jay', 'ソラ', today: '2026-12-30');
      expect(old.of('blue_jay')!.namedDay, '');
      expect(namedDayShown(old.of('blue_jay')!), isFalse);
    });

    test('旧い名前3つの統合で入った名前にも日付を作らない。統合を2回走らせても同じ', () {
      final b = _book();
      b.mergeLegacyNames({'blue_jay': ['A', 'B']});
      final once = b.toJsonString();
      b.mergeLegacyNames({'blue_jay': ['A', 'B']});
      expect(b.toJsonString(), once);
      expect(b.of('blue_jay')!.namedDay, isNull);
      b.setName('blue_jay', 'C', today: '2026-12-28');
      expect(b.of('blue_jay')!.namedDay, '');
    });

    test('未命名のまま: 日付は無い。空の名前を付けても作らない', () {
      final b = _book();
      expect(b.of('blue_jay')!.namedDay, isNull);
      b.setName('blue_jay', '  ', today: '2026-12-28');
      expect(b.of('blue_jay')!.namedDay, isNull);
      b.setName('blue_jay', 'モモ', today: 'bad');
      expect(b.of('blue_jay')!.namedDay, isNull, reason: '壊れた日付は書かない');
    });

    test('保存の往復・旧セーブが読める・壊れた値は捨てる', () {
      final b = _book()..setName('blue_jay', 'ピースケ', today: '2026-12-28');
      final r = _roundTrip(b);
      expect(r.of('blue_jay')!.namedDay, '2026-12-28');
      expect(r.toJsonString(), b.toJsonString());
      final bad = RegularBook.fromJsonString('{"regs":{"blue_jay":{"n":"x","nd":"2026/12/28","p":1}}}')!;
      expect(bad.of('blue_jay')!.namedDay, isNull);
      expect(bad.of('blue_jay')!.name, 'x');
      // 命名日の無い旧セーブは 'nd' を書き出さない(形が増えない)
      final legacy = RegularBook.fromJsonString('{"regs":{"blue_jay":{"n":"x","p":1}}}')!;
      expect(legacy.toJsonString().contains('"nd"'), isFalse);
    });
  });

  group('表示', () {
    Garden g0(void Function(RegularBook) f) {
      final g = Garden(_data());
      f(g.book);
      return g;
    }

    Widget host(Garden g) => MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RegularCard(g, 'blue_jay', () async {}))));
    final key = find.byKey(const ValueKey('regular_named_blue_jay'));

    testWidgets('命名日があるときだけ1行(日・英)', (tester) async {
      final g = g0((b) => b..noteDay('blue_jay', '2026-12-01')..setName('blue_jay', 'ピースケ', today: '2026-12-28'));
      await tester.pumpWidget(host(g));
      expect(find.text('名前を付けた日: 2026年12月28日'), findsOneWidget);
      L10n.lang.value = Lang.en;
      await tester.pumpWidget(host(g));
      expect(find.text('Named on 2026-12-28'), findsOneWidget);
    });

    testWidgets('旧セーブの既存名・未命名・名前を外した後は出ない', (tester) async {
      final old = g0((b) => b
        ..noteDay('blue_jay', '2026-12-01')
        ..setName('blue_jay', 'ピースケ'));
      await tester.pumpWidget(host(old));
      expect(key, findsNothing);
      final none = g0((b) => b.noteDay('blue_jay', '2026-12-01'));
      await tester.pumpWidget(host(none));
      expect(key, findsNothing);
      expect(find.textContaining('名前を付けた日'), findsNothing);
      final cleared = g0((b) => b
        ..noteDay('blue_jay', '2026-12-01')
        ..setName('blue_jay', 'モモ', today: '2026-12-28')
        ..setName('blue_jay', null));
      await tester.pumpWidget(host(cleared));
      expect(key, findsNothing);
    });
  });
}
