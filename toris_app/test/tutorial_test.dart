/// はじめての案内。**進み方と、封じ方**を機械で確かめる。
///
/// 現行は「ブロックしない」作りだったので、ここは移植ではなく作り直し。
/// だからこそ、決めた通りに動くかを試験で押さえる。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/tutorial_overlay.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

void main() {
  group('段の進み方', () {
    test('植えたら、押さなくても次へ進む', () {
      // 「次へ」で進める段と、**実際にやらないと進まない段**がある。
      expect(core.resolveTutorialStep(1, hasPlanted: false), 1,
          reason: 'まだ植えていないので、その場に留まる');
      expect(core.resolveTutorialStep(1, hasPlanted: true), 2,
          reason: '植え終えたら繰り上がる');
      // 他の段は繰り上げない
      expect(core.resolveTutorialStep(0, hasPlanted: true), 0);
      expect(core.resolveTutorialStep(2, hasPlanted: true), 2);
    });

    // CEO 2026-11-18(機能の戦略 F1): 植える段は**2つ**。1本だと初日の約6割が空の庭。
    test('植える段は2つ植えるまで進まない(画面は planted.length >= kTutorialPlants を渡す)', () {
      expect(core.kTutorialPlants, 2);
      for (final n in [0, 1, 2, 3]) {
        expect(
            core.resolveTutorialStep(1,
                hasPlanted: n >= core.kTutorialPlants),
            n >= 2 ? 2 : 1,
            reason: '$n 本植えた');
      }
      expect(core.tutorialStepContent(1).title, 'Plant two things');
      expect(core.tutorialStepContent(1, planted: 1).title, 'Plant one more');
    });

    // 2.0.8〜2.0.9 で植える段の本文が日本語にならなかった(2026-11-19 実機で発覚)。
    test('案内の見出しと本文とボタンは、全部日本語の辞書にある', () {
      for (var step = 0; step < core.kTutorialSteps; step++) {
        for (final planted in [0, 1]) {
          for (final visitor in [true, false]) {
            final c = core.tutorialStepContent(step,
                planted: planted, hasVisitor: visitor);
            expect(L10n.dictionary.containsKey(c.title), isTrue, reason: c.title);
            expect(L10n.dictionary.containsKey(c.body), isTrue, reason: c.body);
            if (c.nextLabel != null) {
              expect(L10n.dictionary.containsKey(c.nextLabel), isTrue,
                  reason: c.nextLabel);
            }
          }
        }
      }
      // 最後の段の2つ目のボタン(画面側で足す)。
      expect(L10n.dictionary.containsKey('Wake up to birdsong tomorrow'), isTrue);
    });

    test('4段を踏み切ると終わる。それ以上は増えない', () {
      var s = 0;
      for (var i = 0; i < core.kTutorialSteps; i++) {
        expect(core.tutorialIsDone(s), isFalse, reason: '$s 段目でまだ終わり扱い');
        s = core.advanceTutorialStep(s);
      }
      expect(core.tutorialIsDone(s), isTrue);
      expect(core.advanceTutorialStep(s), core.kTutorialSteps,
          reason: '踏み切った後も増えない');
    });

    test('土地・植える・見守るの段には「次へ」が無い(実際にやるまで進めない)', () {
      expect(core.tutorialStepContent(0).nextLabel, isNull);
      expect(core.tutorialStepContent(1).nextLabel, isNull);
      expect(core.tutorialStepContent(1, planted: 1).nextLabel, isNull);
      expect(core.tutorialStepContent(2).nextLabel, isNull);
      expect(core.tutorialStepContent(3).nextLabel, isNotNull);
    });

    // 2026-12-31: 植えた直後に最初の1羽が来る(#49)ので、案内はその鳥に会いに行く段にした。
    test('3段目は「そっと見守る」に会いに行く。ボタンの名前と同じ言葉で言う', () {
      final c = core.tutorialStepContent(2, hasVisitor: true);
      expect(c.body, contains('Watch quietly'),
          reason: '庭のボタン t("Watch quietly") と同じ言葉');
      expect(L10n.dictionary[c.body], contains('そっと見守る'),
          reason: '日本語でもボタンの「そっと見守る」と同じ言葉');
    });

    test('庭に鳥がいないときは会いに行けと言わず、行き止まりにもしない', () {
      final c = core.tutorialStepContent(2, hasVisitor: false);
      expect(c.body, isNot(contains('Watch quietly')), reason: '嘘をつかない(原則4)');
      expect(c.nextLabel, isNotNull, reason: '押すものが無いまま暗い幕に閉じ込めない');
    });

    test('植える段は、1つ植えたら「あと1つ」と言う(数字や段の番号は出さない)', () {
      final first = core.tutorialStepContent(1);
      final second = core.tutorialStepContent(1, planted: 1);
      expect(first.title, isNot(second.title));
      expect(second.title, isNot(contains('/')));
      expect(second.body, isNot(contains('1/2')));
    });

    test('読むだけの「虫が来ました」の段は、もう無い', () {
      for (var i = 0; i < core.kTutorialSteps; i++) {
        expect(core.tutorialStepContent(i).title, isNot('Insects came'));
      }
    });

    test('文は短い(1段2行に収まる長さ)', () {
      for (var i = 0; i < core.kTutorialSteps; i++) {
        for (final planted in [0, 1]) {
          for (final visitor in [true, false]) {
            final c = core.tutorialStepContent(i,
                planted: planted, hasVisitor: visitor);
            expect(c.title.length, lessThan(30), reason: '$i 段目の見出しが長い');
            expect(c.body.length, lessThan(90), reason: '$i 段目の本文が長い');
          }
        }
      }
    });
  });

  group('覆い', () {
    testWidgets('穴の外は押せない。穴の中は下まで指が届く', (tester) async {
      var outsideTapped = 0;
      var insideTapped = 0;
      final target = GlobalKey();

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stack(children: [
            Column(children: [
              const SizedBox(height: 100),
              // 穴を開ける対象
              SizedBox(
                key: target,
                width: 200,
                height: 60,
                child: ElevatedButton(
                    onPressed: () => insideTapped++,
                    child: const Text('inside')),
              ),
              const SizedBox(height: 60),
              SizedBox(
                width: 200,
                height: 60,
                child: ElevatedButton(
                    onPressed: () => outsideTapped++,
                    child: const Text('outside')),
              ),
            ]),
            TutorialOverlay(
                targetKey: target, title: 'T', body: 'B'),
          ]),
        ),
      ));
      // 1度描いてから測る(GlobalKey の位置は描画後に決まる)
      await tester.pumpAndSettle();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stack(children: [
            Column(children: [
              const SizedBox(height: 100),
              SizedBox(
                key: target,
                width: 200,
                height: 60,
                child: ElevatedButton(
                    onPressed: () => insideTapped++,
                    child: const Text('inside')),
              ),
              const SizedBox(height: 60),
              SizedBox(
                width: 200,
                height: 60,
                child: ElevatedButton(
                    onPressed: () => outsideTapped++,
                    child: const Text('outside')),
              ),
            ]),
            TutorialOverlay(
                targetKey: target, title: 'T', body: 'B'),
          ]),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('outside'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(outsideTapped, 0, reason: '穴の外は押せてはいけない');

      await tester.tap(find.text('inside'));
      await tester.pumpAndSettle();
      expect(insideTapped, 1, reason: '穴の中は下まで届くはず');
    });

    testWidgets('「次へ」が無い段は、ボタンを出さない', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: TutorialOverlay(title: 'Choose your land', body: 'B'),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Choose your land'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing,
          reason: '実際に操作するまで進めない段');
    });

    testWidgets('急かす飾りを出さない(残り時間・進捗・段数)', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: TutorialOverlay(
              title: 'Plant something', body: 'Plants bring insects.'),
        ),
      ));
      await tester.pumpAndSettle();
      // 原則1「受動的である」。段の番号すら出さない。
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('1/4'), findsNothing);
      expect(find.textContaining('Step'), findsNothing);
    });
  });
}
