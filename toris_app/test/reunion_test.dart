/// 久しぶりに会えた常連さんの一文(issue #136)。30日以上・実記録がある日だけ・1羽だけ・重ねない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/reunion.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

const today = '2026-12-29';

void main() {
  final data = _real();
  final ids = data.birds.keys.toList()..sort();
  final a = ids[0], b = ids[1];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Garden gardenWith(Map<String, String> prev) {
    final g = Garden(data, biomeId: 'kyoto');
    for (final e in prev.entries) {
      g.book.noteDay(e.key, '2026-01-01');
      g.lastPrevMet[e.key] = e.value;
    }
    return g;
  }

  test('30日以上ぶり: 一文が出る(日本語・英語・事実だけ)', () {
    final g = gardenWith({a: '2026-11-29'}); // ちょうど30日
    final r = reunionVisit(g, [a], today: today)!;
    expect(r.days, 30);
    final ja = reunionSentence(g, r);
    expect(ja, contains('30日ぶりに会えました'));
    for (final w in ['待って', '寂し', '渡り', '季節', 'ずっと']) {
      expect(ja, isNot(contains(w)));
    }
    L10n.lang.value = Lang.en;
    expect(reunionSentence(g, r), contains('30 days since last time'));
  });

  test('29日ぶりでは出ない(閾値)', () {
    final g = gardenWith({a: '2026-11-30'});
    expect(reunionVisit(g, [a], today: today), isNull);
  });

  test('前回会えた日の記録が無い旧セーブ・初めて会う鳥には出ない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.book.noteDay(a, '2026-01-01');
    expect(g.lastPrevMet, isEmpty);
    expect(reunionVisit(g, [a], today: today), isNull);
  });

  test('未登録の種(常連さんでない)には出ない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.lastPrevMet[a] = '2026-01-01';
    expect(g.book.regs.containsKey(a), isFalse);
    expect(reunionVisit(g, [a], today: today), isNull);
  });

  test('今回来ていない鳥には出ない', () {
    final g = gardenWith({a: '2026-01-01'});
    expect(reunionVisit(g, [b], today: today), isNull);
  });

  test('複数該当: 間隔が長い順、同じなら鳥ID順で1羽だけ', () {
    final g = gardenWith({a: '2026-10-01', b: '2026-09-01'});
    expect(reunionVisit(g, [a, b], today: today)!.birdId, b);
    final h = gardenWith({a: '2026-10-01', b: '2026-10-01'});
    expect(reunionVisit(h, [b, a], today: today)!.birdId, a);
  });

  test('#132 の一文と同じ日は、#132 を優先して再会の一文は出さない', () {
    final g = gardenWith({a: '2026-01-01'});
    expect(reunionForBoard(g, [a], plantedFirstShown: true, today: today), isNull);
    expect(reunionForBoard(g, [a], plantedFirstShown: false, today: today), isNotNull);
  });

  test('名前があれば既存の名前表示(labelFor)に従う', () {
    final g = gardenWith({a: '2026-01-01'});
    g.book.setName(a, 'ピースケ');
    final s = reunionSentence(g, reunionVisit(g, [a], today: today)!);
    expect(s, contains(g.labelFor(a)));
    expect(s, contains('ピースケ'));
  });

  test('catchUp: 更新直前の前回会えた日を拾い、同じ日に開き直すと重複しない・記録の無い鳥は拾わない', () {
    final g = Garden(data, biomeId: 'kyoto');
    g.visiting.addAll([a, b]);
    g.discovered.addAll([a, b]);
    g.birdDays[a] = 3;
    g.lastMetDay[a] = '2026-10-01';
    g.lastSeenAt = DateTime(2026, 12, 29, 8);
    g.catchUp(Random(1), at: DateTime(2026, 12, 29, 9));
    expect(g.lastPrevMet[a], '2026-10-01');
    expect(g.lastPrevMet.containsKey(b), isFalse, reason: '記録が無い鳥は作らない');
    expect(g.lastMetDay[a], today);
    g.catchUp(Random(1), at: DateTime(2026, 12, 29, 10));
    expect(g.lastPrevMet, isEmpty, reason: '同じ日に開き直しても一文は繰り返さない');
  });
}
