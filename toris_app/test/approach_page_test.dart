/// 近づくと逃げる・じっとしていると寄ってくる(企画部の案B)— **庭の画面の配線**。
///
/// 決まりは `approach_test.dart`、情景の見え方と電池は `approach_scene_test.dart`。ここは:
///  - 切り替えは1か所([kApproachProto] = デバッグの版だけ)。**無効のときは今と同じ**
///    (つまみが無い・情景に試作が渡らない・耳を澄ますは全員奥から)
///  - デバッグの版の小さな切り替え(声・羽・耳を澄ますの始まり)。既定・保存しないこと
///  - 耳を澄ますの始まり: 既定は「いまの段から」、切り替えると今どおり「全員奥から」
///  - K1 本物の庭の画面で、つつく・絵に触れる・待つ・見えなくなる・スクロールを回しても、
///    記録も端末ローカルの保存も1ビットも変わらない
///  - K12 耳を澄ましている間は止まる(触っても触らなくても、儀式の動きは同じ)
///  - K13 耳を澄ますを終えた・土地を変えたら、全員ふだんの段へ
///  - 下の一覧・チップは「絵に触れた」に数えない。案内の間は止まる
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/approach_proto.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/ritual.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_core/toris_core.dart' as core;

import 'garden_scene_fixture.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _data() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// 京都の庭。メジロ(会った0回 = 奥)・スズメ(7回 = 手前)・ヒヨドリ(3回 = 中)。
/// [tutorial] なら案内の途中(植えたもの・図鑑が空の庭でないと、`Garden.restore` が案内を飛ばす)。
Future<void> _seedGarden({bool tutorial = false}) async {
  SharedPreferences.setMockInitialValues({});
  final g = Garden(_data());
  if (!tutorial) {
    g.plant('sakura');
    g.plant('camellia');
  }
  g.visiting
    ..clear()
    ..addAll(['mejiro', 'suzume', 'hiyodori']);
  g.observed.addAll({'suzume': 7, 'hiyodori': 3});
  if (!tutorial) g.discovered.addAll(g.visiting);
  g.tutorialStep = tutorial ? 0 : core.kTutorialSteps;
  g.noticeOptIn = false;
  final now = DateTime.now();
  g.lastSeenAt = now;
  g.lastOpenDay = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  await g.save();
}

void _mockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
    m.setMockMethodCallHandler(MethodChannel(n), (c) async => null);
  }
  m.setMockMessageHandler('plugins.flutter.io/google_mobile_ads',
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
}

void _unmockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
    m.setMockMethodCallHandler(MethodChannel(n), null);
  }
  m.setMockMessageHandler('plugins.flutter.io/google_mobile_ads', null);
}

/// 庭の画面を開いて、起動が終わるまで待つ。[tab] は庭のタブが選ばれているか(TickerMode)。
Future<Garden> _open(WidgetTester tester,
    {bool? proto, ApproachController? approach, ValueNotifier<bool>? tab}) async {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  final shown = tab ?? ValueNotifier(true);
  Garden? garden;
  await tester.runAsync(() async {
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: shown,
        builder: (_, on, child) => TickerMode(enabled: on, child: child!),
        child: GardenPage(
            approachProto: proto, approach: approach, onChanged: (g) => garden = g),
      ),
    ));
    for (var i = 0; i < 100 && garden == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  expect(garden, isNotNull, reason: '庭の画面が起動しなかった');
  // 起動(本物の非同期)の間に作ったタイマーは本物の時計で動くので、偽の時計の側で作り直す
  // (元に戻す = 開いた直後と同じ。アプリでは起動も偽の時計も無いので、この1行は試験だけのもの)。
  approach?.reset();
  await tester.pump(const Duration(milliseconds: 100));
  return garden!;
}

/// 偽の時計(秒)。
double Function() _clock(WidgetTester tester) =>
    () => tester.binding.clock.now().microsecondsSinceEpoch / 1e6;

Map<String, String> _sceneDepths(WidgetTester tester) => {
      for (final b in tester.widget<TreeScene>(find.byType(TreeScene)).birds) b.id: b.depth
    };

