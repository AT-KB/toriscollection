/// 近づくと逃げる・じっとしていると寄ってくる(企画部の案B)— **画面の上で**(情景 [TreeScene])。
///
/// 決まりそのものは `approach_test.dart`。ここは見え方と電池(案 §9):
///  - K2 絵に出ている鳥の数 = 来ている鳥の数
///  - K5 下がって、触らずに見ていれば戻る(偽の時計とタイマー)
///  - K6 寄ってきて、こちらを向いて(真ん中のほうへ反転)、後ろが光る
///  - K7 見えていない間(別のタブ・アプリが裏・スクロールで外)は何も起きない。描き直し0回
///  - K8 見えている間の描き直しは毎秒30回以下。待っている間は時計が回らない(描き直し0回)
///  - K9 「動きを減らす」でも下がる・戻る・寄るは同じに起きる(跳ばずにその場で。羽は出ない)
///  - K10 情景に数字・文字を出さない
///  - K11 羽は触れない・数えない・残らない
///  - 試作が無い(本番の版)とき、情景は今と同じ(絵に触れる口も無い)
///
/// 時計は試験の偽の時計(`tester.binding.clock`)を渡す。タイマーも偽の時計で進む。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/approach.dart';
import 'package:toris_app/garden/approach_proto.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/scene_motion.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

/// 偽の時計(秒)。
double Function() _clock(WidgetTester tester) =>
    () => tester.binding.clock.now().microsecondsSinceEpoch / 1e6;

ApproachController _ctl(
  WidgetTester tester, {
  int seed = 1,
  required Map<String, String> usual,
  Map<String, double>? w,
  ApproachSettings? settings,
}) {
  final c = ApproachController(
      random: Random(seed), clock: _clock(tester), settings: settings ?? ApproachSettings());
  c.sync(usual: usual, wPrime: w ?? {for (final k in usual.keys) k: 0.5});
  return c;
}

final _sizes = chibiSizes();

List<PerchedBird> _birds(Map<String, String> usual) => [
      for (final e in usual.entries)
        PerchedBird(
          id: e.key,
          english: e.key,
          depth: e.value,
          chibi: 'assets/sprites/chibi/${e.key}.png',
          dots: _sizes[e.key],
          data: {'color': '#9ab846'},
        )
    ];

Widget _scene(
  List<PerchedBird> birds, {
  ApproachController? ap,
  bool tab = true,
  bool reduce = false,
  ScrollController? scroll,
  String land = 'satoyama',
}) =>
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
                  SizedBox(
                      width: 400,
                      child: TreeScene(scene: loadScene(land), birds: birds, approach: ap)),
                  const SizedBox(height: 3000),
                ]),
              ),
            ),
          ),
        ),
      ),
    );

/// 偽の時計で [seconds] 秒、画面の速さ(60回/秒)で進める。
Future<void> _run(WidgetTester tester, double seconds) async {
  final n = (seconds * 60).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// 何も動いていない間は、大きく進めてよい(タイマーは偽の時計で起きる)。
Future<void> _wait(WidgetTester tester, double seconds) async {
  var left = seconds;
  while (left > 0) {
    final s = min(left, 1.0);
    await tester.pump(Duration(microseconds: (s * 1e6).round()));
    left -= s;
  }
}

Rect _rect(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey('perch_img_$id')));

/// 大きさが同じか(浮動小数の誤差は見ない)。
Matcher _sameSize(Size s) => predicate<Size>(
    (x) => (x.width - s.width).abs() < 1e-6 && (x.height - s.height).abs() < 1e-6, 'size $s');

bool _flipped(WidgetTester tester, String id) =>
    tester.widget<Transform>(find.byKey(ValueKey('perch_flip_$id'))).transform.storage[0] < 0;

