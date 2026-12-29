/// 庭に来てくれた種の節目(issue #140)。5刻み・事実だけ・保存しない・過去は証明できる分だけ。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/species_milestone.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

void main() {
  final data = _real();
  final ids = data.birds.keys.toList()..sort();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  String d(int i) => '2026-12-${(i + 1).toString().padLeft(2, '0')}';

  /// [dated] 種に日付つきで会った(i 番目は d(i))。[undated] 種は日付なし(旧セーブ)。
  Garden garden({int dated = 0, int undated = 0, Map<int, String>? days}) {
    final g = Garden(data, biomeId: 'kyoto');
    var k = 0;
    for (var i = 0; i < undated; i++) {
      g.birdDays[ids[k++]] = 3;
    }
    for (var i = 0; i < dated; i++) {
      final id = ids[k++];
      g.birdDays[id] = 1;
      g.firstMetDay[id] = days?[i] ?? d(i);
    }
    return g;
  }

  List<WalkEntry> rows(Garden g) =>
      gardenWalk(g).entries.where((e) => e.kind == WalkKind.species).toList();

  test('5種目に届いた日に1行(日英・事実だけ)', () {
    final g = garden(dated: 5);
    expect(rows(g).length, 1);
    expect(rows(g).single.day, d(4));
    expect(walkLine(rows(g).single, g), '庭に来てくれた鳥が5種目になりました');
    L10n.lang.value = Lang.en;
    expect(walkLine(rows(g).single, g), contains('5 bird species'));
    for (final w in ['珍し', 'レア', 'あと', '残り', '%']) {
      expect(walkLine(rows(g).single, g), isNot(contains(w)));
    }
  });

  test('節目未満(4種)では無し', () {
    expect(rows(garden(dated: 4)), isEmpty);
    expect(speciesMilestones(garden(dated: 9)).map((m) => m.n), [5]);
  });

  test('記録の無い旧セーブ(日付なし)では過去の節目行を作らない', () {
    expect(rows(garden(undated: 12)), isEmpty);
    // 日付なし7+日付あり3: 5種目は日がわからない(作らない)、10種目は日付ありの3番目の日。
    final g = garden(undated: 7, dated: 3);
    final m = speciesMilestones(g);
    expect(m.map((x) => x.n), [10]);
    expect(m.single.day, d(2));
    // 日付なし7+日付あり2: 9種。節目は無い。
    expect(rows(garden(undated: 7, dated: 2)), isEmpty);
  });

  test('同じ日に複数種が初来訪して節目を跨いだら、跨いだ節目ごとに1行', () {
    // 4種を別の日に、6種を同じ日に(5種目も10種目もその日)。
    final g = garden(dated: 10, days: {
      for (var i = 0; i < 4; i++) i: d(i),
      for (var i = 4; i < 10; i++) i: '2026-12-20',
    });
    final m = speciesMilestones(g);
    expect(m.map((x) => x.n), [5, 10]);
    expect(m.map((x) => x.day), ['2026-12-20', '2026-12-20']);
    expect(rows(g).length, 2);
  });

  test('開き直しても増えない・保存の往復と移行を2回走らせても同じ', () {
    final g = garden(dated: 12);
    final first = rows(g).map((e) => '${e.day}|${e.detail}').toList();
    expect(first.length, 2);
    // 読むだけ: 何度組んでも同じ。
    expect(rows(g).map((e) => '${e.day}|${e.detail}').toList(), first);
    // 保存形式の往復(新しい保存キーなし)を2回。
    String enc(Garden x) => jsonEncode(x.toState(), toEncodable: (o) => o is Set ? o.toList() : '$o');
    final s1 = enc(g);
    final h = Garden(data, biomeId: 'kyoto')..applyState(jsonDecode(s1) as Map<String, dynamic>);
    final s2 = enc(h);
    final i = Garden(data, biomeId: 'kyoto')..applyState(jsonDecode(s2) as Map<String, dynamic>);
    expect(s2, s1);
    expect(enc(i), s1);
    expect(rows(i).map((e) => '${e.day}|${e.detail}').toList(), first);
  });

  test('実際の catchUp: 来訪した日の firstMetDay から節目が導かれ、開き直しても増えない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.planted.addAll(data.plants.keys.take(8));
    // 日付つきで4種に会った状態から、実際の来訪で5種目以上に届くまで繰り返す。
    for (var i = 0; i < 4; i++) {
      g.birdDays[ids[i]] = 1;
      g.firstMetDay[ids[i]] = d(i);
    }
    g.lastSeenAt = DateTime(2026, 12, 28, 8);
    final rnd = Random(3);
    var t = DateTime(2026, 12, 29, 8);
    for (var n = 0; n < 40 && g.birdDays.length < 5; n++) {
      g.catchUp(rnd, at: t);
      t = t.add(const Duration(days: 1));
    }
    if (g.birdDays.length < 5) fail('5種目に届かなかった(試験が空振り)');
    final m = speciesMilestones(g);
    expect(m.first.n, 5);
    expect(m.first.day, g.firstMetDay[g.firstMetDay.keys.reduce((a, b) =>
        g.firstMetDay[a]!.compareTo(g.firstMetDay[b]!) >= 0 ? a : b)]);
    final before = rows(g).length;
    g.catchUp(rnd, at: t); // 同じ日に開き直しても節目の行は増えない
    g.catchUp(rnd, at: t);
    expect(speciesMilestones(g).where((x) => x.n == 5).length, 1);
    expect(rows(g).length, greaterThanOrEqualTo(before));
  });

  test('分母・達成率・残り数を出さない(ソースに無い)', () {
    final src = File('lib/garden/species_milestone.dart').readAsStringSync();
    final t = src.substring(src.indexOf('String speciesMilestoneText'));
    for (final w in ['/', '%', '残り', 'あと', 'remaining', 'left']) {
      expect(t, isNot(contains(w)), reason: w);
    }
  });
}
