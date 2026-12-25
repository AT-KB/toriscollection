/// 庭のちびドットの生命感(issue #47、`scene_life.dart`)。
///
/// 見ること:
///  L1 姿勢は**ドット単位**で、小さな範囲に収まる(格子から外れない・鳥が飛んでいかない)
///  L2 同じ入力なら同じ姿勢(決まった動き)。鳥ごとに位相が違う(同じ拍にならない)
///  L3 アーキタイプは分類として確かな種だけ。ほかは枝とまり。警戒心は飛び立ちの長さにだけ効く
///  L4 飛び立ちは数秒で必ず戻り、最後は元の位置(罰にならない)
///  L5 近い2羽は向きがそろう。遠い・段が違う鳥はそろえない(居る場所の近さだけ)
///  L6 画面の上: 動いてよいときだけ時計が回る。「動きを減らす」では回らず、元の位置のまま
///  L7 驚いた鳥は数秒見えなくなり、戻る(記録には触れない)
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/scene_life.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('L1 姿勢はドット単位で、範囲は小さい(10分ぶん、全アーキタイプ)', () {
    for (final id in [
      'suzume', 'mejiro', 'downy_woodpecker', 'ruby_throated_hummingbird', 'aosagi'
    ]) {
      final p = lifeParamsFor(id, {'wariness': 0.5});
      for (var i = 0; i < 6000; i++) {
        for (final sing in [false, true]) {
          final q = lifePose(id, p, i * 0.1, singing: sing);
          expect(q.dx.abs(), lessThanOrEqualTo(2), reason: '$id $i');
          expect(q.dy, inInclusiveRange(-3, 2), reason: '$id $i');
        }
      }
    }
  });

  test('L2 同じ入力なら同じ。鳥ごとに位相が違い、同じ拍にならない', () {
    final a = lifeParamsFor('suzume', null), b = lifeParamsFor('mejiro', null);
    expect(lifePose('suzume', a, 12.3), lifePose('suzume', a, 12.3));
    var differ = 0;
    for (var i = 0; i < 600; i++) {
      if (lifePose('suzume', a, i * 0.1) != lifePose('mejiro', b, i * 0.1)) differ++;
    }
    expect(differ, greaterThan(50));
    // 動かない時間だけではない(つつく・見まわす・羽づくろい等が実際に出る)。
    final seen = <LifePose>{
      for (var i = 0; i < 3000; i++) lifePose('suzume', a, i * 0.05)
    };
    expect(seen.length, greaterThan(5));
  });

  test('L3 アーキタイプ: 確かな分類だけ。警戒心は飛び立ちの長さにだけ効く', () {
    LifeArchetype of(String id) => lifeParamsFor(id, null).archetype;
    expect(of('downy_woodpecker'), LifeArchetype.trunk);
    expect(of('ruby_throated_hummingbird'), LifeArchetype.hover);
    expect(of('aosagi'), LifeArchetype.water);
    expect(of('suzume'), LifeArchetype.ground);
    expect(of('mejiro'), LifeArchetype.perch);
    expect(of('no_such_bird'), LifeArchetype.perch);
    final shy = lifeParamsFor('mejiro', {'wariness': 0.9});
    final bold = lifeParamsFor('mejiro', {'wariness': 0.1});
    expect(shy.flushSeconds, greaterThan(bold.flushSeconds));
    expect(shy.flushSeconds, lessThan(4.0)); // 数秒で戻る
    // ホバリングは休まずに動き、歌う動きの重みは0(声が無い鳥が歌うふりをしない)。
    expect(lifeParamsFor('ruby_throated_hummingbird', null).sing, 0);
    expect(lifeParamsFor('aosagi', null).sing, 0);
  });

  test('L4 飛び立ち: 見えなくなり、数秒で戻り、最後は元の位置', () {
    const away = 2.4;
    var hid = false, back = false;
    for (var i = 0; i <= 80; i++) {
      final t = i * 0.05;
      final f = flushPose(t, away);
      if (f.hidden) hid = true;
      if (hid && !f.hidden) back = true;
    }
    expect(hid, isTrue);
    expect(back, isTrue);
    expect(flushPose(away + 0.7, away).pose, LifePose.zero);
    expect(flushPose(away + 0.7, away).hidden, isFalse);
    expect(flushDone(away + 0.7, away), isTrue);
    expect(flushDone(1.0, away), isFalse);
  });

  test('L5 向きをそろえる: 近い2羽だけ。段が違う・遠い鳥はそのまま', () {
    ({double x, double y, double z, String tier}) at(double x, String tier) =>
        (x: x, y: 0, z: 0, tier: tier);
    final r = alignedFlips(
        {'a': at(0, 'b1'), 'b': at(1.0, 'b1'), 'c': at(9, 'b1'), 'd': at(0.5, 'b2')},
        {'a': true, 'b': false, 'c': false, 'd': false});
    expect(r['b'], isTrue); // 近い → IDの小さいほうに合わせる
    expect(r['c'], isFalse); // 遠い
    expect(r['d'], isFalse); // 段が違う
    expect(r['a'], isTrue);
  });

  Future<void> pump(WidgetTester tester, {required bool reduce, Set<String> scare = const {}}) async {
    final s = sceneOf('kyoto');
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: Scaffold(
            body: SizedBox(
              width: 400,
              child: TreeScene(
                scene: s,
                birds: [
                  PerchedBird(
                      id: 'suzume',
                      english: 'suzume',
                      depth: 'b1',
                      chibi: 'assets/sprites/chibi/suzume.png',
                      dots: chibiSizes()['suzume'],
                      data: const {'wariness': 0.2}),
                ],
                life: true,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('L6 動いてよいときだけ時計が回る。「動きを減らす」では回らない', (tester) async {
    final before0 = TreeSceneLifeProbe.redraws;
    await pump(tester, reduce: true);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(TreeSceneLifeProbe.redraws, before0, reason: '動きを減らす: 描き直さない');

    await pump(tester, reduce: false);
    final before = TreeSceneLifeProbe.redraws;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    final n = TreeSceneLifeProbe.redraws - before;
    expect(n, greaterThan(3), reason: '動いてよい: そぶりで描き直される');
    // 30秒で描き直しは 30秒×30回 を大きく下回る(約8回/秒の刻みのうち、姿勢が変わったときだけ)。
    expect(n, lessThan(30 * 30 ~/ 3));
    // 止める(画面を外す)。時計が残らない。
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('L7 驚くと数秒見えなくなり、戻る(置き場所の記録は変わらない)', (tester) async {
    final s = sceneOf('kyoto');
    Widget app(String? scare) => MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: false),
              child: Scaffold(
                body: SizedBox(
                  width: 400,
                  child: TreeScene(
                    scene: s,
                    scare: scare,
                    birds: [
                      PerchedBird(
                          id: 'suzume',
                          english: 'suzume',
                          depth: 'b1',
                          chibi: 'assets/sprites/chibi/suzume.png',
                          dots: chibiSizes()['suzume'],
                          data: const {'wariness': 0.9}),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(app(null));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('perch_img_suzume')), findsOneWidget);
    await tester.pumpWidget(app('hawk'));
    var wasHidden = false;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 125));
      if (find.byKey(const ValueKey('perch_img_suzume')).evaluate().isEmpty) {
        wasHidden = true;
      }
    }
    expect(wasHidden, isTrue, reason: '飛び立って見えなくなる');
    await tester.pumpWidget(app(null));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 125));
    }
    expect(find.byKey(const ValueKey('perch_img_suzume')), findsOneWidget,
        reason: '数秒で戻る');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
