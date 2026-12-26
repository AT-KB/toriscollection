// 庭のかざり(置き石・草むら・柵)とポストカードの枠(issue #69)。
// 守ること: 見た目だけ / 買ったものは減らない / 出す・しまう・付け替え・外すは無料 / 鳥の足元・植物・文字に被らない。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/decor.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/postcard.dart';
import 'package:toris_app/garden/postcard_frame.dart';
import 'package:toris_app/garden/seeds.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  setUp(() => L10n.lang.value = Lang.ja);

  group('かざり: 出す・しまう', () {
    test('買うと出る。しまっても持ち物は減らず、たねも戻らず、出し直しは無料', () {
      final p = SeedPocket(balance: 20);
      expect(p.buyDecor(kDecorTuft), isTrue);
      expect(p.decorShown, {kDecorTuft});
      final bal = p.balance;
      expect(p.setDecorShown(kDecorTuft, false), isTrue);
      expect(p.decor, {kDecorTuft}, reason: '持ち物は減らない');
      expect(p.decorShown, isEmpty);
      expect(p.balance, bal, reason: 'しまってもたねは戻らず、減りもしない');
      expect(p.setDecorShown(kDecorTuft, true), isTrue);
      expect(p.balance, bal, reason: '出し直しは無料');
      expect(p.buyDecor(kDecorTuft), isFalse, reason: '二重に払わない');
    });
    test('持っていないものは出せない(何も変えない)', () {
      final p = SeedPocket(balance: 20);
      expect(p.setDecorShown(kDecorFence, true), isFalse);
      expect(p.decor, isEmpty);
      expect(p.decorStowed, isEmpty);
    });
    test('保存して読み直しても、持ち物・しまったものが残る。前の版の保存は「全部出ている」', () {
      final p = SeedPocket(balance: 30)
        ..buyDecor(kDecorBirdBath)
        ..buyDecor(kDecorFence)
        ..setDecorShown(kDecorFence, false);
      final r = SeedPocket.fromJsonString(p.toJsonString())!;
      expect(r.decor, {kDecorBirdBath, kDecorFence});
      expect(r.decorShown, {kDecorBirdBath});
      final old = SeedPocket.fromJsonString('{"b":3,"d":["$kDecorBirdBath"]}')!;
      expect(old.decorShown, {kDecorBirdBath}, reason: '#67 の保存(水場を持っている)はそのまま出る');
      // 持っていないものをしまったことにする壊れた保存は静かに捨てる。
      final bad = SeedPocket.fromJsonString('{"b":3,"ds":["$kDecorTuft","x"]}')!;
      expect(bad.decorStowed, isEmpty);
    });
    test('値段は表の全部が正の整数で、かざりは4種', () {
      expect(kDecorCost.length, 4);
      for (final c in kDecorCost.values) {
        expect(c, greaterThan(0));
      }
    });
  });

  group('かざり: 絵の上の置き場所', () {
    test('下の縁の帯: 3種は絵の中に収まり、互いに・水盤とも重ならない', () {
      final rs = [for (final e in kBandX.entries) e.value];
      for (final r in rs) {
        expect(r.$1 >= 0 && r.$2 <= 1080, isTrue);
      }
      final all = [...rs, (kBasinX0, kBasinX1)]..sort((a, b) => a.$1.compareTo(b.$1));
      for (var i = 1; i < all.length; i++) {
        expect(all[i].$1 >= all[i - 1].$2, isTrue, reason: '横に重ならない');
      }
      expect(kBandY1 <= 1350 && kBandY0 < kBandY1, isTrue);
    });
    for (final scene in ['satoyama', 'backyard']) {
      test('$scene: 帯は止まれる場所に掛からない(鳥が埋まらない)', () {
        final j = _j('assets/garden/$scene.json');
        for (final p in (j['perches'] as List)) {
          final x = (p['x'] as num).toDouble(), y = (p['y'] as num).toDouble();
          for (final e in kBandX.entries) {
            final hit = x > e.value.$1 - 20 && x < e.value.$2 + 20 && y > kBandY0 - 8;
            expect(hit, isFalse, reason: '${e.key} が ${p['kind']} ($x,$y) に近すぎる');
          }
        }
      });
    }
    for (final land in ['kyoto', 'charlotte']) {
      test('$land: 植物の切り抜きと重ならない', () {
        final j = _j('assets/garden/plants/$land/plants_$land.json');
        (j['plants'] as Map).forEach((kind, spots) {
          (spots as Map).forEach((sp, e) {
            final y1 = (e['y0'] as num) + (e['h'] as num);
            expect(y1 <= kBandY0, isTrue, reason: '$kind/$sp が帯に掛かる');
          });
        });
      });
    }
    testWidgets('3種とも描ける(例外なし)', (tester) async {
      for (final id in kBandX.keys) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
              width: 540, height: 675, child: CustomPaint(painter: BandDecorPainter(id, 1080, 1350))),
        ));
        expect(tester.takeException(), isNull, reason: id);
      }
    });
    test('文言: 見た目だけと、出す・しまうが無料と言う(日本語の辞書もある)', () {
      final s = t('Garden decorations are only for looks. They do not change which birds come. You can put them out or put them away any time, for free.');
      expect(s, contains('見た目だけ'));
      expect(s, contains('無料'));
      for (final n in ['Garden pebbles', 'Grass tuft', 'Low fence']) {
        expect(t(n), isNot(n));
      }
    });
  });

  group('ポストカードの枠', () {
    test('買うと選ばれる。付け替え・外しは無料で、持ち物は減らない', () {
      final p = SeedPocket(balance: 20);
      expect(p.buyFrame(kFrameLeaf), isTrue);
      expect(p.frame, kFrameLeaf);
      final bal = p.balance;
      expect(p.selectFrame(null), isTrue);
      expect(p.frame, isNull);
      expect(p.frames, {kFrameLeaf}, reason: '外しても持ち物は減らない');
      expect(p.selectFrame(kFrameLeaf), isTrue);
      expect(p.balance, bal);
      expect(p.selectFrame(kFrameDots), isFalse, reason: '持っていない枠には替えられない');
      expect(p.frame, kFrameLeaf);
      expect(p.buyFrame(kFrameLeaf), isFalse);
      final q = SeedPocket(balance: 4);
      expect(q.buyFrame(kFramePaper), isFalse, reason: '足りないときは何も減らない');
      expect(q.balance, 4);
      expect(q.frame, isNull);
    });
    test('保存して読み直しても残る。壊れた値・持っていない枠の選択は静かに捨てる', () {
      final p = SeedPocket(balance: 30)
        ..buyFrame(kFramePaper)
        ..buyFrame(kFrameDots)
        ..selectFrame(kFramePaper);
      final r = SeedPocket.fromJsonString(p.toJsonString())!;
      expect(r.frames, {kFramePaper, kFrameDots});
      expect(r.frame, kFramePaper);
      expect(SeedPocket.fromJsonString('{"b":3,"fs":"$kFrameLeaf"}')!.frame, isNull);
      expect(SeedPocket.fromJsonString('{"b":3,"fr":"oops"}')!.frames, isEmpty);
      expect(SeedPocket.fromJsonString('{"b":3}')!.frame, isNull);
    });
    test('枠は文字の余白(カード幅の .07)より内側に収まる', () {
      expect(kFrameThickness, lessThan(0.07));
      expect(kFrameCost.length, 3);
    });
    testWidgets('3種とも描ける(例外なし)', (tester) async {
      for (final id in kFrameCost.keys) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(width: 280, height: 350, child: CustomPaint(painter: PostcardFramePainter(id))),
        ));
        expect(tester.takeException(), isNull, reason: id);
      }
    });

    Garden gardenWithBird() {
      final data = GardenData(_j('assets/data/birds.json'), _j('assets/data/plants.json'),
          _j('assets/data/insects.json'), _j('assets/data/biomes.json'),
          _j('assets/data/season_offset.json'), _j('assets/data/predators.json'));
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      final b = data.birds.keys.first;
      g.discovered.add(b);
      g.visiting.add(b);
      return g;
    }

    testWidgets('板: 試し見はたねを減らさない。迎えると減って選ばれる。外すのは無料', (tester) async {
      final g = gardenWithBird();
      g.pocket.balance = 12;
      var saves = 0;
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (ctx) => Scaffold(
                  body: TextButton(
                      onPressed: () => showPostcardSheet(ctx, g,
                          sharer: (png, text) async {},
                          onChanged: () async => saves++,
                          now: DateTime(2026, 12, 25)),
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('postcard_frame')), findsNothing, reason: '既定は枠なし');
      await tester.ensureVisible(find.byKey(const ValueKey('frame_$kFrameLeaf')));
      await tester.tap(find.byKey(const ValueKey('frame_$kFrameLeaf')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('postcard_frame')), findsOneWidget, reason: '試し見');
      expect(g.pocket.balance, 12, reason: '試し見ではたねは減らない');
      expect(g.pocket.frames, isEmpty);
      final share = tester.widget<FilledButton>(find.byKey(const ValueKey('postcard_share')));
      expect(share.onPressed, isNull, reason: '迎える前の枠は共有に載せない');
      await tester.ensureVisible(find.byKey(const ValueKey('frame_buy')));
      await tester.tap(find.byKey(const ValueKey('frame_buy')));
      await tester.pumpAndSettle();
      expect(g.pocket.balance, 12 - kFrameCost[kFrameLeaf]!);
      expect(g.pocket.frame, kFrameLeaf);
      expect(saves, greaterThan(0));
      final share2 = tester.widget<FilledButton>(find.byKey(const ValueKey('postcard_share')));
      expect(share2.onPressed, isNotNull);
      final after = g.pocket.balance;
      await tester.ensureVisible(find.byKey(const ValueKey('frame_none')));
      await tester.tap(find.byKey(const ValueKey('frame_none')));
      await tester.pumpAndSettle();
      expect(g.pocket.frame, isNull);
      expect(g.pocket.balance, after, reason: '外すのは無料');
      await tester.ensureVisible(find.byKey(const ValueKey('frame_$kFrameLeaf')));
      await tester.tap(find.byKey(const ValueKey('frame_$kFrameLeaf')));
      await tester.pumpAndSettle();
      expect(g.pocket.frame, kFrameLeaf);
      expect(g.pocket.balance, after, reason: '付け直しも無料');
    });
    testWidgets('板: 足りないときは責めず、何も減らない', (tester) async {
      final g = gardenWithBird();
      g.pocket.balance = 1;
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (ctx) => Scaffold(
                  body: TextButton(
                      onPressed: () => showPostcardSheet(ctx, g, now: DateTime(2026, 12, 25)),
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('frame_$kFrameDots')));
      await tester.tap(find.byKey(const ValueKey('frame_$kFrameDots')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('frame_buy')));
      await tester.tap(find.byKey(const ValueKey('frame_buy')));
      await tester.pump();
      expect(find.textContaining('足りません'), findsOneWidget);
      expect(g.pocket.balance, 1);
      expect(g.pocket.frames, isEmpty);
    });
  });
}
