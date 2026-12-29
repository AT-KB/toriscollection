// 庭のかざり(水場)と、ラジオの合唱の見せ方(issue #67)。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/decor.dart';
import 'package:toris_app/garden/seeds.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_app/radio/chorus.dart';

Map<String, dynamic> _j(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  group('水場(見た目だけ)', () {
    test('買い切り: 払って1つだけ。足りない・持っている・知らないは何も変えない', () {
      final p = SeedPocket(balance: 10);
      expect(p.buyDecor('nope'), isFalse);
      expect(p.balance, 10);
      expect(p.buyDecor(kDecorBirdBath), isTrue);
      expect(p.balance, 10 - kDecorCost[kDecorBirdBath]!);
      expect(p.buyDecor(kDecorBirdBath), isFalse, reason: '二重に払わない');
      expect(p.balance, 2);
      final q = SeedPocket(balance: 7);
      expect(q.buyDecor(kDecorBirdBath), isFalse, reason: '足りないときは何も減らない');
      expect(q.balance, 7);
      expect(q.decor, isEmpty);
    });
    test('保存して読み直しても残る。知らない鍵・壊れた値は静かに捨てる', () {
      final p = SeedPocket(balance: 9)..buyDecor(kDecorBirdBath);
      final r = SeedPocket.fromJsonString(p.toJsonString())!;
      expect(r.decor, {kDecorBirdBath});
      final bad = SeedPocket.fromJsonString('{"b":3,"d":["x",5,"$kDecorBirdBath"]}')!;
      expect(bad.decor, {kDecorBirdBath});
      expect(SeedPocket.fromJsonString('{"b":3,"d":"oops"}')!.decor, isEmpty);
      // 前の版の保存(かざりの項目なし)も読める。
      expect(SeedPocket.fromJsonString('{"b":4}')!.decor, isEmpty);
    });
    test('かざりを持っていてもたねは減らない・毎日ぶんも変わらない(来訪の式に渡す物がそもそも無い)', () {
      final a = SeedPocket(balance: 0)..accrualDay = '2027-01-01';
      final b = SeedPocket(balance: 0)
        ..accrualDay = '2027-01-01'
        ..decor.add(kDecorBirdBath);
      expect(a.accrue(DateTime(2027, 1, 4)), b.accrue(DateTime(2027, 1, 4)));
    });
    for (final scene in ['satoyama', 'backyard']) {
      test('$scene: 水盤は止まれる場所・植える場所に掛からない(鳥が水盤に埋まらない)', () {
        final j = _j('assets/garden/$scene.json');
        final w = (j['w'] as num).toDouble(), h = (j['h'] as num).toDouble();
        expect(kBasinX1 <= w && kBasinY1 <= h, isTrue, reason: '絵の中に収まる');
        for (final p in (j['perches'] as List)) {
          final x = (p['x'] as num).toDouble(), y = (p['y'] as num).toDouble();
          // 鳥は足の点より上に立つ。足の点が水盤の高さ以下(手前)で、横が近いものだけ「掛かる」。
          // (鳥は水盤より手前の層。横に少し並ぶのはかまわない。)
          final hit = x > kBasinX0 - 60 && x < kBasinX1 + 60 && y > kBasinY0 - 20;
          expect(hit, isFalse, reason: '${p['kind']} ($x,$y) が水盤に近すぎる');
        }
      });
    }
    for (final land in ['kyoto', 'charlotte']) {
      test('$land: 植物の切り抜きと重ならない', () {
        final j = _j('assets/garden/plants/$land/plants_$land.json');
        (j['plants'] as Map).forEach((kind, spots) {
          (spots as Map).forEach((sp, e) {
            final x0 = (e['x0'] as num), y0 = (e['y0'] as num);
            final x1 = x0 + (e['w'] as num), y1 = y0 + (e['h'] as num);
            final overlap = x0 < kBasinX1 && x1 > kBasinX0 && y0 < kBasinY1 && y1 > kBasinY0;
            expect(overlap, isFalse, reason: '$kind/$sp');
          });
        });
      });
    }
    testWidgets('描ける(例外なし)', (tester) async {
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 540, height: 675, child: CustomPaint(painter: BirdBathPainter(1080, 1350))),
      ));
      expect(tester.takeException(), isNull);
    });
    test('文言: 来る鳥は変わらないと言い、日本語の辞書もある', () {
      L10n.lang.value = Lang.ja;
      expect(t('A garden decoration. It does not change which birds come.'), contains('変わりません'));
      expect(t('Stone water basin'), isNot('Stone water basin'));
      L10n.lang.value = Lang.en;
    });
  });

  group('ラジオの合唱の見せ方', () {
    test('羽数の合計と種数。会っていない・鳴いていないときは出さない', () {
      final c = chorusInfo(met: 5, total: 23, flocks: [3, 1, 2]);
      expect([c.met, c.total, c.species, c.voices], [5, 23, 3, 6]);
      expect(c.show, isTrue);
      expect(c.layered, isTrue);
      expect(chorusInfo(met: 1, total: 23, flocks: [1]).layered, isFalse, reason: '1羽目はソロ');
      expect(chorusInfo(met: 0, total: 23, flocks: const []).show, isFalse);
      expect(chorusInfo(met: 2, total: 23, flocks: const []).show, isFalse);
    });
    test('数字は事実の範囲に収める(会った数が全体を超えない・羽数は1以上)', () {
      final c = chorusInfo(met: 9, total: 4, flocks: [0, -2]);
      expect(c.total, 9);
      expect(c.voices, 2);
    });
    test('文言は両方の言語で会った数が入り、分母は入らない(#142)', () {
      expect(chorusText(5, 3, 6), contains('met here: 5'));
      expect(chorusText(5, 3, 6), isNot(contains('23')));
      L10n.lang.value = Lang.ja;
      expect(chorusText(5, 3, 6), contains('会った鳥 5種'));
      expect(chorusText(5, 3, 6), isNot(contains('/')));
      L10n.lang.value = Lang.en;
    });
  });
}
