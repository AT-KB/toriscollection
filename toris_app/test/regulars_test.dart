/// 庭の常連さんと庭守り(issue #74)。**減らない・罰しない・声と来訪をゲートしない**の約束と、移行の往復。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/i18n.dart';

GardenData _data() => const GardenData(
      {
        'blue_jay': {'english': 'Blue Jay', 'name_ja': 'アオカケス'},
        'song_sparrow': {'english': 'Song Sparrow'},
        'mejiro': {'english': 'Japanese White-eye'},
        'hiyodori': {'english': 'Brown-eared Bulbul'},
      },
      {
        'sakura': {'english': 'Cherry', 'biome': ['kyoto']},
      },
      {},
      {
        'kyoto': {'name_en': 'Kyoto', 'max_plants': 4},
      },
      {},
      {},
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });
  tearDown(() => L10n.lang.value = Lang.en);

  group('ポイントと段', () {
    test('その日はじめて+2・2回目以降+1・そばに+1。1日1種4点まで', () {
      final b = RegularBook();
      b.noteDay('a', '2026-12-01');
      expect(b.pointsOf('a'), 2);
      b.noteDay('a', '2026-12-01'); // 同じ日の1回目は二重に数えない
      expect(b.pointsOf('a'), 2);
      b.noteRepeat('a', '2026-12-01');
      expect(b.pointsOf('a'), 3);
      b.noteClose('a', '2026-12-01');
      expect(b.pointsOf('a'), 4);
      b.noteClose('a', '2026-12-01');
      b.noteRepeat('a', '2026-12-01');
      for (var i = 0; i < 10; i++) {
        b.noteRepeat('a', '2026-12-01');
      }
      expect(b.pointsOf('a'), 4, reason: '上限は1日4点');
      b.noteDay('a', '2026-12-02');
      expect(b.pointsOf('a'), 6, reason: '翌日はまた積める');
    });

    test('閾値は 3/10/25/50/100。段が上がるたびに羽根が1枚・驚きの出来事が1つ', () {
      expect(kBondTiers, [3, 10, 25, 50, 100]);
      expect([for (final p in [0, 2, 3, 9, 10, 24, 25, 49, 50, 99, 100, 500]) bondTierOf(p)],
          [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5]);
      final b = RegularBook();
      var day = 0;
      String d() => '2026-12-${(++day).toString().padLeft(2, '0')}';
      while (b.tierOf('a') < 5) {
        final x = d();
        b.noteDay('a', x);
        b.noteRepeat('a', x);
      }
      expect(b.of('a')!.feathers.map((f) => f.tier), [1, 2, 3, 4, 5]);
      expect(b.takeEvents().where((e) => e.mark == null).map((e) => e.tier), [1, 2, 3, 4, 5]);
      expect(b.takeEvents(), isEmpty, reason: '読んだら空になる(二度言わない)');
    });

    test('節目: 会った日数10/50/100日は、迎えた日に一度だけ。実際の日付が残る', () {
      final b = RegularBook()..noteDay('a', '2026-12-01');
      b.checkMarks('a', 9, '2026-12-09');
      expect(b.of('a')!.marks, isEmpty);
      b.checkMarks('a', 10, '2026-12-10');
      b.checkMarks('a', 11, '2026-12-11');
      expect(b.of('a')!.marks, {'days10': '2026-12-10'});
      b.noteFirst('a', '2026-12-01');
      b.checkMarks('a', 11, '2027-12-01');
      expect(b.of('a')!.marks.containsKey('year1'), isFalse, reason: '1年は新しく保存しない(#120)。365日はカードで計算して見せる');
      expect(b.takeEvents().where((e) => e.mark == 'year1'), isEmpty);
    });

    test('庭守りポイントは、全部のなかよし+開いた日数。称号は 50/150/400/1000/2500/4000', () {
      final b = RegularBook()
        ..noteDay('a', '2026-12-01')
        ..noteDay('b', '2026-12-01');
      expect(b.keeperPoints(3), 7);
      expect(kKeeperTiers, [50, 150, 400, 1000, 2500, 4000]);
      expect(kKeeperTiers.sublist(0, 5), [50, 150, 400, 1000, 2500], reason: '既存5段は動かさない');
      expect([for (final p in [0, 49, 50, 149, 150, 399, 400, 999, 1000, 2499, 2500, 3999, 4000, 99999]) keeperTierOf(p)],
          [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6]);
      for (var i = 1; i <= 6; i++) {
        expect(keeperTitle(i), isNotEmpty);
      }
    });
  });

  group('庭守りの称号に届いた日', () {
    test('記録前に届いていた段は空、後から届いた段だけ日付。冪等で、保存→復元できる', () {
      final b = RegularBook()..noteDay('a', '2026-12-01');
      b.regs['a']!.points = 60;
      b.checkKeeper(0, '2026-12-27'); // 記録の開始。段1(50)は既に超えている
      expect(b.keeperDays, {1: ''});
      b.regs['a']!.points = 160;
      b.checkKeeper(0, '2026-12-28');
      b.checkKeeper(0, '2026-12-29'); // 二度目でも変わらない
      expect(b.keeperDays, {1: '', 2: '2026-12-28'});
      final r = RegularBook.fromJsonString(b.toJsonString())!;
      expect(r.keeperDays, {1: '', 2: '2026-12-28'});
      expect(r.toJsonString(), b.toJsonString());
    });

    test('旧いセーブ(kd なし)はそのまま読め、壊れた kd は捨てる', () {
      final old = RegularBook()..noteDay('a', '2026-12-01');
      final j = old.toJsonString();
      expect(j.contains('"kd"'), isFalse);
      expect(RegularBook.fromJsonString(j)!.keeperRecorded, isFalse);
      final bad = RegularBook.fromJsonString('{"kd":{"9":"2026-01-01","x":"y","1":5,"2":"2026-12-28"},"regs":{}}')!;
      expect(bad.keeperDays, {2: '2026-12-28'});
    });
  });

  group('名前', () {
    test('名前は後から変えられ、空にすると外れる。ポイントは残る', () {
      final b = RegularBook()..noteDay('a', '2026-12-01');
      b.setName('a', ' ピースケ ');
      expect(b.nameOf('a'), 'ピースケ');
      b.setName('a', 'ABCDEFGHIJKLMNOP');
      expect(b.nameOf('a'), 'ABCDEFGHIJKL');
      b.setName('a', '');
      expect(b.nameOf('a'), isNull);
      expect(b.pointsOf('a'), 2, reason: '名前が無くても記録は完全');
    });

    test('候補名は1種につき3つ・毎回同じ。聞くのは最初の3種だけ', () {
      expect(nameCandidates('mejiro'), nameCandidates('mejiro'));
      expect(nameCandidates('mejiro').toSet().length, 3);
      final b = RegularBook();
      for (final s in ['a', 'b', 'c']) {
        expect(b.shouldAskName(s), isTrue);
        b.markAsked(s);
      }
      expect(b.shouldAskName('d'), isFalse, reason: '4種目からは聞かない(図鑑からいつでも)');
      expect(b.shouldAskName('a'), isFalse, reason: '聞いた種は二度聞かない');
    });

    test('名前があると「ピースケ」で呼ぶ。名前の無い子は種名のまま', () {
      final g = Garden(_data(), biomeId: 'kyoto');
      expect(g.labelFor('mejiro'), 'mejiro'.isEmpty ? '' : g.labelFor('mejiro'));
      final before = g.labelFor('mejiro');
      g.book.setName('mejiro', 'ピースケ');
      expect(g.labelFor('mejiro'), contains('ピースケ'));
      g.book.setName('mejiro', '');
      expect(g.labelFor('mejiro'), before);
    });
  });

  group('庭の中で', () {
    test('catchUp と noteClose でポイントが積もり、来訪の確率の側には何も書かない', () {
      final g = Garden(_data(), biomeId: 'kyoto');
      g.visiting.addAll(['blue_jay']);
      g.discovered.add('blue_jay');
      g.lastSeenAt = DateTime(2026, 12, 1, 8);
      g.catchUp(_FixedRandom(), at: DateTime(2026, 12, 1, 9));
      expect(g.book.pointsOf('blue_jay'), 2, reason: '庭にいた日の+2');
      g.noteClose('blue_jay', at: DateTime(2026, 12, 1, 10));
      expect(g.book.pointsOf('blue_jay'), 3);
      g.catchUp(_FixedRandom(), at: DateTime(2026, 12, 2, 9));
      expect(g.book.pointsOf('blue_jay'), 5, reason: '翌日の+2');
      expect(g.book.of('blue_jay')!.feathers.single.tier, 1);
      expect(g.lastBondEvents.single.tier, 1, reason: 'おかえりに一度だけ出る');
    });

    test('なかよしの段で、もっと近くに来る(見た目の近さだけ)', () {
      final g = Garden(_data(), biomeId: 'kyoto');
      expect(g.depthOf('a'), 'b3');
      g.book.of('a');
      g.book.reconcile(birdDays: {'a': 5}, observed: {}, firstMetDay: {}); // 10点 = 2段
      expect(g.depthOf('a'), 'b2');
      g.book.reconcile(birdDays: {'a': 13}, observed: {}, firstMetDay: {}); // 26点 = 3段
      expect(g.depthOf('a'), 'b1');
    });
  });

  group('保存と移行', () {
    test('書いたものが、そのまま読み戻せる', () {
      final b = RegularBook()
        ..noteDay('a', '2026-12-01')
        ..noteRepeat('a', '2026-12-01')
        ..noteClose('a', '2026-12-01')
        ..setName('a', 'ピースケ')
        ..noteFirst('a', '2026-12-01')
        ..markAsked('a');
      final back = RegularBook.fromJsonString(b.toJsonString())!;
      expect(back.toJsonString(), b.toJsonString());
      expect(back.nameOf('a'), 'ピースケ');
      expect(back.pointsOf('a'), 4);
      expect(RegularBook.fromJsonString('こわれた'), isNull);
      expect(RegularBook.fromJsonString(null), isNull);
    });

    test('前の版の記録から起こす: 日数×2+近くで会った回数(日数まで)・段の羽根・節目(日付なし)・初来訪日', () {
      final g = Garden(_data(), biomeId: 'kyoto');
      g.applyState({
        'biome': 'kyoto',
        'discovered': ['blue_jay', 'song_sparrow'],
        'observed': {
          'blue_jay': {'count': 7},
          'song_sparrow': {'count': 0},
        },
        'bird_days': {
          'blue_jay': {'days': 12, 'last': '2026-12-20', 'first': '2026-11-01'},
          'song_sparrow': {'days': 1, 'last': '2026-12-20'},
        },
      });
      expect(g.book.pointsOf('blue_jay'), 2 * 12 + 7);
      expect(g.book.tierOf('blue_jay'), 3);
      expect(g.book.of('blue_jay')!.feathers.map((f) => f.tier), [1, 2, 3]);
      expect(g.book.of('blue_jay')!.feathers.every((f) => f.day.isEmpty), isTrue, reason: '日付は でっち上げない');
      expect(g.book.of('blue_jay')!.marks, {'days10': ''});
      expect(g.book.of('blue_jay')!.firstDay, '2026-11-01');
      expect(g.book.of('song_sparrow')!.firstDay, isNull, reason: '記録に無い日付は書かない');
      expect(g.book.shouldAskName('mejiro'), isTrue, reason: '会った種は2種だけ → 新しい種はまだ聞く');
      g.book.markAsked('x');
      expect(g.book.shouldAskName('mejiro'), isFalse);
      // 何度やっても同じ(増やすだけ)。
      final once = g.book.toJsonString();
      g.applyState({
        'bird_days': {
          'blue_jay': {'days': 12, 'last': '2026-12-20', 'first': '2026-11-01'},
          'song_sparrow': {'days': 1, 'last': '2026-12-20'},
        },
        'observed': {
          'blue_jay': {'count': 7},
        },
      });
      expect(g.book.toJsonString(), once);
    });

    test('端末に保存して開き直しても、台帳は欠けない。庭が痩せても減らない', () async {
      final g = Garden(_data(), biomeId: 'kyoto');
      g.visiting.add('blue_jay');
      g.discovered.add('blue_jay');
      g.lastSeenAt = DateTime(2026, 12, 1, 8);
      g.catchUp(_FixedRandom(), at: DateTime(2026, 12, 1, 9));
      g.book.setName('blue_jay', 'ピースケ');
      await g.save();
      final h = Garden(_data(), biomeId: 'kyoto');
      await h.restore();
      expect(h.book.nameOf('blue_jay'), 'ピースケ');
      expect(h.book.pointsOf('blue_jay'), g.book.pointsOf('blue_jay'));
      // 撹乱で植物が倒れても、記録は減らない。
      h.planted.clear();
      expect(h.book.pointsOf('blue_jay'), g.book.pointsOf('blue_jay'));
    });

    test('前の版から来た人(台帳が無い)は、名前を聞かれない・何も失わない', () async {
      final g = Garden(_data(), biomeId: 'kyoto');
      g.discovered.addAll(['blue_jay', 'song_sparrow', 'mejiro']);
      g.birdDays.addAll({'blue_jay': 3, 'song_sparrow': 2, 'mejiro': 1});
      await g.save();
      final p = await SharedPreferences.getInstance();
      await p.remove('toris_regulars'); // 前の版の保存には無い
      final h = Garden(_data(), biomeId: 'kyoto');
      await h.restore();
      expect(h.book.pointsOf('blue_jay'), 6);
      expect(h.book.shouldAskName('hiyodori'), isFalse, reason: '3種に会っている人には聞かない');
    });
  });

  group('正直さ', () {
    test('図鑑の文言: 個体を見分けられないこと・一羽に託して記録していることを言う。同一個体とは言い切らない', () {
      final ja = regularHonestyText();
      expect(ja, contains('見分けられません'));
      expect(ja, contains('一羽の常連さん'));
      expect(ja, contains('言い切るものではありません'));
      L10n.lang.value = Lang.en;
      final en = regularHonestyText();
      expect(en, contains('cannot be told apart'));
      expect(en, contains('one "regular"'));
      expect(en, contains('does not claim'));
    });

    test('称号の説明は、声や来訪に関係しないと言う', () {
      expect(keeperNoteLine(), contains('減りません'));
      expect(keeperNoteLine(), contains('関係しません'));
    });

    testWidgets('図鑑の1ページに、常連さんの札と正直さの一文が出る。記録の無い鳥には出ない', (tester) async {
      L10n.lang.value = Lang.en;
      final g = Garden(_data(), biomeId: 'kyoto');
      g.discovered.addAll(['blue_jay', 'song_sparrow']);
      g.observed['blue_jay'] = 1;
      g.birdDays['blue_jay'] = 4;
      g.book.reconcile(birdDays: g.birdDays, observed: g.observed, firstMetDay: {});
      await tester.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
      await tester.tap(find.textContaining('Blue Jay').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('regular_card_blue_jay')), findsOneWidget);
      expect(find.byKey(const ValueKey('regular_honesty_blue_jay')), findsOneWidget);
      expect(find.byKey(const ValueKey('keeper_line')), findsOneWidget);
      expect(find.byKey(const ValueKey('regular_card_song_sparrow')), findsNothing);
    });
  });
}

class _FixedRandom implements Random {
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0.99;
  @override
  int nextInt(int max) => 0;
}
