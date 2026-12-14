/// 今朝きてくれた鳥の1枚(`showMorningCard`)。CEO 2026-11-18 承認。
///
/// 守ること: 鳴いた鳥がいなければ出さない / 渡された鳥だけを出す(原則4)/
/// 日付は数字だけ / 録音者の名前を出す。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/alarm.dart';
import 'package:toris_app/alarm/morning_card.dart';
import 'package:toris_app/credits.dart';
import 'package:toris_app/i18n.dart';

Future<void> _open(WidgetTester tester, List<String> birds) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => ElevatedButton(
        onPressed: () =>
            showMorningCard(ctx, birds, now: DateTime(2026, 11, 18, 6, 30)),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  test('日付は 月/日 の数字だけ', () {
    expect(morningDateLine(DateTime(2026, 1, 5)), '1/5');
    expect(morningDateLine(DateTime(2026, 11, 18)), '11/18');
  });

  testWidgets('鳴いた鳥がいなければ、何も出さない', (tester) async {
    await _open(tester, const []);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('1羽なら、その鳥の名前・日付・録音者を1枚に出す', (tester) async {
    await _open(tester, const ['blue_jay']);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(t('Your morning callers')), findsOneWidget);
    expect(find.text('11/18'), findsOneWidget);
    expect(find.text(alarmBirdName('blue_jay')), findsOneWidget);
    final credit = creditLine('blue_jay');
    if (credit != null) expect(find.text(credit), findsOneWidget);
  });

  testWidgets('3羽なら3羽とも出し、渡していない鳥は出さない', (tester) async {
    const birds = ['blue_jay', 'northern_cardinal', 'american_goldfinch'];
    await _open(tester, birds);
    for (final b in birds) {
      expect(find.text(alarmBirdName(b)), findsOneWidget, reason: b);
    }
    final others = [
      for (final b in alarmBirds)
        if (!birds.contains(b.key)) b.key
    ];
    for (final b in others) {
      expect(find.text(alarmBirdName(b)), findsNothing, reason: '$b は鳴いていない');
    }
  });

  testWidgets('とじるで閉じる', (tester) async {
    await _open(tester, const ['blue_jay']);
    await tester.tap(find.text(t('Close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
