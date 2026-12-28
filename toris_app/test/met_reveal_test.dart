/// 耳を澄ましたときの「会えた」は、**鳥が絵の上で手前の場所に着いてから**見せる
/// (設計 `2026-12-02_庭の絵をアプリに入れる_設計.md` §4、PJ管理部長 2026-12-06)。
///
/// ## なぜ要るか
/// 庭の鳥は隣から隣へ跳んで記録上の段に追いつく(2026-12-06)。記録の上では手前に来て「会えた」でも、
/// 絵の上ではまだ奥の木にいることがある(奥の木から切り株まで8回・約5.6秒の例)。会えた板がそこで
/// 出ると、まだ遠くにいる鳥に「会えた」と言うことになる。
///
/// **記録(観察回数・図鑑・保存)は会えた瞬間に今どおり済ませる。** 変えるのは見せる時だけ。
///
/// 見ること:
///  M1 並べ方([MetReveal]): 待つ鳥は残る。着いた・待たない場面・上限が来た鳥から、会えた順に出る。
///  M2 時計([MetRevealer]): 着くまで出ない。着いたら出る。着けなくても 6秒([kMetRevealMaxWait])で出る。
///     終わるときは待たずに全部。
///  M3 庭の絵(TreeScene)の上で: 跳んでいる途中・奥にいる間は出ない。手前の場所に降りたその刻みで出る。
///     「動きを減らす」・絵が見えていない(別のタブ)なら、すぐ出る(今どおり)。
///  M4 庭の画面そのもので、固定の乱数で耳を澄ます: 会えた板に出るのは、見せてよくなった鳥だけ。
///     **記録は、すぐ見せる場合(動きを減らす = 今どおり)と1ビットも変わらない**(刻みごとに比べる)。
///     庭の画面で、待ってから(手前に着いて)出る道と、上限で出る道の両方を通る。上限の道は、上限を
///     試験の刻み(100ms)にした回で通す(製品の上限は6秒のまま。6秒そのものは M2 が見る)。
///  M5 耳を澄ますのを止めたら、まだ手前に着いていなかった鳥も、待たずにすぐ会えた板に出る(今どおり)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/listening.dart';
import 'package:toris_app/garden/popups.dart' show MetBird;
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_core/toris_core.dart' as core;

import 'garden_scene_fixture.dart';

const _frame = Duration(microseconds: 33334);

/// M4 の刻み([_listenRun] が庭の画面を進める幅)。
const _kStepMs = 100;

