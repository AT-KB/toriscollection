// 最初の1羽をその場で迎える(issue #49)の前後比較。同じ乱数・同じ植物で、迎える/迎えないを並べる。
// 実行: flutter test tool/sim_first_bird_test.dart
// Garden.catchUp と同じ計算を、時刻だけ差し替えて回す。
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/first_bird.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void simCatchUp(Garden g, DateTime now, Random rng) {
  final last = g.lastSeenAt;
  final todayKey = '${now.year}-${now.month}-${now.day}';
  if (g.lastOpenDay != todayKey) {
    g.lastOpenDay = todayKey;
    g.openDays += 1;
  }
  g.lastTicks = 0;
  g.lastArrivals = [];
  g.lastDepartures = [];
  g.lastFirstTimers.clear();
  if (last != null && g.planted.isNotEmpty) {
    final r = core.evolveWhileAway(
      plantedPlants: g.planted,
      biomeId: g.biomeId,
      month: now.month,
      residents: g.visiting.toSet(),
      lastSeenAt: last,
      now: now,
      rng: rng,
      plantsData: g.data.plants,
      insectsData: g.data.insects,
      birdsData: g.data.birds,
      biomes: g.data.biomes,
      seasonOffset: g.data.seasonOffset,
      placedFeatures: g.feeders,
      arrivalBonusFn:
          core.makeArrivalBonusFn(g.itemPlacement, g.biomeId, g.data.birds),
      departureBonus: core.itemDepartureBonus(g.itemPlacement),
      baffled: core.isBaffleActive(g.itemPlacement),
      tickCountFn: core.pacedTickCount,
      arrivalScaleFn: core.makeArrivalScaleFn(g.data.birds,
          openDays: g.openDays, meets: g.observed),
    );
    g.lastTicks = r.ticks;
    g.visiting
      ..clear()
      ..addAll(r.residents);
    g.lastArrivals = r.arrivals;
    g.planted
      ..clear()
      ..addAll(r.plantedFinal);
    g.lastFirstTimers
        .addAll(r.arrivals.where((b) => !g.discovered.contains(b)));
    g.discovered.addAll(r.arrivals);
    g.keepOneBird();
  }
  if (last == null) {
    g.lastSeenAt = now;
  } else if (g.lastTicks > 0) {
    g.lastSeenAt = core.pacedLastSeen(last, now, g.lastTicks);
  }
}

/// 耳を澄ます(楽観: 庭にいる鳥とは全員会えたことにする)。
int listen(Garden g) {
  if (g.visiting.isEmpty || !g.ritualCounts) return 0;
  for (final b in g.visiting) {
    g.observed[b] = (g.observed[b] ?? 0) + 1;
    g.discovered.add(b);
  }
  g.ritualDoneFor = g.visiting.toSet();
  return g.visiting.length;
}

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));

  void run(String biome, bool first, {int runs = 400}) {
    final plants = [
      for (final e in data.plants.entries)
        if ('${(e.value as Map)['biome']}'.contains(biome)) e.key
    ];
    var d0 = 0.0, d1New = 0.0, cum1 = 0.0, cum14 = 0.0, empty1 = 0, opens1 = 0;
    var noLink = 0;
    for (var s = 0; s < runs; s++) {
      final rng = Random(s);
      final g = Garden(data, biomeId: biome)..settleFeeders();
      final pick = [...plants]..shuffle(rng);
      g.plant(pick[0]);
      g.plant(pick[1]);
      var t = DateTime(2026, 11, 20, 20);
      simCatchUp(g, t, rng);
      if (first) {
        final r = g.welcomeFirstBird(Random(s + 99991));
        if (r.birdId == null) noLink++;
      }
      d0 += g.discovered.length;
      for (var d = 1; d <= 14; d++) {
        for (final h in [8, 21]) {
          t = DateTime(2026, 11, 20 + d, h);
          simCatchUp(g, t, rng);
          if (d == 1) {
            opens1++;
            if (g.visiting.isEmpty) empty1++;
            d1New += g.lastFirstTimers.length;
          }
        }
        if (d == 1) cum1 += g.discovered.length;
      }
      cum14 += g.discovered.length;
    }
    // ignore: avoid_print
    print('$biome\t${first ? "あり" : "なし"}\t'
        '直後の種数 ${(d0 / runs).toStringAsFixed(2)}\t'
        '1日目の新種(来訪) ${(d1New / runs).toStringAsFixed(2)}\t'
        '1日目終わり累計 ${(cum1 / runs).toStringAsFixed(2)}\t'
        '14日累計 ${(cum14 / runs).toStringAsFixed(2)}\t'
        '1日目の空の庭 ${(100 * empty1 / opens1).round()}%\t'
        '迎えられず ${(100 * noLink / runs).round()}%');
  }

  test('最初の1羽の前後(2本で始め、朝晩2回開く)', () {
    for (final b in ['kyoto', 'charlotte']) {
      run(b, false);
      run(b, true);
    }
  });
}
