/// 電池の約束(仕様 `2026-11-29_庭の見た目_仕様と受け入れ基準.md` §1-3・§1-4、受け入れ基準 D5〜D8)。
///
///  - D5 つつくと跳ねる(今のまま)。「動きを減らす」では、跳ねずにその場で向きを変える。
///  - D6 「動きを減らす」なら、動くものは無い(移る物はその場で行き先に置く)。
///  - D7 庭が見えていない(別のタブ・アプリが裏・スクロールで外)あいだ、描き直しが0回
///       (偽の時計で1秒進めて数える)。
///  - D8 見えているあいだ、描き直しは毎秒30回以下。
///
/// 「描き直し」は、庭が自分から頼んだ描き直し([SceneMotion.debugRedraws])で数える。
/// 見えていない間は、ほかに何も描き直しを頼んでいないこと(次の画が予約されていないこと)も見る。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/scene_motion.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart' show loadScene;

/// 1羽(絵の無い代役)を [depth] の枝に。
List<PerchedBird> _one(String depth) =>
    [PerchedBird(id: 'b0', english: 'Bird', depth: depth)];

Widget _scene(List<PerchedBird> birds,
        {bool tab = true, bool reduce = false, ScrollController? scroll}) =>
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: Scaffold(
            body: TickerMode(
              enabled: tab,
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(children: [
                  // 庭は京都の里山の絵(鳥はその上の場所に置かれる)。
                  SizedBox(
                      width: 400,
                      child: TreeScene(scene: loadScene('satoyama'), birds: birds)),
                  const SizedBox(height: 3000),
                ]),
              ),
            ),
          ),
        ),
      ),
    );

Offset _at(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(const ValueKey('perch_b0')));

/// 偽の時計で [seconds] 秒、画面の速さ(60回/秒)で進める。
Future<void> _run(WidgetTester tester, double seconds) async {
  final n = (seconds * 60).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// 段が変わった鳥は、隣から隣へ何回か跳んで追いつく(1回 700ms。設計 §4)。着くまで1秒ずつ進め、
/// **どの1秒も描き直しは30回以下**を確かめる。着いたら(描き直しの無い1秒が来たら)、かかった秒数を返す。
Future<int> _runUntilStill(WidgetTester tester) async {
  for (var sec = 1; sec <= 20; sec++) {
    SceneMotion.debugRedraws = 0;
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, lessThanOrEqualTo(30),
        reason: '$sec 秒目に ${SceneMotion.debugRedraws} 回');
    if (SceneMotion.debugRedraws == 0) return sec;
  }
  fail('20秒たっても止まらない');
}