/// M4 の短い上限 = 刻み1つ。刻みで見えるほど待つ鳥は、どれも上限で出る(上限の道を、絵の作りに頼らずに通す)。
/// 1回の跳び(700ms)より短くするだけでは足りない: 跳んでいる途中で会えた鳥は、残りの跳び(数百ms)で着く
/// (2026-12-14 に 500ms で回すと、サクラ+ヤブツバキの庭で上限の回が0だった)。
const _kShortCap = Duration(milliseconds: _kStepMs);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sizes = chibiSizes();

  // ── M1: 並べ方 ──
  test('M1: 待つ鳥は残り、着いた・待たない・上限が来た鳥から、会えた順に出る。終わるときは全部', () {
    final q = MetReveal();
    q.add(const MetBird('a', true));
    q.add(const MetBird('b', false));
    q.add(const MetBird('a', true)); // 同じ鳥は1回だけ
    expect(q.waiting, ['a', 'b']);
    expect(q.take((_) => true), isEmpty, reason: 'どれも待つ間は出ない');
    expect(q.take((id) => id != 'b').map((m) => m.id), ['b'], reason: 'b は着いた');
    expect(q.waiting, ['a']);
    q.markDue('zz'); // 並んでいない鳥の上限は何もしない
    expect(q.take((_) => true), isEmpty);
    q.markDue('a');
    expect(q.take((_) => true).single.first, isTrue, reason: '上限が来たら、待っていても出る');
    expect(q.isEmpty, isTrue);
    q.add(const MetBird('c', false));
    q.add(const MetBird('d', false));
    expect(q.takeAll().map((m) => m.id), ['c', 'd']);
    expect(q.isEmpty, isTrue);
  });

  // ── M2: 時計 ──
  testWidgets('M2: 着くまで出ない・着いたら出る・着けなくても 6秒で出る・待たない場面はすぐ', (tester) async {
    expect(kMetRevealMaxWait, const Duration(seconds: 6));
    final watch = SceneWatch();
    final shown = <String>[];
    final rev = MetRevealer(watch, (r) => shown.addAll(r.map((m) => m.id)));
    addTearDown(() {
      rev.dispose();
      watch.dispose();
    });
    watch.update(animating: true, drawn: {'a', 'b'}, atFront: {});
    await tester.pump();
    rev.add(const MetBird('a', false));
    rev.add(const MetBird('b', false));
    await tester.pump(const Duration(seconds: 3));
    expect(shown, isEmpty, reason: 'まだ手前に着いていない');
    watch.update(animating: true, drawn: {'a', 'b'}, atFront: {'a'});
    await tester.pump();
    expect(shown, ['a'], reason: '着いた刻みで出る');
    await tester.pump(const Duration(milliseconds: 2900)); // b は 5.9秒
    expect(shown, ['a']);
    await tester.pump(const Duration(milliseconds: 150)); // 6.05秒
    expect(shown, ['a', 'b'], reason: '着けなくても上限で出る');
    // 動きを減らす・絵が見えていない(跳ばせていない)なら、すぐ。
    watch.update(animating: false, drawn: {'c'}, atFront: {});
    await tester.pump();
    rev.add(const MetBird('c', false));
    expect(shown.last, 'c');
    // 絵の上にいない鳥は待たない。
    watch.update(animating: true, drawn: {'x'}, atFront: {});
    await tester.pump();
    rev.add(const MetBird('d', false));
    expect(shown.last, 'd');
    // 終わるときは、待っている鳥も全部(時計は止まる)。
    rev.add(const MetBird('x', false));
    expect(rev.waiting, ['x']);
    expect(rev.takeAll().map((m) => m.id), ['x']);
    await tester.pump(const Duration(seconds: 7));
    expect(shown.last, 'd', reason: '取り出したあとに上限で出直さない');
  });

  // ── M3: 庭の絵の上で ──
  group('M3: 庭の絵の上で', () {
    late List<({String id, int from, int to})> hops;
    setUp(() {
      hops = [];
      TreeScene.debugHops = hops;
    });
    tearDown(() {
      TreeScene.debugHops = null;
      TreeScene.debugRandom = null;
    });

    PerchedBird bird(String id, String depth) => PerchedBird(
        id: id,
        english: id,
        depth: depth,
        chibi: 'assets/sprites/chibi/$id.png',
        dots: sizes[id]);

    Widget app(SceneWatch watch, List<PerchedBird> birds,
            {bool reduce = false, bool tab = true}) =>
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: Scaffold(
                body: TickerMode(
                  enabled: tab,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 411.43,
                      child: TreeScene(
                          scene: sceneOf('kyoto'),
                          watch: watch,
                          bound: landBound(landIds('kyoto'), sizes),
                          birds: birds),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    for (final seed in [1, 2, 3, 4, 5]) {
      testWidgets('跳んでいる途中・奥にいる間は出ない。手前の場所に降りたその刻みで出る(乱数 $seed)',
          (tester) async {
        TreeScene.debugRandom = Random(seed);
        final s = sceneOf('kyoto');
        final watch = SceneWatch();
        var t = 0.0;
        double? shownAt;
        final rev = MetRevealer(watch, (_) => shownAt ??= t);
        addTearDown(() {
          rev.dispose();
          watch.dispose();
        });
        await tester.pumpWidget(app(watch, [bird('mejiro', 'b3'), bird('enaga', 'b3')]));
        await tester.pump();
        // いちばん悪い場合: 記録の上で手前に来て「会えた」とした瞬間、絵の上ではまだ奥の木にいる。
        await tester.pumpWidget(app(watch, [bird('mejiro', 'b1'), bird('enaga', 'b3')]));
        rev.add(const MetBird('mejiro', false));
        expect(shownAt, isNull, reason: '奥の木にいるのに出た');
        // 跳びの始まりの時刻は、跳んだ記録(debugHops)から取る(見張り役の SceneWatch とは別に)。
        // 1回の跳びは 700ms なので、最後の跳びが始まってから 700ms で手前の場所に降りる。
        final starts = <double>[];
        for (var i = 0; i < 30 * 10 && shownAt == null; i++) {
          t += 1 / 30; // この刻みの終わりの時刻(出たときの時刻に使う)
          await tester.pump(_frame);
          final n = hops.where((h) => h.id == 'mejiro').length;
          while (starts.length < n) {
            starts.add(t); // この刻みの中で始まった(誤差は1刻みまで)
          }
        }
        expect(shownAt, isNotNull, reason: '手前に着いても出ない');
        final h = hops.where((h) => h.id == 'mejiro').toList();
        expect(h.length, greaterThanOrEqualTo(2), reason: '奥の木から手前までは何回か跳ぶ');
        expect(s.perches[h.last.to].tier, 'b1', reason: '手前の場所に着いていない');
        final landed = starts.last + 0.7;
        expect(shownAt!, greaterThanOrEqualTo(landed - 1 / 30 - 1e-9),
            reason: '降りる前(跳んでいる途中)に出た: 出た ${shownAt}s・降りた $landed s');
        expect(shownAt!, lessThanOrEqualTo(landed + 1 / 30 + 1e-9),
            reason: '降りてから遅れて出た: 出た ${shownAt}s・降りた $landed s');
        expect(shownAt!, lessThan(kMetRevealMaxWait.inMilliseconds / 1000),
            reason: 'ふつうは上限より前に着く');
        expect(watch.atFront, contains('mejiro'));
      });
    }

    testWidgets('手前に着けないとき(段が中のまま)は、上限の 6秒で出る', (tester) async {
      TreeScene.debugRandom = Random(9);
      final watch = SceneWatch();
      var t = 0.0;
      double? shownAt;
      final rev = MetRevealer(watch, (_) => shownAt ??= t);
      addTearDown(() {
        rev.dispose();
        watch.dispose();
      });
      await tester.pumpWidget(app(watch, [bird('mejiro', 'b3')]));
      await tester.pump();
      await tester.pumpWidget(app(watch, [bird('mejiro', 'b2')]));
      rev.add(const MetBird('mejiro', false));
      while (t < 5.9) {
        t += 1 / 30;
        await tester.pump(_frame);
      }
      expect(shownAt, isNull, reason: '上限より前に出た');
      while (t < 6.2) {
        t += 1 / 30;
        await tester.pump(_frame);
      }
      expect(shownAt, isNotNull, reason: '上限で出ない');
      expect(shownAt!, closeTo(6.0, 0.05));
    });

    for (final (label, reduce, tab) in [
      ('「動きを減らす」', true, true),
      ('絵が見えていない(別のタブ)', false, false),
    ]) {
      testWidgets('$labelなら、待たずにすぐ出る(今どおり)', (tester) async {
        TreeScene.debugRandom = Random(3);
        final watch = SceneWatch();
        final shown = <String>[];
        final rev = MetRevealer(watch, (r) => shown.addAll(r.map((m) => m.id)));
        addTearDown(() {
          rev.dispose();
          watch.dispose();
        });
        await tester.pumpWidget(app(watch, [bird('mejiro', 'b3')], reduce: reduce, tab: tab));
        await tester.pump();
        await tester.pumpWidget(app(watch, [bird('mejiro', 'b1')], reduce: reduce, tab: tab));
        await tester.pump();
        rev.add(const MetBird('mejiro', false));
        expect(shown, ['mejiro'], reason: '待った');
        expect(hops, isEmpty, reason: '跳んでいない(その場で行き先に置く)');
      });
    }
  });

  // ── M4: 庭の画面そのもので ──
  //
  // 「上限(6秒)で出る」道は、庭の画面では**鳥が手前に着けないとき**だけ通る。絵の止まれる場所が増えて
  // 回り道ができるほど、鳥は6秒より前に着く(端から端まで最大8跳び = 5.6秒。2026-12-14 京都の絵)。
  // 前はこの道を、たまたま混んだ乱数で通していた。絵が直るたびに通らなくなった(12/13 ヤブツバキ、12/14 はしご)。
  // 乱数や庭を探し直しても、絵が良くなるほどまた通らなくなる。そこで上限の道は、**上限を試験の刻み(100ms)に
  // した回**で、同じ乱数・同じ庭を回して通す。刻みで見えるほど待つ鳥は、どれも上限で出るので、待つ鳥がいる限り
  // (会えた記録は先に変わり、絵の上の鳥はあとから跳んで追いつく — この画面の作りそのもの)、絵がどう変わっても通る。
  // どちらの上限でも、見せてよい鳥だけを出す・記録は1ビットも変わらない、の約束は同じに確かめる。
  // 待ってから(手前に着いて)出る道は、製品と同じ6秒の上限で見る。6秒という値と、6秒で出ることは M2 が見る。
  group('M4: 庭の画面で耳を澄ます', () {
    setUp(_mockChannels);
    tearDown(() {
      _unmockChannels();
      TreeScene.debugRandom = null;
      MetRevealer.debugLog = null;
    });
    // 製品の上限(6秒)で: 待ってから手前に着いて出た回 / 上限で出た回(数えるだけ)。
    var arrivedAfterWait = 0, dueAtSixSeconds = 0;
    // 短い上限で: 上限で出た回。
    var dueAtShortCap = 0;

    /// 同じ乱数で、動きのある場合と、すぐ見せる場合(動きを減らす)を比べる。どちらの上限でも同じ約束。
    Future<_Run> check(WidgetTester tester, int seed, Duration cap) async {
      final moving = await _listenRun(tester, seed, reduce: false, maxWait: cap);
      final still = await _listenRun(tester, seed, reduce: true, maxWait: cap);
      expect(moving.records, isNotEmpty, reason: '会えずに終わった(試験になっていない)');
      expect(jsonEncode(moving.records), jsonEncode(still.records),
          reason: '見せる時を変えたら、記録が変わった');
      expect(jsonEncode(moving.saved), jsonEncode(still.saved), reason: '保存した中身が変わった');
      // すぐ見せる場合は、どれも待たない(今どおり)。
      expect(still.log.every((e) => e.immediate), isTrue);
      // 動きのある場合: 手前に降りて止まっていた・待たない場面・上限、のどれか。
      for (final e in moving.log) {
        expect(e.atFront || e.immediate || e.due, isTrue, reason: '${e.id} を着く前に見せた');
      }
      expect(moving.shownBeforeReveal, isEmpty,
          reason: '見せてよくなる前に会えた板に出た: ${moving.shownBeforeReveal}');
      expect(moving.lateReveal, isEmpty, reason: '手前に着いたのに出ていない: ${moving.lateReveal}');
      expect(moving.earlyDue, isEmpty, reason: '上限より前に「上限で」出た: ${moving.earlyDue}');
      expect(moving.shown, moving.met, reason: '会えた鳥がみな、会えた板に出た');
      expect(still.shown, still.met);
      return moving;
    }

    for (final seed in [11, 12, 13]) {
      testWidgets('会えた板に出るのは見せてよくなった鳥だけ。記録は今どおり(すぐ見せる場合と同じ。乱数 $seed)',
          (tester) async {
        final moving = await check(tester, seed, kMetRevealMaxWait);
        arrivedAfterWait += moving.arrivedAfterWait;
        dueAtSixSeconds += moving.log.where((e) => e.due).length;
      });
      testWidgets('上限を試験の刻みにしても、同じ約束(上限で出る道。乱数 $seed)', (tester) async {
        final moving = await check(tester, seed, _kShortCap);
        dueAtShortCap += moving.log.where((e) => e.due).length;
      });
    }

    test('M4: 庭の画面で、待ってから出る道と、上限で出る道の両方を通る(製品の上限は6秒)', () {
      expect(const GardenPage().metRevealMaxWait, kMetRevealMaxWait, reason: '製品の上限が6秒でない');
      expect(_kShortCap, const Duration(milliseconds: _kStepMs), reason: '短い上限は試験の刻み1つ');
      expect(arrivedAfterWait, greaterThan(0),
          reason: '6秒の上限で、待ってから手前に着いて出た回が無い(試験になっていない)');
      expect(dueAtShortCap, greaterThan(0), reason: '上限の道を通っていない(試験になっていない)');
      // ignore: avoid_print
      print('M4: arrived after waiting (6 s) $arrivedAfterWait, due at 6 s $dueAtSixSeconds, '
          'due at ${_kShortCap.inMilliseconds} ms $dueAtShortCap');
    });
  });

  // ── M5: 止めたとき ──
  group('M5: 耳を澄ますのを止めたとき', () {
    setUp(_mockChannels);
    tearDown(() {
      _unmockChannels();
      TreeScene.debugRandom = null;
      MetRevealer.debugLog = null;
    });

    testWidgets('まだ手前に着いていなかった鳥も、待たずにすぐ会えた板に出る', (tester) async {
      String? pendingBird;
      for (final seed in [12, 13, 11, 14, 15]) {
        final r = await _listenRun(tester, seed, reduce: false, stopWhenPending: true);
        if (r.stoppedWith == null) continue;
        pendingBird = r.stoppedWith;
        expect(r.shownAfterStop, contains(pendingBird),
            reason: '止めたときに待っていた $pendingBird が会えた板に出ない');
        break;
      }
      expect(pendingBird, isNotNull, reason: '待っている間に止める場面が作れない(試験になっていない)');
    });
  });
}

// ── M4 の道具(listening_page_test.dart と同じ用意)──

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _data() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

const _adsChannel = 'plugins.flutter.io/google_mobile_ads';

void _mockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async => true);
  m.setMockMethodCallHandler(const MethodChannel('toris/new_bird'), (c) async => null);
  m.setMockMethodCallHandler(const MethodChannel('toris/alarm'), (c) async => null);
  m.setMockMessageHandler(_adsChannel,
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
}

