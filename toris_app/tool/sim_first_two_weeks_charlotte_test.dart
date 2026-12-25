// シャーロット版の最初の14日(2026-12-26 ハナノキ4組の前後比較用。京都版 sim_first_two_weeks_test.dart の写し+鳥ごとの「1回でも来た割合」)。
// Garden.catchUp と同じ計算を、時刻だけ差し替えて回す。
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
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
  final landPlants = [
    for (final e in data.plants.entries)
      if ('${(e.value as Map)['biome']}'.contains('charlotte')) e.key
  ];

  void run(String label, List<int> openHours, int startPlants,
      int plantsByDay3) {
    const runs = 300;
    const days = 14;
    final newSpecies = List.filled(days + 1, 0.0);
    final anyNew = List.filled(days + 1, 0);
    final emptyOpens = List.filled(days + 1, 0);
    final opens = List.filled(days + 1, 0);
    final cum = List.filled(days + 1, 0.0);
    final nameByDay = List.filled(days + 1, 0);
    final name3ByDay = List.filled(days + 1, 0);
    final everArrived = <String, int>{};
    final firstDay = <String, int>{};
    final sameFaces = List.filled(days + 1, 0); // その日、来た鳥が全部知っている顔
    for (var s = 0; s < runs; s++) {
      final rng = Random(s);
      // アプリの初回起動と同じく、土地の決まりで餌台を置く(京都も 2026-12-13 から開放型)。
      final g = Garden(data, biomeId: 'charlotte')..settleFeeders();
      final shuffled = [...landPlants]..shuffle(rng);
      var pi = 0;
      for (var i = 0; i < startPlants; i++) {
        g.plant(shuffled[pi++]);
      }
      // 0日目 20:00 に始める(チュートリアル)。
      var t = DateTime(2026, 11, 20, 20);
      simCatchUp(g, t, rng);
      final seen = <String>{};
      var named = false;
      var named3 = false;
      for (var d = 1; d <= days; d++) {
        if (d == 3) {
          while (g.planted.length < plantsByDay3 && pi < shuffled.length) {
            g.plant(shuffled[pi++]);
          }
        }
        var newToday = 0;
        var arrivedToday = 0;
        for (final h in openHours) {
          t = DateTime(2026, 11, 20 + d, h);
          simCatchUp(g, t, rng);
          opens[d]++;
          if (g.visiting.isEmpty) emptyOpens[d]++;
          newToday += g.lastFirstTimers.length;
          arrivedToday += g.lastArrivals.length;
          for (final b in g.lastArrivals) {
            if (seen.add(b)) {
              everArrived[b] = (everArrived[b] ?? 0) + 1;
              firstDay[b] = (firstDay[b] ?? 0) + d;
            }
          }
          final before = g.discovered.length;
          listen(g);
          newToday += g.discovered.length - before;
        }
        newSpecies[d] += newToday;
        if (newToday > 0) anyNew[d]++;
        if (arrivedToday > 0 && newToday == 0) sameFaces[d]++;
        cum[d] += g.discovered.length;
        if (!named && g.observed.values.any((v) => core.nicknameSlots(v) > 0)) {
          named = true;
        }
        if (named) nameByDay[d]++;
        if (!named3 && g.observed.values.any((v) => v >= 3)) named3 = true;
        if (named3) name3ByDay[d]++;
      }
    }
    // ignore: avoid_print
    print('\n== $label ==');
    // ignore: avoid_print
    print('日\t新種(平均)\t新種あり%\t来たが全部既知%\t空の庭%\t累計種\t名前解禁%');
    for (var d = 1; d <= days; d++) {
      // ignore: avoid_print
      print('$d\t${(newSpecies[d] / runs).toStringAsFixed(2)}'
          '\t${(100 * anyNew[d] / runs).round()}'
          '\t${(100 * sameFaces[d] / runs).round()}'
          '\t${(100 * emptyOpens[d] / opens[d]).round()}'
          '\t${(cum[d] / runs).toStringAsFixed(1)}'
          '\t${(100 * nameByDay[d] / runs).round()}'
          '\t3回なら${(100 * name3ByDay[d] / runs).round()}');
    }
    // ignore: avoid_print
    print('鳥\t1回でも来た割合%\t(来た回の)平均初日');
    final ks = everArrived.keys.toList()..sort();
    for (final b in ks) {
      // ignore: avoid_print
      print('$b\t${(100 * everArrived[b]! / runs).round()}'
          '\t${(firstDay[b]! / everArrived[b]!).toStringAsFixed(1)}');
    }
  }

  test('最初の14日', () {
    run('A 受け身: 1本だけ植え、朝晩2回開く', [8, 21], 1, 1);
    run('B ふつう: 2本で始め3日目に4本、朝晩2回', [8, 21], 2, 4);
    run('C 1日1回: 1本、夜だけ', [21], 1, 1);
    run('D 最初に2本、朝晩2回(増やさない)', [8, 21], 2, 2);
  });
}
