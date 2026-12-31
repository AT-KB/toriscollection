/// はじめての案内を、**庭の画面そのもの**でたどる(2026-12-31 作り直し)。
///
/// 段の文言と進み方の決まりは `tutorial_test.dart`。ここでは配線を見る:
///  - 植え終えて鳥が来ている庭では、「そっと見守る」だけが明るく、押すと見守りが始まって覆いが消える。
///  - 見守りが終わると最後の段(「はじめる」1つと、静かな目覚まし)が出て、押すと案内が終わる。
///  - 鳥がいない庭の3段目は、会いに行けと言わず、そのまま終われる(行き止まりにしない)。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/tutorial_overlay.dart';

/// まっさらな庭(はじめて開いた人)。
///
/// ⚠️ 案内の途中を保存して開き直すと、植えたものがある庭は案内を終えた扱いになる
/// (`garden_state.dart`「既に庭がある人には案内しない」)。だから途中の段は、
/// **開いてから画面で進める**か、開いた後の庭をいじって描き直す。
void _freshGarden() => SharedPreferences.setMockInitialValues({});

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

Future<Garden> _open(WidgetTester tester, {VoidCallback? onOpenAlarm}) async {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(1080, 5250);
  addTearDown(tester.view.reset);
  Garden? garden;
  await tester.runAsync(() async {
    await tester.pumpWidget(MaterialApp(
        home: GardenPage(
            random: Random(3),
            onChanged: (g) => garden = g,
            onOpenAlarm: onOpenAlarm)));
    for (var i = 0; i < 100 && garden == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  expect(garden, isNotNull, reason: '庭の画面が起動しなかった');
  // 覆いが穴の位置を測り直す数フレーム。
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return garden!;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(_mockChannels);
  tearDown(_unmockChannels);

  testWidgets('鳥が来ている庭: 「そっと見守る」を押すと覆いが消え、終わると最後の段が出て、「はじめる」で終わる',
      (tester) async {
    _freshGarden();
    final g = await _open(tester, onOpenAlarm: () {});
    expect(g.tutorialStep, 0);
    expect(find.text('Choose your land'), findsOneWidget);

    // ① 土地をえらぶ(京都)
    await tester.tap(find.text('Kyoto'));
    await _settle(tester);
    expect(g.tutorialStep, 1);
    expect(find.text('Plant two things'), findsOneWidget);

    // ② 2つ植える(一覧のはじめの2つ。ヤブツバキとエゴノキ)
    await tester.tap(find.text('Add'));
    await _settle(tester);
    for (final id in ['camellia', 'egonoki']) {
      await tester.tap(find.text(g.data.plants[id]!['english'] as String));
      await _settle(tester);
    }
    expect(g.planted, containsAll(['camellia', 'egonoki']));
    // シートを閉じると、最初の1羽がその場で来る(#49)。
    await tester.tapAt(const Offset(20, 20));
    await _settle(tester);
    expect(find.byKey(const ValueKey('first_bird_popup')), findsOneWidget);
    await tester.tap(find.text('View the garden'));
    await _settle(tester);
    expect(g.visiting, isNotEmpty);
    expect(g.tutorialStep, 2);

    // ③ その鳥にそっと会う
    expect(find.text('A bird came. Go and meet it'), findsOneWidget,
        reason: '植えて鳥が来たら、その鳥に会いに行く段');
    expect(find.text('Watch quietly'), findsOneWidget);

    await tester.tap(find.text('Watch quietly'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.tutorialStep, 3, reason: '押した時点で次へ');
    expect(find.byType(TutorialOverlay), findsNothing,
        reason: '見守るあいだは、暗い幕を出さない');

    // 「おしまい」で止める。会えた板が出ていたら閉じる。
    await tester.tap(find.text('Enough'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final close = find.text('Close').hitTestable();
      if (close.evaluate().isNotEmpty) await tester.tap(close);
      final later = find.text('Later').hitTestable();
      if (later.evaluate().isNotEmpty) await tester.tap(later);
    }
    expect(find.text('Birds come on their own'), findsOneWidget,
        reason: '見守りが終わったら、最後の段');
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Wake up to birdsong tomorrow'), findsOneWidget,
        reason: '目覚ましは静かな2つ目のボタン');

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.tutorialRunning, isFalse);
    expect(find.byType(TutorialOverlay), findsNothing);
  });

  testWidgets('鳥がいない庭の3段目: 会いに行けとは言わず、そのまま「はじめる」で終われる', (tester) async {
    _freshGarden();
    final g = await _open(tester);
    // 植えたが、まだ誰も来ていない庭の3段目(開いたあとに庭をいじって描き直す)。
    g.setBiome('kyoto');
    g.plant('sakura');
    g.plant('camellia');
    g.tutorialStep = 2;
    tester.element(find.byType(GardenPage)).markNeedsBuild();
    await _settle(tester);
    expect(g.visiting, isEmpty);

    expect(find.text('A bird came. Go and meet it'), findsNothing,
        reason: 'いない鳥に会いに行けと言わない(原則4)');
    expect(find.text('Birds come on their own'), findsOneWidget);
    expect(find.text('Wake up to birdsong tomorrow'), findsNothing,
        reason: '目覚ましの入口が無い画面では出さない');

    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.tutorialRunning, isFalse);
  });
}
