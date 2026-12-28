/// 記録の上限600件(#130): 回転で落ちるのは日々のログ(`GardenLog.events`)だけで、
/// 長期の材料(最初の出会いの日・会えた日数・つながり・節目・庭守り)は別台帳に残ることを固定する。
/// 設計: docs/team/proposals/2026-12-28_記録の上限600件と長期記録の保全_点検_設計.md
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  final bird = data.birds.keys.first;

  test('上限を超えて回転しても、最初の出会い・会えた日数・つながりは別台帳に残る', () async {
    SharedPreferences.setMockInitialValues({});
    final g = Garden(data, biomeId: 'kyoto');
    g.firstMetDay[bird] = '2026-01-01';
    g.birdDays[bird] = 3;
    g.book.noteFirst(bird, '2026-01-01');
    g.log.addVisit(bird, '2026-01-01'); // いちばん古い日々のログ
    g.log.addLinks(['$bird|p:x'], '2026-01-01');
    for (var i = 0; i < kLogCap + 10; i++) {
      g.log.addVisit('b$i', '2026-06-01');
    }
    expect(g.log.events.length, kLogCap);
    expect(g.log.events.any((e) => e.bird == bird), isFalse, reason: '日々のログは回転で落ちる');

    await g.save();
    final back = Garden(data, biomeId: 'kyoto');
    await back.restore();
    expect(back.firstMetDay[bird], '2026-01-01');
    expect(back.birdDays[bird], 3);
    expect(back.log.links['$bird|p:x'], '2026-01-01', reason: 'つながりは上限なしの別マップ');
    expect(
        gardenWalk(back).entries.any((e) => e.kind == WalkKind.firstMet && e.day == '2026-01-01' && e.id == bird),
        isTrue,
        reason: '庭の歩みの「初めて会えた」は回転後も出る');
  });
}
