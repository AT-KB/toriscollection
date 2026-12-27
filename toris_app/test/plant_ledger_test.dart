/// 植えた植物の台帳(issue #87)。実際の記録だけを言う / 日付を作らない / 追い立てない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/plant_ledger.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

void main() {
  final data = _real();
  // 出典のある (鳥, 植物) の組を1つ取る。
  final pair = data.parts.keys.first.split('|');
  final bird = pair[0], plant = pair[1];
  final other = data.birds.keys.firstWhere((b) {
    final e = (data.birds[b]?['eats_plants'] as List?) ?? const [];
    return !e.contains(plant) && data.parts['$b|$plant'] == null;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  Garden mk() {
    final g = Garden(data, biomeId: 'kyoto');
    g.planted.add(plant);
    return g;
  }

  test('植わっていない植物は台帳なし', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(plantLedger(g, plant), isNull);
  });

  test('記録の無い植栽は日付を作らず「前の版から」と言う', () {
    final g = mk();
    final l = plantLedger(g, plant)!;
    expect(l.legacy, isTrue);
    expect(l.plantedOn, isNull);
    expect(ledgerDateLine(l), '前の版からある植物です');
    L10n.lang.value = Lang.en;
    expect(ledgerDateLine(l), 'From an earlier version');
  });

  test('植えた日があれば日数を言う', () {
    final g = mk();
    g.plantedOn[plant] = '2026-12-01';
    final l = plantLedger(g, plant, DateTime(2026, 12, 27))!;
    expect(l.days, 26);
    expect(ledgerDateLine(l), contains('26日'));
    L10n.lang.value = Lang.en;
    expect(ledgerDateLine(l), contains('26 days'));
  });

  test('来ていない鳥は名前も数も出さない・見出しも黙る', () {
    final g = mk();
    final l = plantLedger(g, plant)!;
    expect(l.birds, isEmpty);
    expect(ledgerHeadline(l), isNull);
  });

  test('会った鳥だけ載る。つながらない鳥は載らない。部位は出典がある組だけ', () {
    final g = mk();
    g.birdDays[bird] = 12;
    g.firstMetDay[bird] = '2026-12-02';
    g.birdDays[other] = 5; // つながりなし
    final l = plantLedger(g, plant)!;
    expect(l.birds.map((b) => b.birdId), [bird]);
    final line = ledgerBirdLine(l.birds.single);
    expect(line, contains('会えた12日'));
    expect(line, contains('最初 2026-12-02'));
    expect(l.birds.single.part, data.parts['$bird|$plant']);
    expect(ledgerHeadline(l), isNot(contains('食べました')));
  });

  test('最初の日の記録が無ければ「最初」を言わない', () {
    final g = mk();
    g.birdDays[bird] = 3;
    final line = ledgerBirdLine(plantLedger(g, plant)!.birds.single);
    expect(line, isNot(contains('最初')));
  });

  test('常連さんの名前があれば出る', () {
    final g = mk();
    g.birdDays[bird] = 3;
    g.book.setName(bird, 'ミカン');
    final line = ledgerBirdLine(plantLedger(g, plant)!.birds.single);
    expect(line, contains('ミカン'));
  });

  test('台帳を見ても庭の状態は変わらない(読むだけ)', () {
    final g = mk();
    g.birdDays[bird] = 3;
    final before = jsonEncode(g.toState().toString());
    plantLedger(g, plant);
    expect(jsonEncode(g.toState().toString()), before);
    expect(g.plantedOn.containsKey(plant), isFalse);
  });

  group('植える前の記録(issue #91)', () {
    Garden cand() => Garden(data, biomeId: 'kyoto'); // 植えていない

    test('初回・会った鳥なし: 何も足さない', () {
      expect(plantRecord(cand(), plant), isNull);
    });

    test('会った鳥だけ載る。つながらない鳥・未会の鳥は載らない', () {
      final g = cand();
      g.birdDays[bird] = 7;
      g.birdDays[other] = 9;
      final r = plantRecord(g, plant)!;
      expect(r.map((b) => b.birdId), [bird]);
      expect(ledgerBirdLine(r.single), contains('会えた7日'));
    });

    test('植わっている植物には出さない(台帳 #87 の役目)', () {
      final g = cand()..planted.add(plant);
      g.birdDays[bird] = 7;
      expect(plantRecord(g, plant), isNull);
    });

    test('見出しは記録であって推薦でないと言い、順位・断定を含まない', () {
      for (final lang in [Lang.ja, Lang.en]) {
        L10n.lang.value = lang;
        final h = recordHeadline();
        expect(h, isNot(contains('食べました')));
        expect(h, isNot(contains('あと')));
        expect(h, anyOf(contains('おすすめではありません'), contains('not a recommendation')));
      }
    });

    test('読むだけ: 庭の状態も植えた日も変わらない', () {
      final g = cand();
      g.birdDays[bird] = 3;
      final before = g.toState().toString();
      plantRecord(g, plant);
      expect(g.toState().toString(), before);
      expect(g.plantedOn.containsKey(plant), isFalse);
    });
  });
}
