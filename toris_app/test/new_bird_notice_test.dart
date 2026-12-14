/// 新しい鳥の知らせ(機能の戦略 F4、CEO 2026-11-18「全部やれ」)。
///
/// いちばん大事なのは**嘘を知らせないこと**(原則4)。
/// 閉じるときに予約した「◯◯が来ていました」は、通知の時刻を過ぎて開けば
/// 必ず庭の記録(図鑑)に載っていなければならない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  final kyotoPlants = [
    for (final e in data.plants.entries)
      if ('${(e.value as Map)['biome']}'.contains('kyoto')) e.key
  ];

  /// 植えて1回開き、1時間後にもう1回開いてから閉じた庭。
  (Garden, DateTime) closedGarden(int i, DateTime start) {
    final rng = Random(i);
    final g = Garden(data, biomeId: 'kyoto');
    final ps = [...kyotoPlants]..shuffle(rng);
    g.plant(ps[0]);
    g.plant(ps[1]);
    g.catchUp(rng, at: start);
    final close = start.add(const Duration(hours: 1));
    g.catchUp(rng, at: close);
    return (g, close);
  }

  test('通知の時刻を過ぎて開けば、知らせた鳥は必ず図鑑に新しく載っている', () {
    var planned = 0;
    for (var i = 0; i < 300; i++) {
      final start = DateTime(2026, 11, 20, 7 + i % 14);
      final (g, close) = closedGarden(i, start);
      final plan = g.planNewBirdNotice(now: close, seeds: Random(i));
      if (plan == null) continue;
      planned++;
      expect(g.discovered, isNot(contains(plan.birdId)),
          reason: 'まだ載っていない鳥だけを知らせる');
      g.notice = plan;
      // 通知ちょうど / 少しあと / 何日もあと、に開く。
      final open = plan.notifyAt.add(Duration(hours: [0, 3, 50][i % 3]));
      g.catchUp(Random(9999), at: open);
      expect(g.discovered, contains(plan.birdId),
          reason: 'seed $i: ${plan.birdId} を知らせたのに来ていない');
      expect(g.lastFirstTimers, contains(plan.birdId),
          reason: 'おかえりで「はじめまして」と出る');
      expect(g.notice, isNull, reason: '開いたら予約は消える');
    }
    expect(planned, greaterThan(50), reason: '確かめる数が少なすぎる($planned)');
  });

  test('知らせるのは、最後に開いた日の翌日以降・昼間(8時〜21時)だけ', () {
    for (var i = 0; i < 200; i++) {
      final start = DateTime(2026, 11, 20, 7 + i % 15);
      final (g, close) = closedGarden(i, start);
      final plan = g.planNewBirdNotice(now: close, seeds: Random(i));
      if (plan == null) continue;
      final at = plan.notifyAt;
      expect(
          DateTime(at.year, at.month, at.day)
              .isAfter(DateTime(close.year, close.month, close.day)),
          isTrue,
          reason: '同じ日のうちには知らせない(1日に1回まで)');
      expect(at.hour >= 8 && at.hour < 21, isTrue, reason: '夜は鳴らさない: $at');
    }
  });

  test('通知より前に開いたら、予約は使わず今までどおり進む', () {
    final (g, close) = closedGarden(3, DateTime(2026, 11, 20, 9));
    NewBirdNotice? plan;
    for (var s = 0; plan == null && s < 50; s++) {
      plan = g.planNewBirdNotice(now: close, seeds: Random(s));
    }
    expect(plan, isNotNull);
    g.notice = plan;
    g.catchUp(Random(1), at: plan!.notifyAt.subtract(const Duration(minutes: 1)));
    expect(g.notice, isNull, reason: '開いたら予約は消える(通知も取り消す)');
  });

  test('何も植えていなければ予約しない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.catchUp(Random(1), at: DateTime(2026, 11, 20, 9));
    expect(g.planNewBirdNotice(now: DateTime(2026, 11, 20, 10)), isNull);
  });

  test('予約は保存と読み込みで変わらない', () {
    final n = NewBirdNotice(
      seed: 42,
      base: DateTime(2026, 11, 20, 9, 30),
      planted: 'enoki,kaki',
      notifyAt: DateTime(2026, 11, 21, 8),
      month: 11,
      openDays: 3,
      evalAt: DateTime(2026, 11, 21, 6, 30),
      birdId: 'jou_bitaki',
    );
    final back = NewBirdNotice.fromJson(
        (jsonDecode(jsonEncode(n.toJson())) as Map).cast<String, dynamic>());
    expect(back.toJson(), n.toJson());
  });
}
