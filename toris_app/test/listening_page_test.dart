/// 庭の画面そのもので、耳を澄ます間の「画面を点けたままにする口」と ritualDoneFor を見る
/// (2026-12-03。企画部の案 §11-1)。
///
/// 決まりそのもの(`marksRitualDone`・`ScreenAwake`)は `listening_test.dart`。
/// ここでは**配線**を見る: 始まりで口が呼ばれ、120秒・「もういい」・アプリを離れた・
/// 画面を閉じた、の**どの終わり方でも外される**こと。止まり方ごとに ritualDoneFor が
/// 置かれる/置かれないこと。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _data() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// 京都の庭。2羽が来ていて、案内は済み。最後に見たのはいま(留守のぶんは進まない)。
Future<void> _seedGarden() async {
  SharedPreferences.setMockInitialValues({});
  final g = Garden(_data());
  g.plant('sakura');
  g.plant('camellia');
  g.visiting
    ..clear()
    ..addAll(['mejiro', 'hiyodori']);
  g.tutorialStep = core.kTutorialSteps;
  g.noticeOptIn = false;
  final now = DateTime.now();
  g.lastSeenAt = now;
  g.lastOpenDay = '${now.year}-${now.month}-${now.day}';
  await g.save();
}

/// 画面を点けたままにする口(toris/radio の keepScreenOn)に送られた値。
final List<bool> _screen = [];

void _mockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async {
    if (c.method == 'keepScreenOn') {
      _screen.add((c.arguments as Map)['on'] as bool);
    }
    return true;
  });
  // 新しい鳥の知らせ・目覚まし(通知の許可)は、ここでは何もしない。
  m.setMockMethodCallHandler(
      const MethodChannel('toris/new_bird'), (c) async => null);
  m.setMockMethodCallHandler(
      const MethodChannel('toris/alarm'), (c) async => null);
  // 会えた知らせの板の下の静かなバナー(広告)。広告の口は独自の符号化なので、
  // メッセージの段階で「成功・中身なし」を返す(何も読み込まない)。
  m.setMockMessageHandler(_adsChannel,
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
}

const _adsChannel = 'plugins.flutter.io/google_mobile_ads';

void _unmockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
    m.setMockMethodCallHandler(MethodChannel(n), null);
  }
  m.setMockMessageHandler(_adsChannel, null);
}

/// 庭の画面を開いて、起動(資産の読み込み・留守のぶん)が終わるまで待つ。
Future<Garden> _open(WidgetTester tester) async {
  // Pixel 6a の幅(411 論理px)で、下の一覧まで作られる縦の長さにする。
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(1080, 5250);
  addTearDown(tester.view.reset);
  Garden? garden;
  await tester.runAsync(() async {
    await tester.pumpWidget(
        MaterialApp(home: GardenPage(onChanged: (g) => garden = g)));
    for (var i = 0; i < 100 && garden == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  expect(garden, isNotNull, reason: '庭の画面が起動しなかった');
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.text('Listen closely'), findsOneWidget);
  return garden!;
}

Future<void> _tapListen(WidgetTester tester) async {
  await tester.tap(find.text('Listen closely'));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(() {
    _screen.clear();
    _mockChannels();
  });
  tearDown(_unmockChannels);

  testWidgets(
      '始まりで画面を点け、アプリを離れた・「もういい」・120秒のどれでも外す。'
      '会えないまま離れた回だけ ritualDoneFor を置かない', (tester) async {
    await _seedGarden();
    final g = await _open(tester);
    expect(g.ritualCounts, isTrue);
    // 途中で落ちても、次の試験に「前面から外れた」状態を残さない。
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    // ── 1. 誰にも会えないまま、アプリが前面から外れた(画面が消えた) ──
    await _tapListen(tester);
    expect(_screen, [true], reason: '始まりで画面を点けたままにする');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_screen, [true, false], reason: 'アプリを離れたら外す');
    expect(g.ritualCounts, isTrue,
        reason: '会えないまま離れた回は ritualDoneFor を置かない(やり直せば記録される)');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Listen closely'), findsOneWidget);

    // ── 2. 「もういい」で止めた ──
    await _tapListen(tester);
    expect(_screen, [true, false, true]);
    await tester.tap(find.text('Enough'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_screen, [true, false, true, false], reason: '「もういい」でも外す');
    expect(g.ritualCounts, isFalse,
        reason: '「もういい」で止めた回は今どおり置く(同じ顔ぶれで水増しさせない)');

    // ── 3. 120秒まで聴いた ──
    g.ritualDoneFor = null; // 新しい顔ぶれとして、もう一度数える回にする
    expect(g.ritualCounts, isTrue);
    await _tapListen(tester);
    expect(_screen.last, isTrue);
    for (var s = 0; s < 125; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_screen, [true, false, true, false, true, false],
        reason: '120秒で終わったら外す');
    expect(g.ritualCounts, isFalse, reason: '120秒まで聴いた回は今どおり置く');
    expect(_screen.where((v) => v).length, _screen.where((v) => !v).length,
        reason: '点けた回数と外した回数が同じ(点けっぱなしが残らない)');

    // 開いている板(会えた知らせ)などを片づけて、画面を閉じる。
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('耳を澄ましている途中で庭の画面が閉じられても、画面の点灯を外す', (tester) async {
    await _seedGarden();
    await _open(tester);
    await _tapListen(tester);
    expect(_screen, [true]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    expect(_screen, [true, false]);
  });
}
