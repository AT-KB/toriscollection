/// 戻ってきた庭を空っぽにしない(`Garden.keepOneBird`)。CEO 2026-11-17。
///
/// 守ること: **植えたものを食べる鳥しか置かない**(原則4)/ **会ったことのある
/// 鳥しか置かない**(図鑑を増やさない。CEO 2026-11-18 案A)/ 何も植えていなければ
/// 空のまま / 誰かいれば何もしない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

double _p(Garden g, String id) => core
    .arrivalProbability(
        birdId: id, web: g.web, biomeId: g.biomeId, birdsData: g.data.birds)
    .probability;

void main() {
  final data = _real();

  List<String> canCome(Garden g) => [
        for (final id in data.birds.keys)
          if (_p(g, id) > 0) id
      ];

  test('植えてあって誰もいなければ、植えたものを食べる、会ったことのある鳥を1羽置く', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final known = canCome(g).first;
    g.discovered.add(known);
    g.keepOneBird();
    expect(g.visiting, {known});
    expect(_p(g, known), greaterThan(0), reason: '$known は今の庭で来られない鳥');
    expect(g.lastArrivals, contains(known), reason: 'おかえりで「来ていました」と出る');
    expect(g.lastFirstTimers, isEmpty, reason: '会ったことがあるので「はじめまして」ではない');
  });

  test('会ったことのない鳥しか来られなければ、空のまま。図鑑も増えない', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    expect(canCome(g), isNotEmpty, reason: '来られる鳥はいる(でも会ったことがない)');
    g.keepOneBird();
    expect(g.visiting, isEmpty);
    expect(g.discovered, isEmpty, reason: 'くじを経ずに図鑑が増えてはいけない');
    expect(g.lastFirstTimers, isEmpty);
  });

  test('会ったことのある鳥の中で、一番来やすい鳥を選ぶ', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final can = [
      for (final id in data.birds.keys)
        if (_p(g, id) > 0) id
    ];
    expect(can.length, greaterThan(1), reason: '比べられる候補が要る');
    // 一番来やすい鳥は会ったことがない。残りの2羽だけ会ったことがある。
    can.sort((a, b) => _p(g, a).compareTo(_p(g, b)));
    expect(can.length, greaterThan(2), reason: '比べられる候補が要る');
    final low = can[0], mid = can[1];
    g.discovered.addAll([low, mid]);
    g.keepOneBird();
    expect(g.visiting.single, mid, reason: '会ったことのない ${can.last} は選ばない');
  });

  test('旅立ったはずの子が残ったら、「旅立っていきました」から外す', () {
    final g = Garden(data, biomeId: 'kyoto')..planted.add('enoki');
    final b = canCome(g).first;
    final again = Garden(data, biomeId: 'kyoto')
      ..planted.add('enoki')
      ..discovered.add(b)
      ..lastDepartures = [b];
    again.keepOneBird();
    expect(again.visiting.single, b);
    expect(again.lastDepartures, isEmpty);
    expect(again.lastArrivals, isEmpty, reason: '来たのではなく、残った');
  });

  test('何も植えていなければ空のまま。誰かいれば何もしない', () {
    final empty = Garden(data, biomeId: 'kyoto')..keepOneBird();
    expect(empty.visiting, isEmpty);
    final busy = Garden(data, biomeId: 'kyoto')
      ..planted.add('enoki')
      ..visiting.add('suzume');
    busy.keepOneBird();
    expect(busy.visiting, {'suzume'});
  });
}
