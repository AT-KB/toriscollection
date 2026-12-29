/// 久しぶりに会えた常連さんの一文(issue #136)。30日以上・実記録がある日だけ・1羽だけ・重ねない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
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

  ledgerTests();
  catchUpLedgerTests();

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

/// 庭の歩みへの1行(issue #138)。今後起きた分だけ・同日同鳥は1件・旧セーブは作らない。
void ledgerTests() {
  final data = _real();
  final ids = data.birds.keys.toList()..sort();
  final a = ids[0], b = ids[1];

  Garden opened(Map<String, String> lastMet, {Set<String>? regs}) {
    final g = Garden(data, biomeId: 'kyoto');
    for (final id in regs ?? lastMet.keys.toSet()) {
      g.book.noteDay(id, '2026-01-01');
    }
    g.visiting.addAll(lastMet.keys);
    g.discovered.addAll(lastMet.keys);
    for (final e in lastMet.entries) {
      g.birdDays[e.key] = 3;
      g.lastMetDay[e.key] = e.value;
    }
    g.lastArrivals = lastMet.keys.toList();
    return g;
  }

  // catchUp は来訪が乱数なので、台帳に書く部分(lastPrevMet→noteReunion)を同じ条件で直接確かめる。
  void ledger(Garden g, String t) {
    for (final c in reunionsFor(g, g.lastArrivals, today: t)) {
      g.book.noteReunion(c.birdId, t, c.days);
    }
  }

  List<WalkEntry> rows(Garden g) =>
      gardenWalk(g).entries.where((e) => e.kind == WalkKind.reunion).toList();

  test('台帳: 30日以上ぶりで庭の歩みに1行(日英・事実だけ)', () {
    final g = opened({a: '2026-11-29'});
    g.lastPrevMet[a] = '2026-11-29';
    ledger(g, today);
    expect(rows(g).length, 1);
    L10n.lang.value = Lang.ja;
    expect(walkLine(rows(g).single, g), contains('30日ぶりに会えました'));
    L10n.lang.value = Lang.en;
    expect(walkLine(rows(g).single, g), contains('30 days since last time'));
  });

  test('台帳: 29日では残らない・記録の無い旧セーブでは残らない', () {
    final g = opened({a: '2026-11-30'});
    g.lastPrevMet[a] = '2026-11-30';
    ledger(g, today);
    expect(rows(g), isEmpty);
    final h = opened({a: '2026-11-01'});
    ledger(h, today); // lastPrevMet が無い(旧セーブ)
    expect(rows(h), isEmpty);
  });

  test('台帳: 複数該当は全員分(事実)・開き直しても重複しない', () {
    final g = opened({a: '2026-10-01', b: '2026-11-01'});
    g.lastPrevMet.addAll({a: '2026-10-01', b: '2026-11-01'});
    ledger(g, today);
    ledger(g, today);
    expect(rows(g).length, 2);
    expect(g.book.reunions.length, 2);
  });

  test('台帳: #132 と同日でも台帳には残る(板の一文の優先は変えない)', () {
    final g = opened({a: '2026-10-01'});
    g.lastPrevMet[a] = '2026-10-01';
    ledger(g, today);
    expect(rows(g).length, 1);
    expect(reunionForBoard(g, [a], plantedFirstShown: true, today: today), isNull);
  });

  test('台帳: 保存して読み直しても同じ・壊れた値は捨てる・無ければ何も作らない', () {
    final g = opened({a: '2026-10-01'});
    g.lastPrevMet[a] = '2026-10-01';
    ledger(g, today);
    final j = g.book.toJsonString();
    final r = RegularBook.fromJsonString(j)!;
    expect(r.reunions.length, 1);
    expect(r.toJsonString(), j);
    final broken = RegularBook.fromJsonString(
        '{"ru":[["bad","$a",5],["2026-01-01","$a",0],["2026-01-01","$a"]],"regs":{}}');
    expect(broken!.reunions, isEmpty);
    expect(RegularBook.fromJsonString('{"regs":{}}')!.reunions, isEmpty);
  });
}

/// 実際の catchUp を通した台帳(issue #138)。来訪は乱数なので、来た回だけ確かめる。
void catchUpLedgerTests() {
  final data = _real();
  test('catchUp: 久しぶりに来た常連さんが台帳に1件・同じ日の開き直しで増えない', () {
    
    for (final id in data.birds.keys.toList()..sort()) {
      for (var seed = 1; seed <= 6; seed++) {
        final g = Garden(data, biomeId: 'kyoto');
        g.planted.addAll(data.plants.keys.take(8));
        g.book.noteDay(id, '2026-01-01');
        g.birdDays[id] = 3;
        g.lastMetDay[id] = '2026-10-01';
        g.lastSeenAt = DateTime(2026, 12, 28, 8);
        g.catchUp(Random(seed), at: DateTime(2026, 12, 29, 20));
        if (!g.lastArrivals.contains(id)) continue;
        expect(g.book.reunions.where((r) => r.id == id).length, 1);
        expect(g.book.reunions.firstWhere((r) => r.id == id).day, today);
        g.catchUp(Random(seed), at: DateTime(2026, 12, 29, 21));
        expect(g.book.reunions.where((r) => r.id == id).length, 1);
        return;
      }
    }
    fail('来訪が一度も起きなかった(試験が空振り)');
  });
}
