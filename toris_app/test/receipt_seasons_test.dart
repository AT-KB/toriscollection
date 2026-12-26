/// 来訪レシート・季節小セット・アラーム信頼性・週の手紙の生態レポート(issue #73)。
///
/// 守ること: 根拠の無い因果を書かない / プレビューとレシートが食い違わない / 季節セットは減らない・罰が無い /
/// 検出できないものは断言しない / 手紙は記録のある週だけ。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/alarm/morning_card.dart';
import 'package:toris_app/alarm/reliability.dart';
import 'package:toris_app/garden/eco_report.dart';
import 'package:toris_app/garden/first_bird.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/season_sets.dart';
import 'package:toris_app/garden/season_sets_card.dart';
import 'package:toris_app/garden/why_came.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {
      for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'
    });

void main() {
  final data = _real();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  test('部位の資産は出典(bird_plant_links.json)と一致している', () {
    final src = (jsonDecode(File('../toris_collection/data_sources/bird_plant_links.json')
            .readAsStringSync()) as Map)['links'] as List;
    final want = <String, String>{
      for (final l in src)
        if (const {'fruit', 'seed', 'nectar', 'bud'}.contains(l['part']))
          '${l['bird']}|${l['plant']}': '${l['part']}'
    };
    expect(data.parts, want);
  });

  test('レシート: 植えた1本につながる鳥は、プレビューと同じ植物を言う(食い違わない)', () {
    var checked = 0;
    for (final plant in data.plants.keys) {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.plant(plant);
      for (final b in birdsForPlant(g, plant)) {
        final l = whyLink(g, b);
        expect(l, isNotNull, reason: '$plant → $b');
        expect(l!.plantId, plant, reason: '$plant → $b');
        expect(receiptSentence(g, b), isNotNull);
        checked++;
      }
    }
    expect(checked, greaterThan(0));
  });

  test('レシート: 部位は出典にある組だけ「実」などと言う。無ければ言わない。つながりが無い鳥には何も言わない', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    for (final b in data.birds.keys) {
      expect(receiptSentence(g, b), isNull);
      expect(receiptChain(g, b), isNull);
    }
    var withPart = 0, withoutPart = 0;
    for (final plant in data.plants.keys) {
      final g2 = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g2.plant(plant);
      for (final b in core.landBirds('kyoto', data.birds)) {
        final l = whyLink(g2, b);
        if (l == null || l.insectId != null) continue;
        final part = data.parts['$b|${l.plantId}'];
        expect(l.part, part);
        final s = receiptSentence(g2, b)!;
        final plantName = nameOf(data.plants[l.plantId], l.plantId);
        if (part == 'fruit') {
          expect(s, contains('$plantNameの実を食べに'));
          withPart++;
        } else if (part == null) {
          expect(s, contains('$plantNameを食べに'));
          expect(s, isNot(contains('の実')));
          expect(s, isNot(contains('の種')));
          withoutPart++;
        }
        expect(s, contains('が来ました'));
      }
    }
    expect(withPart, greaterThan(0));
    expect(withoutPart, greaterThan(0));
  });

  test('季節セット: 2羽以上の季節だけ・鳥は土地の鳥で実を食べる記録がある', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final sets = seasonSets(g);
    expect(sets, isNotEmpty);
    expect(sets.any((s) => s.season == SeasonName.winter), isTrue);
    final land = core.landBirds('kyoto', data.birds);
    for (final s in sets) {
      expect(s.birds.length, greaterThanOrEqualTo(kMinSetSize));
      for (final b in s.birds) {
        expect(land, contains(b));
        final eats = (data.birds[b] as Map)['eats_plants'] as List;
        expect(eats.any((p) => data.parts['$b|$p'] == 'fruit'), isTrue);
      }
    }
  });

  test('季節セット: 京都の冬は気温がよく合う3羽。夏は組を作らない(データを動かしたらここで気づく)', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final sets = {for (final s in seasonSets(g)) s.season: s.birds};
    expect(sets[SeasonName.winter], ['aoji', 'ikaru', 'kakesu']);
    expect(sets.containsKey(SeasonName.summer), isFalse);
  });

  test('季節セット: 会った鳥は季節が過ぎても減らない・取り逃しは無い', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final winter = seasonSets(g).firstWhere((s) => s.season == SeasonName.winter);
    expect(stateOf(g, winter), SetState.notStarted);
    g.discovered.add(winter.birds.first);
    expect(stateOf(g, winter), SetState.started);
    final jan = DateTime(2027, 1, 10), jul = DateTime(2027, 7, 10);
    expect(inSeason(g, winter, jan), isTrue);
    expect(inSeason(g, winter, jul), isFalse);
    expect(metCount(g, winter), 1); // 日付に左右されない
    expect(setNote(g, winter, jul), contains('また会えます'));
    for (final b in winter.birds) {
      g.discovered.add(b);
    }
    expect(stateOf(g, winter), SetState.complete);
    expect(setNote(g, winter, jul), contains('ずっと残ります'));
    expect(setNote(g, winter, jul), isNot(contains('逃')));
  });

  testWidgets('季節セットの画面: 空欄と開始済みが見える', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final winter = seasonSets(g).firstWhere((s) => s.season == SeasonName.winter);
    g.discovered.add(winter.birds.first);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SeasonSetsCard(g: g, now: DateTime(2027, 1, 10))))));
    await tester.tap(find.text('🍂 季節のセット'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('season_count_winter')), findsOneWidget);
    expect(
        (tester.widget(find.byKey(const ValueKey('season_count_winter'))) as Text).data,
        '1/${winter.birds.length}');
    expect(find.byKey(const ValueKey('season_note_winter')), findsOneWidget);
  });

  test('アラーム信頼性: 条件ごとに問題を出し、問題が無ければ空', () {
    expect(alarmIssues(exactAllowed: true, notifyAllowed: true, batteryUnrestricted: true),
        isEmpty);
    expect(
        alarmIssues(exactAllowed: false, notifyAllowed: false, batteryUnrestricted: false),
        [AlarmIssue.exactAlarm, AlarmIssue.notifications, AlarmIssue.battery]);
    expect(issueBody(AlarmIssue.battery), contains('端末によっては'));
    expect(reliabilityNotes().join(), contains('強制停止'));
    expect(reliabilityNotes().join(), isNot(contains('点')));
  });

  test('朝レシート: きのうと今日の来訪だけ・来ていなければ空・時刻は言わない', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.plant('nanten');
    final now = DateTime(2027, 1, 10, 7);
    expect(morningReceipts(g, now), isEmpty);
    final b = core.landBirds('kyoto', data.birds).firstWhere((x) => whyLink(g, x) != null);
    g.log.addVisit(b, '2027-01-09');
    g.log.addVisit('hiyodori', '2027-01-05'); // 古い
    final rs = morningReceipts(g, now);
    expect(rs.map((r) => r.bird), [b]);
    expect(rs.single.sentence, receiptSentence(g, b));
  });

  test('週の手紙: 生態レポートは記録のある週の鳥から・次の一手は未会の鳥を数だけ', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.plant('nanten');
    final b = core.landBirds('kyoto', data.birds).firstWhere((x) => whyLink(g, x) != null);
    g.discovered.add(b);
    g.log.addVisit(b, '2027-01-06'); // 水曜
    final l = weekLetter(g, DateTime(2027, 1, 12))!;
    final h = weekHighlight(g, l)!;
    expect(h.bird, b);
    expect(h.sentence, receiptSentence(g, b));
    final eco = ecoParagraphs(g, l);
    expect(eco.first, contains('今週のつながり'));
    final n = nextStep(g);
    if (n != null) {
      expect(g.planted, isNot(contains(n.plant)));
      expect(eco.last, contains('かもしれません'));
      expect(eco.last, isNot(contains('${nameOf(data.birds[b], b)}が')));
    }
    // 来た鳥がつながらない週は、ハイライトを作らない。
    final g2 = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g2.log.addVisit(b, '2027-01-06');
    final l2 = weekLetter(g2, DateTime(2027, 1, 12))!;
    expect(weekHighlight(g2, l2), isNull);
  });
}