void main() {
  setUp(() => SceneMotion.debugRedraws = 0);

  // ── 描き方に依らない部品(3D の庭でも使う)──
  test('動いてよいのは、前面・庭のタブ・画面に見えている、の3つがそろい「動きを減らす」がオフのときだけ', () {
    for (final fg in [true, false]) {
      for (final tab in [true, false]) {
        for (final screen in [true, false]) {
          for (final reduce in [true, false]) {
            final g = MotionGate(
                foreground: fg, tabVisible: tab, onScreen: screen, reduceMotion: reduce);
            expect(g.visible, fg && tab && screen, reason: '$g');
            expect(g.animate, fg && tab && screen && !reduce, reason: '$g');
          }
        }
      }
    }
  });

  test('D8: 描き直しの上限 — 毎秒30回まで(画面が毎秒60回・120回でも)', () {
    for (final hz in [60, 90, 120]) {
      final b = FrameBudget();
      var drawn = 0;
      for (var i = 0; i < hz; i++) {
        if (b.take(i / hz)) drawn++;
      }
      expect(drawn, lessThanOrEqualTo(30), reason: '$hz Hz');
      expect(drawn, greaterThanOrEqualTo(29), reason: '$hz Hz で間引きすぎない');
    }
  });

  testWidgets('D8: 遠くへ移るとき(毎回位置が変わるとき)も、描き直しは毎秒30回まで', (tester) async {
    // 短い移動は、刻みが細かくても位置が変わる回数が少ない(2026-12-02、刻みを毎秒60回に
    // 壊しても鳥の試験が落ちなかった)。ここでは1回の刻みごとに必ず位置が変わる距離で数える。
    final m = SceneMotion();
    addTearDown(m.dispose);
    var notified = 0;
    m.addListener(() => notified++);
    m.place('far', const Offset(0, 0));
    m.place('far', const Offset(5000, 0));
    expect(m.moving, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(notified, inInclusiveRange(15, 30), reason: '1秒で $notified 回');
    expect(m.shown('far'), const Offset(5000, 0), reason: '700ms で着く');
    expect(m.moving, isFalse);
    notified = 0;
    await tester.pump(const Duration(seconds: 1));
    expect(notified, 0, reason: '着いたら刻まない');
  });

  testWidgets('D6・D7: 動いてはいけない間に行き先が変わったら、刻まずにその場で置く', (tester) async {
    for (final g in const [
      MotionGate(reduceMotion: true),
      MotionGate(tabVisible: false),
      MotionGate(foreground: false),
      MotionGate(onScreen: false),
    ]) {
      final m = SceneMotion();
      var notified = 0;
      m.addListener(() => notified++);
      m.place('b', const Offset(0, 0));
      m.updateGate(g);
      expect(m.place('b', const Offset(400, 0)), const Offset(400, 0), reason: '$g');
      expect(m.moving, isFalse, reason: '$g');
      await tester.pump(const Duration(seconds: 1));
      expect(notified, 0, reason: '$g');
      m.dispose();
    }
  });

  // ── いまの2Dの庭 ──
  testWidgets('D8: 見えているあいだ、移る鳥の描き直しは毎秒30回以下。ドットの格子のまま動く', (tester) async {
    await tester.pumpWidget(_scene(_one('b3')));
    await tester.pump();
    final from = _at(tester);
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(_scene(_one('b1'))); // 奥の枝から手前の枝へ
    final ys = <double>{};
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      ys.add(_at(tester).dy);
    }
    expect(SceneMotion.debugRedraws, inInclusiveRange(1, 30), reason: '1秒で ${SceneMotion.debugRedraws} 回');
    expect(_at(tester), isNot(from), reason: '移っていない');
    expect(ys.length, greaterThan(2), reason: '途中を通って移る(飛ばない)');
    // 奥から手前へは、隣から隣へ何回か跳ぶ。着くまでのどの1秒も30回以下。
    final secs = await _runUntilStill(tester);
    expect(secs, greaterThan(1), reason: '奥の枝から手前までは1回では跳べない');
    final there = _at(tester);
    await _run(tester, 1);
    expect(_at(tester), there, reason: '着いたら動かない');
    expect(SceneMotion.debugRedraws, 0, reason: '止まったら描き直さない');
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '止まったあとに次の画が予約されている');
  });

  // 中の段で見る(2026-12-14)。案Bの絵(大きな木なし)の奥の段は場所が細い列で、来たばかりの鳥の約18%が
  // 隣がどれも「閉じ込め」になる場所(g52・g67)に降りる。そこでつつくと、決まりどおり跳ばずに向きだけ変える
  // (設計 §4「隣が無ければ跳ばずに向きだけ変える」)ので、乱数しだいでこの試験が落ちた。中の段にはそういう場所が無い。
  testWidgets('D5: つつくと跳ねる(席の中で位置が変わる)', (tester) async {
    await tester.pumpWidget(_scene(_one('b2')));
    await tester.pump();
    final before = _at(tester);
    var moved = false;
    // 席の中の位置を引き直す(たまたま同じ値を引くことがあるので、数回まで)。
    for (var i = 0; i < 10 && !moved; i++) {
      await tester.tap(find.byKey(const ValueKey('perch_b0')));
      await _run(tester, 1);
      moved = _at(tester) != before;
    }
    expect(moved, isTrue);
    final flip = tester.widget<Transform>(find.byKey(const ValueKey('perch_flip_b0')));
    expect(flip.transform.storage[0], 1, reason: '向きは変えない');
  });

  testWidgets('D5: 「動きを減らす」では跳ねず、その場で向きだけ変える(もう一度つつくと戻る)', (tester) async {
    await tester.pumpWidget(_scene(_one('b3'), reduce: true));
    await tester.pump();
    final before = _at(tester);
    await tester.tap(find.byKey(const ValueKey('perch_b0')));
    await tester.pump();
    expect(_at(tester), before, reason: '跳ねていない');
    var flip = tester.widget<Transform>(find.byKey(const ValueKey('perch_flip_b0')));
    expect(flip.transform.storage[0], -1, reason: '左右が反転している');
    await tester.tap(find.byKey(const ValueKey('perch_b0')));
    await tester.pump();
    flip = tester.widget<Transform>(find.byKey(const ValueKey('perch_flip_b0')));
    expect(flip.transform.storage[0], 1, reason: 'もう一度で元の向き');
    expect(SceneMotion.debugRedraws, 0, reason: '動きは無い');
  });

  testWidgets('D6: 「動きを減らす」なら、枝を移る鳥はその場で行き先に置き、動きは無い', (tester) async {
    await tester.pumpWidget(_scene(_one('b3'), reduce: true));
    await tester.pump();
    await tester.pumpWidget(_scene(_one('b1'), reduce: true));
    await tester.pump();
    final there = _at(tester);
    await _run(tester, 1);
    expect(_at(tester), there, reason: '1回目の画で、もう行き先にいる');
    expect(SceneMotion.debugRedraws, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('D7: 庭のタブが選ばれていないあいだ、描き直しは0回。戻れば行き先にいる', (tester) async {
    await tester.pumpWidget(_scene(_one('b3')));
    await tester.pump();
    // 別のタブへ(main.dart は庭を TickerMode で包んで知らせる)。儀式は鳥を動かし続ける。
    await tester.pumpWidget(_scene(_one('b3'), tab: false));
    await tester.pump();
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(_scene(_one('b1'), tab: false));
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, 0, reason: '見えていないのに描き直した');
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 庭に戻ると、鳥は行き先にいる(途中で凍らない)。
    await tester.pumpWidget(_scene(_one('b1')));
    await tester.pump();
    final there = _at(tester);
    await _run(tester, 1);
    expect(_at(tester), there);
  });

  testWidgets('D7: アプリが裏にいるあいだ、描き直しは0回', (tester) async {
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await tester.pumpWidget(_scene(_one('b3')));
    await tester.pump();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(_scene(_one('b1')));
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, 0, reason: '裏にいるのに描き直した');
    // 裏にいる間は、画面の作り直しそのものが起きない(画が予約されない)。
    // 前面に戻ってから行き先へ移る(移る間は毎秒30回まで)。
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, inInclusiveRange(1, 30));
    // 隣から隣へ跳んで行き先へ。着くまでのどの1秒も30回以下で、着いたら止まる。
    await _runUntilStill(tester);
    final there = _at(tester);
    await _run(tester, 0.5);
    expect(_at(tester), there, reason: '行き先に着いたら動かない');
  });

  testWidgets('D7: スクロールで庭の絵が画面から外れているあいだ、描き直しは0回', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(_scene(_one('b3'), scroll: scroll));
    await tester.pump();
    scroll.jumpTo(1200); // 絵(高さ260)は、とうに上へ外れている
    await tester.pump();
    await tester.pump();
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(_scene(_one('b1'), scroll: scroll));
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, 0, reason: '画面の外なのに描き直した');
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 戻すと、鳥は行き先にいる。
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump();
    final there = _at(tester);
    await _run(tester, 1);
    expect(_at(tester), there);
  });

  testWidgets('驚き(リス・タカ)の動きも、見えている間だけ・毎秒30回まで', (tester) async {
    Widget scene(String? scare, {bool tab = true}) => MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: tab,
              child: SizedBox(
                width: 400,
                // リスとタカの居場所があるのはシャーロットの裏庭の絵。
                child: TreeScene(
                    scene: loadScene('backyard'),
                    birds: const [],
                    hasSquirrel: true,
                    hasRaptor: true,
                    scare: scare),
              ),
            ),
          ),
        );
    await tester.pumpWidget(scene(null));
    await tester.pump();
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(scene('hawk'));
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, inInclusiveRange(1, 30));
    await tester.pumpWidget(scene(null, tab: false));
    await tester.pump();
    SceneMotion.debugRedraws = 0;
    await tester.pumpWidget(scene('squirrel', tab: false));
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, 0);
  });
}