void _unmockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
    m.setMockMethodCallHandler(MethodChannel(n), null);
  }
  m.setMockMessageHandler(_adsChannel, null);
}

/// 京都の庭。3羽が来ていて、案内は済み。会った回数は0(名前の枠は開かない)。
///
/// 植えるのはサクラとウメ(どちらも木なので、奥の植える場所③・①に立つ)。2026-12-14 から植えた物が
/// 庭の絵に出て、食べる鳥はその植物の上を先に選ぶ。サクラ+ヤブツバキだと、ヤブツバキが手前の④に立ち、
/// それを食べるメジロとヒヨドリが手前の茂みへまっすぐ来て、会えたときにはもう着いていることが多い
/// (M4 の3つの乱数で、待ってから着いて出た回 2。奥の木2本なら 4)。待つ道を通りやすい庭にしておく。
Future<void> _seedGarden() async {
  SharedPreferences.setMockInitialValues({});
  final g = Garden(_data());
  g.plant('sakura');
  g.plant('ume');
  g.visiting
    ..clear()
    ..addAll(['mejiro', 'hiyodori', 'enaga']);
  g.tutorialStep = core.kTutorialSteps;
  g.noticeOptIn = false;
  // 常連さんの名前の問い(issue #74)は regulars_test で見る。ここは出会いの板の出方だけを見るので、聞き終えた庭にする。
  g.book.asked.addAll(['_1', '_2', '_3']);
  final now = DateTime.now();
  g.lastSeenAt = now;
  g.lastOpenDay = '${now.year}-${now.month}-${now.day}';
  await g.save();
}

