/// きょうの一羽(アプリ側)。CEO 2026-11-19。
///
/// 守ること: 答えても図鑑・会った回数・庭は変わらない(水増ししない)/
/// 同じ日に二度は数えない / 当てた日の合計は減らない / 画面で答え合わせができる。
///
/// 2026-11-29(「庭の見た目」§9): 答えになれるのは**ちびドット・写真・録音の3つがそろう鳥**。
/// 答え合わせは**ちびドット(整数倍)+本物の写真**+撮影者・ライセンスの1行+録音者の1行。
///  - Q1 大きい絵の有無で候補が変わらない
///  - Q3 アプリの材料から作る候補が、Python(毎朝の動画)の fixture と同じ
///  - Q4 答え合わせの中身(英語・日本語)。写真が無い鳥は候補に入らない
///  - Q8 答えても何も増えない(下の「答えても図鑑・…」)
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/credits.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/daily_bird_card.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

final _photosRaw = File('assets/data/photo_credits.json').readAsStringSync();
final _recordingsRaw = File('assets/birds/_credits.json').readAsStringSync();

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
    Garden.chibiDots = {
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''):
              pngSize(File(f.path).readAsBytesSync())!
    };
    registerSpeciesNames(data.birds);
  });
  setUp(() {
    // 候補の材料(写真・録音)。アプリは起動時に読む(main.dart)。
    setPhotoCreditsForTest(parsePhotoCredits(_photosRaw));
    setCreditsForTest(parseBirdCredits(_recordingsRaw));
    L10n.lang.value = Lang.en;
  });
  tearDown(() => L10n.lang.value = Lang.en);

  test('答えても図鑑・会った回数・庭は変わらない。同じ日に二度は数えない', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final q = g.dailyQuiz(now: DateTime(2026, 11, 20))!;
    expect(Garden.dailyEligibleIds, contains(q.answer),
        reason: 'ちびドット・写真・録音がそろう鳥から出す');
    expect(g.chibiFor(q.answer), isNotNull);
    expect(photoPathFor(q.answer), isNotNull);
    expect(creditOf(q.answer), isNotNull);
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

  test('アプリの材料(ちびドット・写真・録音)から作る候補は、毎朝の動画(Python)と同じ', () {
    final fx = (jsonDecode(File('../toris_core/test/fixtures/daily_bird.json')
            .readAsStringSync()) as Map)
        .cast<String, dynamic>();
    expect(Garden.dailyEligibleIds, {for (final e in fx['eligible'] as List) '$e'},
        reason: 'py -3 tools/daily_bird.py --fixture で作り直したか');
    // 録音の無い鳥(イカル)は、問いが鳴らせないので入らない。
    expect(Garden.dailyEligibleIds.contains('ikaru'), creditOf('ikaru') != null);
  });

  test('大きい絵の有無で、候補も答えも変わらない(Q1)', () {
    final g = Garden(data, biomeId: 'kyoto');
    final days = [
      for (var i = 0; i < 60; i++) DateTime(2026, 11, 1).add(Duration(days: i))
    ];
    List<String?> answers() =>
        [for (final d in days) g.dailyQuiz(now: d)?.answer];
    final before = answers();
    final eligible = Garden.dailyEligibleIds;
    final keep = Garden.detailIds;
    try {
      // 大きい絵を1つ消す / 全部消す。
      Garden.detailIds = {...keep}..remove(before.first);
      expect(Garden.dailyEligibleIds, eligible);
      expect(answers(), before);
      Garden.detailIds = {};
      expect(answers(), before);
    } finally {
      Garden.detailIds = keep;
    }
  });

  test('写真が無い鳥は答えにならない(答え合わせには必ず写真がある)', () {
    final g = Garden(data, biomeId: 'kyoto');
    final day = DateTime(2026, 11, 20);
    final a = g.dailyQuiz(now: day)!.answer;
    final all = parsePhotoCredits(_photosRaw);
    setPhotoCreditsForTest({...all}..remove(a));
    expect(Garden.dailyEligibleIds.contains(a), isFalse);
    for (var i = 0; i < 120; i++) {
      final q = g.dailyQuiz(now: day.add(Duration(days: i)));
      if (q == null) continue;
      expect(q.answer, isNot(a), reason: '写真の無い $a が答えになった');
      expect(photoPathFor(q.answer), isNotNull);
    }
    setPhotoCreditsForTest({});
    expect(g.dailyQuiz(now: day), isNull, reason: '写真が1枚も無ければ出題しない');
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

  for (final lang in Lang.values) {
    testWidgets('答え合わせに、ちびドット(整数倍)・写真・撮影者とライセンス・録音者が出る(${lang.name})',
        (tester) async {
      L10n.lang.value = lang;
      // Pixel 6a(1080x2400・倍率2.625)。
      const dpr = 2.625;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
      final q = g.dailyQuiz()!;
      final a = q.answer;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: DailyBirdCard(g, onChanged: () async {}))));
      await tester.tap(find.text(t("🎧 Today's bird")));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nameOf(data.birds[a], a)));
      await tester.pumpAndSettle();

      // ちびドット: 庭の4倍 = 1ドット20物理px。位置も物理pxにそろう。
      final chibi = find.byKey(ValueKey('daily_chibi_$a'));
      expect(chibi, findsOneWidget);
      final r = tester.getRect(chibi);
      final dots = Garden.chibiDots[a]!;
      final dotPx = gardenDotPhysical(dpr) * kRevealDotMultiplier;
      expect(dotPx, 20);
      expect(r.width * dpr, closeTo(dots.w * dotPx, 1e-6));
      expect(r.height * dpr, closeTo(dots.h * dotPx, 1e-6));
      for (final v in [r.left * dpr, r.top * dpr]) {
        expect((v - v.roundToDouble()).abs(), lessThan(1e-6), reason: '物理pxの半端 $v');
      }
      // 大きい絵(図鑑の絵)ではない。
      expect(
          find.byWidgetPredicate((w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName == 'assets/sprites/${a}_detail.png'),
          findsNothing);
      // 写真は右に、ちびドットより小さく。
      final photo = find.byKey(ValueKey('photo_$a'));
      expect(photo, findsOneWidget);
      expect(tester.getCenter(photo).dx, greaterThan(r.center.dx));
      expect(tester.getSize(photo).width, lessThan(r.width));
      // 撮影者・ライセンスの1行と、録音者の1行。
      expect(find.text(photoCreditLine(a)!), findsOneWidget);
      expect(find.text(creditLine(a)!), findsOneWidget);
      expect(photoCreditLine(a), contains(photoOf(a)!.author));
      expect(photoCreditLine(a), contains(photoOf(a)!.license));
      if (lang == Lang.ja) {
        expect(find.textContaining('📷 写真:'), findsOneWidget);
        expect(find.textContaining('🎙 録音:'), findsOneWidget);
      } else {
        expect(find.textContaining('📷 Photo:'), findsOneWidget);
        expect(find.textContaining('🎙 Recording:'), findsOneWidget);
        expect(find.textContaining('写真'), findsNothing, reason: '英語の人に日本語が漏れる');
        expect(find.textContaining('録音'), findsNothing, reason: '英語の人に日本語が漏れる');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('いちばん大きい鳥(アオサギ)でも、ちびドットと写真が横に収まる', (tester) async {
    const dpr = 2.625;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    // アオサギが答えになる日を探す。
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    DateTime? day;
    for (var i = 0; i < 400 && day == null; i++) {
      final d = DateTime(2026, 1, 1).add(Duration(days: i));
      if (g.dailyQuiz(now: d)?.answer == 'aosagi') day = d;
    }
    expect(day, isNotNull);
    final q = g.dailyQuiz(now: day)!;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () => showDailyBirdDialog(ctx, g, q),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(nameOf(data.birds['aosagi'], 'aosagi')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'はみ出し(overflow)');
    final r = tester.getRect(find.byKey(const ValueKey('daily_chibi_aosagi')));
    expect(r.width * dpr, closeTo(25 * 20, 1e-6), reason: 'アオサギも庭の4倍(大きさの順番を崩さない)');
    final p = tester.getRect(find.byKey(const ValueKey('photo_aosagi')));
    expect(p.left, greaterThanOrEqualTo(r.right));
    expect(p.width, greaterThanOrEqualTo(kRevealPhotoMin - 0.5));
  });

  test('答え合わせの倍率は庭の4倍。狭い画面だけ整数のまま下げる', () {
    const dot = 5 / 2.625;
    expect(
        revealMultiplier(contentWidth: 411.43 - 128, gardenDot: dot, widestDots: 25),
        4);
    expect(revealMultiplier(contentWidth: 232, gardenDot: 2.0, widestDots: 25), 2);
    expect(revealMultiplier(contentWidth: 100, gardenDot: 2.0, widestDots: 25), 1);
  });
}
