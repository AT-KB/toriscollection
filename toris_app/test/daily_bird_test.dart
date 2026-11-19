/// きょうの一羽(アプリ側)。CEO 2026-11-19。
///
/// 守ること: 答えても図鑑・会った回数・庭は変わらない(水増ししない)/
/// 同じ日に二度は数えない / 当てた日の合計は減らない / 画面で答え合わせができる。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/daily_bird_card.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  setUpAll(() {
    Garden.spriteIds = {
      for (final f in Directory('assets/sprites').listSync())
        if (f.path.endsWith('.png') && !f.path.endsWith('_detail.png'))
          f.uri.pathSegments.last.replaceAll('.png', '')
    };
    Garden.detailIds = {
      for (final f in Directory('assets/sprites').listSync())
        if (f.path.endsWith('_detail.png'))
          f.uri.pathSegments.last.replaceAll('_detail.png', '')
    };
  });

  test('答えても図鑑・会った回数・庭は変わらない。同じ日に二度は数えない', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final q = g.dailyQuiz(now: DateTime(2026, 11, 20))!;
    expect(Garden.spriteIds, contains(q.answer), reason: '絵のある鳥から出す');
    expect(Garden.detailIds, contains(q.answer), reason: '大きい絵もある鳥から出す');
    expect(g.answerDaily(q, q.answer), isTrue);
    expect(g.quizCorrect, 1);
    expect(g.answerDaily(q, q.answer), isTrue, reason: '二度目は何もしない');
    expect(g.quizCorrect, 1, reason: '同じ日に二度は数えない');
    expect(g.discovered, isEmpty);
    expect(g.observed, isEmpty);
    expect(g.visiting, isEmpty);

    final next = g.dailyQuiz(now: DateTime(2026, 11, 21))!;
    final wrong = next.choices.firstWhere((c) => c != next.answer);
    expect(g.answerDaily(next, wrong), isFalse);
    expect(g.quizCorrect, 1, reason: '外れても減らない');
  });

  testWidgets('カードを押すと4択が出て、答えると答え合わせになる', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final q = g.dailyQuiz()!;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: DailyBirdCard(g, onChanged: () async {}))));
    expect(find.text(t("🎧 Today's bird")), findsOneWidget);
    await tester.tap(find.text(t("🎧 Today's bird")));
    await tester.pumpAndSettle();
    for (final c in q.choices) {
      expect(find.text(nameOf(data.birds[c], c)), findsOneWidget);
    }
    await tester.tap(find.text(nameOf(data.birds[q.answer], q.answer)));
    await tester.pumpAndSettle();
    expect(find.text(t('✨ Correct!')), findsOneWidget);
    expect(find.text(dailyTotalLine(1)), findsOneWidget);
    // まだ庭に来ていない鳥なので、その旨が出る。
    expect(find.text(t('This bird has not visited your garden yet.')),
        findsOneWidget);
  });
}