typedef _Run = ({
  Set<String> met,
  Set<String> shown,
  int waited,
  int arrivedAfterWait,
  String? stoppedWith,
  Set<String> shownAfterStop,
  List<Object> records,
  Map<String, Object?> saved,
  List<({String id, bool atFront, bool immediate, bool due})> log,
  Set<String> shownBeforeReveal,
  Set<String> lateReveal,
  Set<String> earlyDue,
});

/// 庭の画面を開き、固定の乱数で 75秒 耳を澄まして「もういい」で止める。会えた板は出たら閉じる。
/// 記録(会った回数・図鑑・この回に会えた鳥)を刻みごとに書き取る。
/// [stopWhenPending] なら、会えた(記録した)のにまだ見せていない鳥がいる刻みで「もういい」を押す。
Future<_Run> _listenRun(WidgetTester tester, int seed,
    {required bool reduce,
    bool stopWhenPending = false,
    Duration maxWait = kMetRevealMaxWait}) async {
  await _seedGarden();
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(1080, 5250);
  addTearDown(tester.view.reset);
  TreeScene.debugRandom = Random(seed * 7);
  final log = <({String id, bool atFront, bool immediate, bool due})>[];
  MetRevealer.debugLog = log;
  Garden? garden;
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: GardenPage(
              random: Random(seed), onChanged: (g) => garden = g, metRevealMaxWait: maxWait),
        ),
      ),
    ));
    for (var i = 0; i < 100 && garden == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  expect(garden, isNotNull, reason: '庭の画面が起動しなかった');
  final g = garden!;
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.text('Watch quietly'));
  await tester.pump();
  final watch = tester.widget<TreeScene>(find.byType(TreeScene)).watch!;

  final records = <Object>[];
  String? last;
  final shownBeforeReveal = <String>{};
  final lateReveal = <String>{};
  final recordedAt = <String, int>{};
  final earlyDue = <String>{};
  final shown = <String>{};
  final shownAfterStop = <String>{};
  String? stoppedWith;
  var waited = 0;
  var arrivedAfterWait = 0;
  var logged = 0;
  const stepMs = _kStepMs;
  for (var step = 0; step < 750; step++) {
    await tester.pump(const Duration(milliseconds: stepMs));
    // 上限で見せた鳥は、会えた(記録した)刻みから上限([maxWait]。製品は6秒)たっている。
    for (final e in log.skip(logged)) {
      final at = recordedAt[e.id] ?? step;
      if (e.due && (step - at) * stepMs < maxWait.inMilliseconds - stepMs) {
        earlyDue.add('${e.id}@$step');
      }
      if (step > at) waited++;
      // 待ってから、手前に着いて出た(上限ではなく)。
      if (step > at && e.atFront && !e.due) arrivedAfterWait++;
    }
    logged = log.length;
    // 記録を書き取る(変わったときだけ、刻みの番号つきで)。
    final now = jsonEncode({
      'observed': (Map.of(g.observed)..removeWhere((_, v) => v == 0)).entries
          .map((e) => '${e.key}=${e.value}')
          .toList()
        ..sort(),
      'discovered': g.discovered.toList()..sort(),
      'met': g.metThisRitual.toList()..sort(),
    });
    if (now != last) {
      records.add({'step': step, 'state': now});
      last = now;
    }
    final revealed = {for (final e in log) e.id};
    for (final id in g.metThisRitual) {
      recordedAt.putIfAbsent(id, () => step);
      // 手前に降りて止まっているのに、まだ見せていない(着いた刻みで出るはず)。
      if (!revealed.contains(id) && !watch.shouldWait(id)) lateReveal.add('$id@$step');
    }
    // 会えた板が出ていたら、そこに名前がある鳥は見せてよくなった鳥か。見たら閉じる。
    if (find.text('🪶 It came close').evaluate().isNotEmpty) {
      for (final id in g.metThisRitual) {
        final named = find.descendant(
            of: find.byType(AlertDialog), matching: find.text(g.labelFor(id)));
        if (named.evaluate().isNotEmpty) {
          shown.add(id);
          if (!revealed.contains(id)) shownBeforeReveal.add('$id@$step');
        }
      }
      // 板が閉じる途中の刻みでは、手前に出ていない「Close」を押さない(後ろの庭の部品に当たるため)。
      final close = find.text('Close').hitTestable();
      if (close.evaluate().isNotEmpty) await tester.tap(close);
      await tester.pump();
    }
    if (stopWhenPending) {
      final pending = [
        for (final id in g.metThisRitual)
          if (!revealed.contains(id) && !shown.contains(id)) id
      ];
      if (pending.isNotEmpty && find.text('Enough').evaluate().isNotEmpty) {
        stoppedWith = pending.first;
        break;
      }
    }
  }
  final metBeforeStop = {...g.metThisRitual};
  if (find.text('Enough').evaluate().isNotEmpty) {
    await tester.tap(find.text('Enough'));
    await tester.pump();
  }
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
    if (find.text('🪶 It came close').evaluate().isNotEmpty) {
      for (final id in metBeforeStop) {
        if (find
            .descendant(of: find.byType(AlertDialog), matching: find.text(g.labelFor(id)))
            .evaluate()
            .isNotEmpty) {
          shown.add(id);
          shownAfterStop.add(id);
        }
      }
    }
    if (find.text('Close').evaluate().isNotEmpty) {
      await tester.tap(find.text('Close'));
    }
  }
  final saved = <String, Object?>{
    'state': (Map.of(g.toState())..remove('saved_at'))
        .map((k, v) => MapEntry(k, v is Set ? (v.toList()..sort()) : v)),
    'ritualDoneFor': g.ritualDoneFor?.toList()?..sort(),
    'shownHints': g.shownHints.toList()..sort(),
  };
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  return (
    met: metBeforeStop,
    shown: shown,
    waited: waited,
    arrivedAfterWait: arrivedAfterWait,
    stoppedWith: stoppedWith,
    shownAfterStop: shownAfterStop,
    records: records,
    saved: saved,
    log: List.of(log),
    shownBeforeReveal: shownBeforeReveal,
    lateReveal: lateReveal,
    earlyDue: earlyDue,
  );
}