Future<void> _closePage(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(_mockChannels);
  tearDown(() {
    _unmockChannels();
    ApproachSettings.current.restoreDefaults();
  });

  // ── 切り替えは1か所 ──────────────────────────────────────────
  test('試作を動かす判定は approach_proto.dart の1か所だけ(= kDebugMode。本番の版では const false)', () {
    final proto = File('lib/garden/approach_proto.dart').readAsStringSync();
    expect(RegExp(r'^const bool kApproachProto = kDebugMode;$', multiLine: true).hasMatch(proto),
        isTrue, reason: '判定が kDebugMode でなくなった(本番の版で動きうる)');
    // ほかのファイルは kApproachProto で決める。kDebugMode を試作の判定に使わない。
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('approach_proto.dart')) continue;
      // 説明(コメント)に名前が出てくるだけのものは数えない。
      final src = [
        for (final l in f.readAsLinesSync())
          l.contains('//') ? l.substring(0, l.indexOf('//')) : l
      ].join(' ');
      if (src.contains('kApproachProto')) {
        expect(f.path.replaceAll(r'\', '/'), endsWith('lib/garden/garden_page.dart'),
            reason: '試作の判定を庭の画面以外で見ている: ${f.path}');
      }
      if (src.contains('ApproachController(')) {
        expect(f.path.replaceAll(r'\', '/'), endsWith('lib/garden/garden_page.dart'),
            reason: '試作の部品を庭の画面以外で作っている: ${f.path}');
      }
    }
    final page = File('lib/garden/garden_page.dart').readAsStringSync();
    // 本番の版では const false が先に来るので、試験の口(approachProto)からも動かせない。
    expect(page.contains('if (kApproachProto && (widget.approachProto ?? true))'), isTrue);
    // 試験の中は kDebugMode = true(デバッグの版と同じ)。
    expect(kApproachProto, isTrue);
  });

  testWidgets('無効のとき(本番の版と同じ)は今と同じ: つまみが無く、情景に試作が渡らず、耳を澄ますは全員奥から',
      (tester) async {
    await _seedGarden();
    final g = await _open(tester, proto: false);
    expect(find.byKey(const ValueKey('approach_proto_open')), findsNothing);
    expect(tester.widget<TreeScene>(find.byType(TreeScene)).approach, isNull);
    expect(find.byKey(const ValueKey('scene_touch')), findsNothing, reason: '絵に触れる口がある');
    expect(_sceneDepths(tester), {'mejiro': 'b3', 'suzume': 'b1', 'hiyodori': 'b2'});
    await tester.tap(find.text('Listen closely'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_sceneDepths(tester), {'mejiro': 'b3', 'suzume': 'b3', 'hiyodori': 'b3'},
        reason: '今は、押すと全員奥から始まる');
    expect(g.ritualCounts, isTrue);
    await tester.tap(find.text('Enough'));
    await tester.pump(const Duration(milliseconds: 100));
    await _closePage(tester);
  });

  testWidgets('デバッグの版: 小さな切り替え(声・羽・耳を澄ますの始まり)。既定は 鳴かない・羽あり・いまの段から。保存しない',
      (tester) async {
    await _seedGarden();
    await _open(tester);
    final prefs = await SharedPreferences.getInstance();
    final saved = {for (final k in prefs.getKeys()) k: prefs.get(k)};
    expect(find.byKey(const ValueKey('approach_proto_open')), findsOneWidget);
    expect(tester.widget<TreeScene>(find.byType(TreeScene)).approach, isNotNull);
    await tester.tap(find.byKey(const ValueKey('approach_proto_open')));
    await tester.pumpAndSettle();
    bool value(String k) => tester.widget<SwitchListTile>(find.byKey(ValueKey(k))).value;
    expect(value('approach_proto_voice'), isFalse);
    expect(value('approach_proto_feathers'), isTrue);
    expect(value('approach_proto_listen'), isTrue);
    await tester.tap(find.byKey(const ValueKey('approach_proto_voice')));
    await tester.tap(find.byKey(const ValueKey('approach_proto_feathers')));
    await tester.tap(find.byKey(const ValueKey('approach_proto_listen')));
    await tester.pumpAndSettle();
    expect((value('approach_proto_voice'), value('approach_proto_feathers'), value('approach_proto_listen')),
        (true, false, false));
    final s = ApproachSettings.current;
    expect((s.voice, s.feathers, s.listenFromCurrent), (true, false, false));
    expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, saved, reason: '切り替えを保存した');
    // 日本語でも出る(辞書にある)。
    expect(find.text('Feathers now and then'), findsOneWidget);
    await _closePage(tester);
  });

  testWidgets('耳を澄ますの始まり: 既定は「いまの段から」(手前のなじみの鳥が奥へ飛ばない)。切り替えると今どおり全員奥から',
      (tester) async {
    await _seedGarden();
    await _open(tester);
    await tester.tap(find.text('Listen closely'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_sceneDepths(tester), {'mejiro': 'b3', 'suzume': 'b1', 'hiyodori': 'b2'},
        reason: 'いまの段から始まっていない');
    await tester.tap(find.text('Enough'));
    await tester.pump(const Duration(milliseconds: 100));
    ApproachSettings.current.listenFromCurrent = false;
    await tester.tap(find.text('Listen closely'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_sceneDepths(tester), {'mejiro': 'b3', 'suzume': 'b3', 'hiyodori': 'b3'});
    await tester.tap(find.text('Enough'));
    await tester.pump(const Duration(milliseconds: 100));
    await _closePage(tester);
  });

  testWidgets('いまの段から: 寄ってきた鳥は、寄った段から耳を澄ます。終えたら全員ふだんの段へ(K13)',
      (tester) async {
    await _seedGarden();
    final ap = ApproachController(random: Random(4), clock: _clock(tester), settings: ApproachSettings.current);
    final g = await _open(tester, approach: ap);
    // 寄ってくるまで、触らずに待つ。
    for (var i = 0; i < 6000 && ap.model.closerBird == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    final c = ap.model.closerBird;
    expect(c, isNotNull, reason: '寄ってこない');
    expect(c, isNot('suzume'), reason: 'なじみの鳥(手前)は寄らない');
    await tester.pump(const Duration(seconds: 1));
    final closer = ap.tierOf(c!)!;
    expect(closer, isNot(g.depthOf(c)));
    await tester.tap(find.text('Listen closely'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_sceneDepths(tester)[c], closer, reason: '寄ってきた段から始まっていない');
    expect(ap.model.paused, isTrue, reason: '耳を澄ましている間は止める');
    await tester.tap(find.text('Enough'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(ap.model.paused, isFalse);
    expect(ap.model.countersClear, isTrue, reason: '終えたら全員ふだんの段・数えていたものは0');
    for (final b in g.visiting) {
      expect(ap.tierOf(b), g.depthOf(b));
    }
    await _closePage(tester);
  });

  testWidgets('K13: 土地を変えたら、全員ふだんの段へ。数えていたものは0', (tester) async {
    await _seedGarden();
    final ap = ApproachController(random: Random(9), clock: _clock(tester), settings: ApproachSettings.current);
    final g = await _open(tester, approach: ap);
    // 手前のスズメを、つつきすぎて下げる。
    for (var i = 0; i < 80 && ap.tierOf('suzume') == 'b1'; i++) {
      await tester.tap(find.byKey(const ValueKey('perch_suzume')), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(ap.tierOf('suzume'), 'b2');
    final epoch = ap.epoch;
    await tester.ensureVisible(find.text('Charlotte'));
    await tester.pump();
    await tester.tap(find.text('Charlotte'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.biomeId, 'charlotte');
    expect(ap.epoch, greaterThan(epoch));
    expect(ap.model.countersClear, isTrue);
    expect(ap.tierOf('suzume'), 'b1');
    await _closePage(tester);
  });

  testWidgets('下の一覧のチップは「絵に触れた」に数えない(静けさは進んだまま)', (tester) async {
    await _seedGarden();
    final ap = ApproachController(random: Random(3), clock: _clock(tester), settings: ApproachSettings.current);
    await _open(tester, approach: ap);
    await tester.pump(const Duration(seconds: 3));
    final q = ap.quiet;
    expect(q, greaterThan(2.5));
    await tester.tap(find.byType(ActionChip).first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(ap.quiet, greaterThan(q), reason: 'チップを押したら、静けさが0に戻った');
    await _closePage(tester);
  });

  testWidgets('案内(チュートリアル)の間は止まる。つついても何も変わらない', (tester) async {
    await _seedGarden(tutorial: true);
    final ap = ApproachController(random: Random(3), clock: _clock(tester), settings: ApproachSettings.current);
    final g = await _open(tester, approach: ap);
    expect(g.tutorialRunning, isTrue, reason: '試験の前提(案内の途中)が崩れた');
    expect(ap.model.paused, isTrue);
    expect(ap.debugHasTimer, isFalse, reason: '止めているのにタイマーがある');
    expect(ap.poke('suzume').pokedMoved, isFalse);
    expect(ap.poke('suzume').pokedMoved, isFalse);
    await tester.pump(const Duration(seconds: 60));
    expect(ap.tierOf('suzume'), isNull, reason: '案内の間は、ふだんの段のまま(試作は段を決めない)');
    expect(ap.model.countersClear, isTrue);
    await _closePage(tester);
  });

  // ── 記録は動かない(K1。本物の庭の画面)───────────────────────────
  testWidgets('K1: 本物の庭の画面で、つつく・絵に触れる・待つ・見えなくなる・スクロールを回しても、記録も保存も1ビットも変わらない',
      (tester) async {
    await _seedGarden();
    final ap = ApproachController(random: Random(1), clock: _clock(tester), settings: ApproachSettings.current);
    final tab = ValueNotifier(true);
    final g = await _open(tester, approach: ap, tab: tab);
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> dump() => {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final before = (
      state: core.encodeCurrentState(g.toState(), now: DateTime.utc(2026)),
      observed: Map.of(g.observed),
      birdDays: Map.of(g.birdDays),
      discovered: Set.of(g.discovered),
      visiting: List.of(g.visiting),
      done: g.ritualDoneFor == null ? null : Set.of(g.ritualDoneFor!),
      saved: dump(),
    );
    final r = Random(1);
    var moved = 0;
    String tiers() => [for (final b in g.visiting) ap.tierOf(b)].join();
    var last = tiers();
    for (var op = 0; op < 250; op++) {
      final x = r.nextDouble();
      if (x < 0.35 && tab.value) {
        final id = g.visiting[r.nextInt(g.visiting.length)];
        await tester.tap(find.byKey(ValueKey('perch_$id')), warnIfMissed: false);
      } else if (x < 0.45 && tab.value) {
        final rect = tester.getRect(find.byKey(const ValueKey('scene_touch')));
        await tester.tapAt(rect.topLeft + const Offset(3, 3));
      } else if (x < 0.55) {
        tab.value = !tab.value; // 別のタブへ・戻る
      } else if (x < 0.6 && tab.value) {
        // スクロール(引きずる)。絵に触れたことにはならない。戻してから続ける
        // (ずれたまま鳥をつつくと、見出しのつまみを押してしまうことがある)。
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pump(const Duration(seconds: 1));
        tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      }
      await tester.pump(Duration(milliseconds: 200 + r.nextInt(6000)));
      if (tiers() != last) {
        moved++;
        last = tiers();
      }
    }
    expect(moved, greaterThan(3), reason: '回しても段が一度も変わらない(試験が空回り)');
    expect(core.encodeCurrentState(g.toState(), now: DateTime.utc(2026)), before.state);
    expect(g.observed, before.observed);
    expect(g.birdDays, before.birdDays);
    expect(g.discovered, before.discovered);
    expect(g.visiting, before.visiting);
    expect(g.ritualDoneFor, before.done);
    expect(dump(), before.saved, reason: '端末ローカルの保存が変わった');
    expect(prefs.getKeys(), before.saved.keys.toSet(), reason: '保存のキーが増えた');
    await _closePage(tester);
  });

  // ── 耳を澄ましている間(K12)──────────────────────────────────
  testWidgets('K12: 耳を澄ましている間は、触っても触らなくても儀式の動きは同じ(同じ乱数なら)。試作は何も変えない',
      (tester) async {
    final sizes = chibiSizes();
    const ids = ['mejiro', 'suzume', 'hiyodori'];
    Future<List<String>> listen(bool touch) async {
      final ap = ApproachController(random: Random(5), clock: _clock(tester), settings: ApproachSettings());
      ap.sync(usual: {'mejiro': 'b3', 'suzume': 'b1', 'hiyodori': 'b2'},
          wPrime: {'mejiro': 0.9, 'suzume': 0.9, 'hiyodori': 0.9});
      final r = Ritual(ids, Random(42),
          start: {for (final b in ids) b: Ritual.branchOfDepth(ap.tierOf(b)!)});
      ap.setListening(true);
      final epoch = ap.epoch;
      Widget scene() => MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: TreeScene(
                  scene: loadScene('satoyama'),
                  approach: ap,
                  birds: [
                    for (final b in ids)
                      PerchedBird(
                          id: b,
                          english: b,
                          depth: Ritual.depthName(r.branch[b]!),
                          chibi: 'assets/sprites/chibi/$b.png',
                          dots: sizes[b]),
                  ],
                ),
              ),
            ),
          );
      await tester.pumpWidget(scene());
      final history = <String>[];
      await r.start(() => history.add([for (final b in ids) r.branch[b]].join()),
          assetOf: (b) => 'assets/birds/$b.mp3');
      for (var i = 0; i < 240; i++) {
        if (touch && i % 2 == 0) {
          await tester.tap(find.byKey(ValueKey('perch_${ids[i % 3]}')), warnIfMissed: false);
          await tester.tapAt(tester.getRect(find.byKey(const ValueKey('scene_touch'))).topLeft +
              const Offset(3, 3));
        }
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpWidget(scene());
      }
      r.stop();
      expect(ap.epoch, epoch, reason: '耳を澄ましている間に試作が元に戻した');
      expect(ap.model.countersClear, isTrue, reason: '耳を澄ましている間に、試作が何か数えた');
      for (final b in ids) {
        expect(ap.tierOf(b), isNull, reason: '止めている間は儀式の段をそのまま使う');
      }
      await tester.pumpWidget(const SizedBox());
      return [...history, 'met:${(r.met.toList()..sort()).join(',')}'];
    }

    final quiet = await listen(false);
    final touched = await listen(true);
    expect(touched, quiet, reason: '触ったせいで儀式の動きが変わった(触ったから会えなかった、が起きうる)');
    expect(quiet.length, greaterThan(20));
  });
}