/// 鳥のいないところ(絵の左上の角)。
Future<void> _touchPicture(WidgetTester tester) async {
  final r = tester.getRect(find.byKey(const ValueKey('scene_touch')));
  await tester.tapAt(r.topLeft + const Offset(3, 3));
}

/// [id] を、段が変わるまで 0.4秒おきにつつく。変わったら true。
Future<bool> _pokeUntilRetreat(WidgetTester tester, ApproachController ap, String id) async {
  final before = ap.tierOf(id);
  for (var i = 0; i < 60; i++) {
    await tester.tap(find.byKey(ValueKey('perch_$id')), warnIfMissed: false);
    await tester.pump();
    if (ap.tierOf(id) != before) return true;
    await _run(tester, 0.4);
  }
  return false;
}

void main() {
  setUp(() {
    SceneMotion.debugRedraws = 0;
    ApproachController.debugNotifies = 0;
  });

  testWidgets('試作が無ければ今と同じ: 絵に触れる口は無く、つつくと同じ段で横に跳ぶ', (tester) async {
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b3'})));
    await tester.pump();
    expect(find.byKey(const ValueKey('scene_touch')), findsNothing);
    final before = _rect(tester, 'mejiro');
    var moved = false;
    for (var i = 0; i < 10 && !moved; i++) {
      await tester.tap(find.byKey(const ValueKey('perch_mejiro')));
      await _run(tester, 1);
      moved = _rect(tester, 'mejiro') != before;
    }
    expect(moved, isTrue);
    expect(_rect(tester, 'mejiro').size, _sameSize(before.size), reason: '段は変わらない(大きさが同じ)');
    expect(_flipped(tester, 'mejiro'), isFalse);
  });

  testWidgets('つつきすぎると1段奥へ(ドットが小さくなる)。触らずに見ていれば戻る(K5、偽の時計)', (tester) async {
    final ap = _ctl(tester, seed: 3, usual: {'mejiro': 'b1'}, w: {'mejiro': 0.6});
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b1'}), ap: ap));
    await tester.pump();
    expect(find.byKey(const ValueKey('scene_touch')), findsOneWidget);
    final atB1 = _rect(tester, 'mejiro').size;
    expect(await _pokeUntilRetreat(tester, ap, 'mejiro'), isTrue);
    await _run(tester, 1); // 跳び終わるまで
    expect(ap.tierOf('mejiro'), 'b2');
    expect(_rect(tester, 'mejiro').width, lessThan(atB1.width), reason: '奥へ下がった(ドットが小さい)');
    // 触らずに見ている。6 + 20 × 0.6 + 3 = 21秒以内に戻る。
    final limit = 6 + 20 * 0.6 + 3;
    await _wait(tester, limit + 0.5);
    expect(ap.tierOf('mejiro'), 'b1');
    await _run(tester, 1);
    expect(_rect(tester, 'mejiro').size, _sameSize(atB1), reason: 'ふだんの段(手前)に戻った');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K6: 触らずに眺めていると1段寄り、跳び終わってから光る(1.2秒)。真ん中のほうを向く', (tester) async {
    final ap = _ctl(tester, seed: 8, usual: {'mejiro': 'b3'}, w: {'mejiro': 0.0});
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b3'}), ap: ap));
    await tester.pump();
    final far = _rect(tester, 'mejiro').size;
    // 開いて6秒は何も起きない。
    await _wait(tester, 6);
    expect(ap.tierOf('mejiro'), 'b3');
    // 寄るまで待つ(1秒あたり 0.04。ふつうは1分以内。長くても5分)。
    var waited = 0;
    while (ap.tierOf('mejiro') == 'b3' && waited < 3000) {
      await tester.pump(const Duration(milliseconds: 100));
      waited++;
    }
    expect(ap.tierOf('mejiro'), 'b2', reason: '寄ってこない');
    await tester.pump();
    // 跳んでいる間(700ms)は、まだ光らない。
    await _run(tester, 0.3);
    expect(find.byKey(const ValueKey('glow_mejiro')), findsNothing, reason: '跳んでいる途中で光った');
    await _run(tester, 0.6);
    expect(find.byKey(const ValueKey('glow_mejiro')), findsOneWidget, reason: '着いたのに光らない');
    final glow = tester.getRect(find.byKey(const ValueKey('glow_mejiro')));
    final bird = _rect(tester, 'mejiro');
    expect(glow.width, closeTo(bird.width * 1.5, 1.0), reason: '光は鳥の幅の1.5倍ほど');
    expect(glow.center.dx, closeTo(bird.center.dx, 1.0));
    expect(bird.width, greaterThan(far.width), reason: '1段寄った(ドットが大きい)');
    // 光は鳥の後ろ(先に描く)。
    final order = [
      for (final w in tester.widgetList(find.byWidgetPredicate((w) =>
          w.key == const ValueKey('glow_mejiro') || w.key == const ValueKey('perch_mejiro'))))
        w.key
    ];
    expect(order, [const ValueKey('glow_mejiro'), const ValueKey('perch_mejiro')]);
    // こちら(画面の真ん中)を向く。
    final sceneRect = tester.getRect(find.byType(TreeScene));
    expect(_flipped(tester, 'mejiro'), bird.center.dx > sceneRect.center.dx,
        reason: '真ん中より右なら左向き、左なら右向き');
    // 1.2秒で消える。
    await _run(tester, 1.3);
    expect(find.byKey(const ValueKey('glow_mejiro')), findsNothing);
    // 60〜120秒そばにいて、ふだんの段へ戻る。
    var stayed = 0.0;
    while (ap.tierOf('mejiro') == 'b2' && stayed < 130) {
      await tester.pump(const Duration(milliseconds: 250));
      stayed += 0.25;
    }
    expect(ap.tierOf('mejiro'), 'b3', reason: '120秒たっても戻らない');
    expect(stayed, inInclusiveRange(57.0, 121.0), reason: 'そばにいた時間 $stayed 秒');
    await tester.pump();
    expect(_flipped(tester, 'mejiro'), isFalse, reason: '戻ったら、こちらを向くのをやめる');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K6: なじみの鳥(ふだんの段が手前)は寄らず、こちらを向いて光る', (tester) async {
    final ap = _ctl(tester, seed: 4, usual: {'suzume': 'b1'}, w: {'suzume': 0.0});
    await tester.pumpWidget(_scene(_birds({'suzume': 'b1'}), ap: ap));
    await tester.pump();
    var seen = false;
    for (var i = 0; i < 2000 && !seen; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      seen = find.byKey(const ValueKey('glow_suzume')).evaluate().isNotEmpty;
    }
    expect(seen, isTrue, reason: '光らない');
    expect(ap.tierOf('suzume'), 'b1', reason: 'なじみの鳥は段を移らない');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('絵に触れると、いつもより近い鳥は確率 w\' で戻る。スクロールは「触れた」に数えない', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final ap = _ctl(tester, seed: 21, usual: {'mejiro': 'b3'}, w: {'mejiro': 1.0});
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b3'}), ap: ap, scroll: scroll));
    await tester.pump();
    await _wait(tester, 10);
    final q = ap.quiet;
    expect(q, greaterThan(9));
    // スクロール(引きずる)は数えない。
    await tester.drag(find.byKey(const ValueKey('scene_touch')), const Offset(0, -60));
    await tester.pump();
    expect(ap.quiet, greaterThanOrEqualTo(q), reason: 'スクロールで静けさが0に戻った');
    expect(scroll.offset, greaterThan(0), reason: 'スクロールしていない(試験の前提が崩れた)');
    scroll.jumpTo(0);
    await tester.pump();
    // 寄ってくるまで待つ(w' = 1.0 → 1秒あたり 0.008。めったに来ない)。
    for (var i = 0; i < 4000 && ap.model.closerBird == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(ap.model.closerBird, 'mejiro');
    await _run(tester, 1);
    // 絵(鳥のいないところ)に触れる。w' = 1.0 なので必ず戻る。
    await _touchPicture(tester);
    await tester.pump();
    expect(ap.tierOf('mejiro'), 'b3');
    expect(ap.quiet, 0, reason: '触れたら静けさは0から');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K7: 別のタブ・アプリが裏・スクロールで外のあいだは、段も静けさも動かず、描き直し0回', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final ap = _ctl(tester, seed: 5, usual: {'mejiro': 'b1', 'kawasemi': 'b3'},
        w: {'mejiro': 0.9, 'kawasemi': 0.0});
    final birds = _birds({'mejiro': 'b1', 'kawasemi': 'b3'});
    // 下がった鳥がいる(戻る予定がある)、寄ってきそうな鳥もいる、の状態にする。
    await tester.pumpWidget(_scene(birds, ap: ap, scroll: scroll));
    await tester.pump();
    expect(await _pokeUntilRetreat(tester, ap, 'mejiro'), isTrue);
    await _run(tester, 1);

    Future<void> hidden(String why, Future<void> Function() hide, Future<void> Function() show) async {
      await hide();
      await tester.pump();
      await tester.pump();
      final tiers = (ap.tierOf('mejiro'), ap.tierOf('kawasemi'));
      final v = ap.visibleSeconds;
      final quiet = ap.quiet;
      SceneMotion.debugRedraws = 0;
      SceneMotion.debugTicks = 0;
      ApproachController.debugNotifies = 0;
      ApproachController.debugWakeups = 0;
      await _wait(tester, 300);
      expect((ap.tierOf('mejiro'), ap.tierOf('kawasemi')), tiers, reason: '$why: 段が変わった');
      expect(ap.visibleSeconds, v, reason: '$why: 見えていないのに時間が進んだ');
      expect(ap.quiet, quiet, reason: '$why: 静けさが進んだ');
      expect(SceneMotion.debugRedraws, 0, reason: '$why: 描き直した');
      expect(SceneMotion.debugTicks, 0, reason: '$why: 見えていないのに刻みが回った');
      expect(ApproachController.debugNotifies, 0, reason: '$why: 知らせた');
      expect(ApproachController.debugWakeups, 0, reason: '$why: 見えていないのにタイマーで起きた');
      expect(ap.debugHasTimer, isFalse, reason: '$why: 見えていないのにタイマーがある');
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '$why: 次の画が予約されている');
      await show();
      await tester.pump();
      await tester.pump();
    }

    await hidden('別のタブ', () => tester.pumpWidget(_scene(birds, ap: ap, tab: false, scroll: scroll)),
        () => tester.pumpWidget(_scene(birds, ap: ap, scroll: scroll)));
    await hidden('スクロールで外', () async {
      scroll.jumpTo(1500);
    }, () async {
      scroll.jumpTo(0);
    });
    expect(ap.tierOf('mejiro'), 'b2', reason: '下がったまま(このあと前面に戻ったら元に戻るのを見る)');
    // アプリが裏(前面に戻ると元に戻すので、ここは最後に見る)。
    await hidden('アプリが裏', () async {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }, () async {
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    });
    // K13: 前面に戻ったら、全員ふだんの段(跳ばずにその場で)。数えていたものは0。
    expect(ap.tierOf('mejiro'), 'b1');
    expect(ap.model.countersClear, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K8: 待っている間は時計が回らない(描き直し0回)。動く間(跳ぶ・光る・羽)も毎秒30回以下', (tester) async {
    final settings = ApproachSettings();
    final ap = _ctl(tester, seed: 11, usual: {'mejiro': 'b1', 'kawasemi': 'b3'},
        w: {'mejiro': 0.9, 'kawasemi': 0.0}, settings: settings);
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b1', 'kawasemi': 'b3'}), ap: ap));
    await tester.pump();
    await _run(tester, 1);
    // 待っている間(開いて6秒は何も起きない)。
    SceneMotion.debugRedraws = 0;
    SceneMotion.debugTicks = 0;
    ApproachController.debugWakeups = 0;
    await _run(tester, 4);
    expect(SceneMotion.debugRedraws, 0, reason: '何も起きていないのに描き直した');
    expect(SceneMotion.debugTicks, 0, reason: '何も動いていないのに刻み(毎秒30回の時計)が回っている');
    expect(ApproachController.debugWakeups, 0,
        reason: '次に何か起きる時刻より前に、タイマーで起きている(毎秒などで見回っている)');
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '毎フレームの時計が回っている');
    expect(ap.debugHasTimer, isTrue, reason: '次に起きる時刻のタイマー(1回だけ)が無い');
    // 1秒ごとに数えながら、つつく(下がる・羽)・待つ(戻る・寄る・光る)を続ける。
    var maxPerSecond = 0;
    for (var s = 0; s < 90; s++) {
      if (s % 7 == 0) {
        await tester.tap(find.byKey(const ValueKey('perch_mejiro')), warnIfMissed: false);
      }
      SceneMotion.debugRedraws = 0;
      await _run(tester, 1);
      maxPerSecond = max(maxPerSecond, SceneMotion.debugRedraws);
      expect(SceneMotion.debugRedraws, lessThanOrEqualTo(30), reason: '$s 秒目');
    }
    expect(maxPerSecond, greaterThan(0), reason: '何も動いていない(試験の前提が崩れた)');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K9: 「動きを減らす」でも、下がる・戻る・寄るは同じ乱数なら同じように起きる(跳ばずにその場で。羽・光は出ない)',
      (tester) async {
    Future<List<String>> play(bool reduce) async {
      final ap = _ctl(tester, seed: 99, usual: {'mejiro': 'b1', 'kawasemi': 'b3', 'enaga': 'b2'},
          w: {'mejiro': 0.9, 'kawasemi': 0.2, 'enaga': 0.4});
      final birds = _birds({'mejiro': 'b1', 'kawasemi': 'b3', 'enaga': 'b2'});
      await tester.pumpWidget(_scene(birds, ap: ap, reduce: reduce));
      await tester.pump();
      final log = <String>[];
      SceneMotion.debugRedraws = 0;
      for (var s = 0; s < 240; s++) {
        if (s % 5 == 0 && s < 60) {
          await tester.tap(find.byKey(const ValueKey('perch_mejiro')), warnIfMissed: false);
        }
        await tester.pump(const Duration(milliseconds: 500));
        log.add('${ap.tierOf('mejiro')}${ap.tierOf('kawasemi')}${ap.tierOf('enaga')}');
        if (reduce) {
          expect(find.byWidgetPredicate((w) => '${w.key}'.contains('feather')), findsNothing);
          expect(find.byWidgetPredicate((w) => '${w.key}'.contains('glow_')), findsNothing);
        }
      }
      if (reduce) expect(SceneMotion.debugRedraws, 0, reason: '動きを減らすのに動いた');
      await tester.pumpWidget(const SizedBox());
      return log;
    }

    final moving = await play(false);
    final still = await play(true);
    expect(still, moving, reason: '「動きを減らす」で起きることが変わった(逃げない設定になる)');
    expect(moving.toSet().length, greaterThan(1), reason: '何も起きていない(試験の前提が崩れた)');
  });

  testWidgets('K9: 「動きを減らす」では、羽の出る「下がる」や「光る」が起きても、羽も光も出ない(向きだけ変わる)',
      (tester) async {
    // 羽の出る「下がる」を必ず起こす(乱数を探す)。つつきは試作に直接渡して、結果(羽の枚数)を見る。
    var sawFeatherRetreat = false;
    for (var seed = 0; seed < 80 && !sawFeatherRetreat; seed++) {
      final ap = _ctl(tester, seed: seed, usual: {'mejiro': 'b1'}, w: {'mejiro': 1.0});
      await tester.pumpWidget(_scene(_birds({'mejiro': 'b1'}), ap: ap, reduce: true));
      await tester.pump();
      for (var i = 0; i < 6 && ap.tierOf('mejiro') == 'b1'; i++) {
        final t = ap.poke('mejiro');
        await tester.pump();
        if (t.events.any((e) => e.kind == ApproachKind.retreat && e.feathers > 0)) {
          sawFeatherRetreat = true;
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.byWidgetPredicate((w) => '${w.key}'.contains('scene_feather:')), findsNothing,
              reason: '動きを減らすのに羽が出た');
          expect(ap.tierOf('mejiro'), 'b2', reason: '動きを減らすでも下がる(逃げない設定にしない)');
        }
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.pumpWidget(const SizedBox());
    }
    expect(sawFeatherRetreat, isTrue, reason: '羽の出る「下がる」を起こせなかった(試験の前提が崩れた)');

    // なじみの鳥が光る出来事を必ず起こす(知らせが来たら、それが光る出来事)。
    final ap = _ctl(tester, seed: 4, usual: {'suzume': 'b1'}, w: {'suzume': 0.0});
    await tester.pumpWidget(_scene(_birds({'suzume': 'b1'}), ap: ap, reduce: true));
    await tester.pump();
    ApproachController.debugNotifies = 0;
    for (var i = 0; i < 3000 && ApproachController.debugNotifies == 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(ApproachController.debugNotifies, greaterThan(0), reason: '光る出来事が起きない');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byWidgetPredicate((w) => '${w.key}'.contains('glow_')), findsNothing,
        reason: '動きを減らすのに光った');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K11: 羽はその鳥の色の1〜2ドット。触れない(下へ通す)。2.8秒で消え、何も残らない', (tester) async {
    // 羽が出る回を探す(下がった4回に1回)。
    for (var seed = 0; seed < 80; seed++) {
      final ap = _ctl(tester, seed: seed, usual: {'mejiro': 'b1'}, w: {'mejiro': 1.0});
      await tester.pumpWidget(_scene(_birds({'mejiro': 'b1'}), ap: ap));
      await tester.pump();
      if (!await _pokeUntilRetreat(tester, ap, 'mejiro')) continue;
      await tester.pump(const Duration(milliseconds: 100));
      final feathers = find.byWidgetPredicate((w) => '${w.key}'.contains('scene_feather:'));
      if (feathers.evaluate().isEmpty) {
        await tester.pumpWidget(const SizedBox());
        continue;
      }
      expect(feathers.evaluate().length, inInclusiveRange(1, 2));
      for (final e in feathers.evaluate()) {
        final p = e.widget as Positioned;
        expect(p.child, isA<IgnorePointer>(), reason: '羽に触れられる');
        final cp = (p.child as IgnorePointer).child as CustomPaint;
        expect('${cp.painter.runtimeType}', '_FeatherPainter');
      }
      // 羽の上をつついても、羽は拾えない(下の絵か鳥に触れたことになる = 静けさが0に戻る)。
      final at = tester.getCenter(feathers.first);
      await _run(tester, 0.2);
      expect(ap.quiet, greaterThan(0.15));
      await tester.tapAt(at);
      await tester.pump();
      expect(ap.quiet, lessThan(0.05), reason: '羽が触れるものを受け止めた(下へ通していない)');
      await _run(tester, 3.0);
      expect(find.byWidgetPredicate((w) => '${w.key}'.contains('scene_feather:')), findsNothing,
          reason: '2.8秒で消えない');
      await tester.pumpWidget(const SizedBox());
      return;
    }
    fail('80回試して、羽が一度も出なかった(4回に1回のはず)');
  });

  testWidgets('羽の切り替えをオフにすると、下がっても羽は出ない', (tester) async {
    final settings = ApproachSettings()..feathers = false;
    for (var seed = 0; seed < 40; seed++) {
      final ap = _ctl(tester, seed: seed, usual: {'mejiro': 'b1'}, w: {'mejiro': 1.0}, settings: settings);
      await tester.pumpWidget(_scene(_birds({'mejiro': 'b1'}), ap: ap));
      await tester.pump();
      await _pokeUntilRetreat(tester, ap, 'mejiro');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byWidgetPredicate((w) => '${w.key}'.contains('scene_feather:')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('K2・K10: 何をしても絵に出ている鳥の数 = 来ている鳥の数。情景に文字・数字は出ない', (tester) async {
    final usual = {'mejiro': 'b1', 'kawasemi': 'b3', 'enaga': 'b2', 'suzume': 'b1'};
    final ap = _ctl(tester, seed: 17, usual: usual,
        w: {'mejiro': 0.8, 'kawasemi': 0.1, 'enaga': 0.3, 'suzume': 0.5});
    await tester.pumpWidget(_scene(_birds(usual), ap: ap));
    await tester.pump();
    final r = Random(17);
    for (var op = 0; op < 120; op++) {
      final x = r.nextDouble();
      if (x < 0.4) {
        final id = usual.keys.elementAt(r.nextInt(4));
        await tester.tap(find.byKey(ValueKey('perch_$id')), warnIfMissed: false);
      } else if (x < 0.5) {
        await _touchPicture(tester);
      }
      await tester.pump(Duration(milliseconds: 200 + r.nextInt(3000)));
      expect(find.byWidgetPredicate((w) => w is GestureDetector && '${w.key}'.startsWith('[<\'perch_')),
          findsNWidgets(4), reason: '絵の鳥の数が変わった');
      expect(find.descendant(of: find.byType(TreeScene), matching: find.byType(Text)), findsNothing,
          reason: '情景に文字・数字が出た');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('K13: 元に戻すと、全員ふだんの段へ跳ばずにその場で(描き直しを頼まない)', (tester) async {
    final ap = _ctl(tester, seed: 2, usual: {'mejiro': 'b1'}, w: {'mejiro': 0.9});
    await tester.pumpWidget(_scene(_birds({'mejiro': 'b1'}), ap: ap));
    await tester.pump();
    final home = _rect(tester, 'mejiro');
    expect(await _pokeUntilRetreat(tester, ap, 'mejiro'), isTrue);
    await _run(tester, 1);
    expect(_rect(tester, 'mejiro'), isNot(home));
    SceneMotion.debugRedraws = 0;
    ap.reset();
    await tester.pump();
    expect(ap.tierOf('mejiro'), 'b1');
    expect(_rect(tester, 'mejiro').size, _sameSize(home.size), reason: '1回目の画で、もうふだんの段にいる');
    await _run(tester, 1);
    expect(SceneMotion.debugRedraws, 0, reason: '元に戻すのに跳んだ');
    await tester.pumpWidget(const SizedBox());
  });

  test('羽の色は birds.json の color。無ければ淡い灰', () {
    expect(featherColor({'color': '#9ab846'}), const Color(0xFF9AB846));
    expect(featherColor({'color': 'nonsense'}), const Color(0xFFB8B4AA));
    expect(featherColor(null), const Color(0xFFB8B4AA));
    for (final b in birdsJson.values) {
      expect(featherColor((b as Map).cast<String, dynamic>()), isNot(const Color(0xFFB8B4AA)),
          reason: '色の無い鳥がいる: $b');
    }
  });

  test('光・羽の長さは案 §7 のとおり(光1.2秒・羽2.8秒)', () {
    expect(kGlowSeconds, 1.2);
    expect(kFeatherSeconds, 2.8);
    expect(GardenSceneData.cached('satoyama') ?? loadScene('satoyama'), isNotNull);
  });
}
