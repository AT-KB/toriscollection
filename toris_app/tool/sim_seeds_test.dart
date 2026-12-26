// 一時的なシミュレーション(リワード設計 issue #64)。たねの残高・植栽回数が、人のタイプ別にどうなるか。
// 来訪は本物の `core.evolveWhileAway`、たねは本物の `SeedPocket`/`Garden.plant`。
// 植え方の行動は**仮定**(実データではない)。`dart` ではなく `flutter test tool/sim_seeds_test.dart` で回す。
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/morning_card.dart' show morningChoices;
import 'package:toris_app/garden/attachment.dart' show weekStartOf;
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
  g.settleSeeds(now);
  if (last == null) {
    g.lastSeenAt = now;
  } else if (g.lastTicks > 0) {
    g.lastSeenAt = core.pacedLastSeen(last, now, g.lastTicks);
  }
}


class Persona {
  final String name;
  final bool Function(int day, Random rng) opens;
  final bool alarm; // 起きた朝にアプリが開いていて止める日の割合(下で 0.8 と仮定)
  const Persona(this.name, this.opens, {this.alarm = false});
}

double q(List<int> xs, double p) {
  final s = [...xs]..sort();
  return s[((s.length - 1) * p).round()].toDouble();
}

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  final personas = [
    Persona('毎日開く', (d, r) => true),
    Persona('毎日開く+目覚まし', (d, r) => true, alarm: true),
    Persona('2日に1回', (d, r) => d % 2 == 0),
    Persona('3日に1回', (d, r) => d % 3 == 0),
    Persona('週に1回', (d, r) => d % 7 == 0),
    Persona('気まぐれ(40%)', (d, r) => r.nextDouble() < 0.4),
  ];
  const runs = 200;
  const days = 60;
  test('sim', () {
    final out = StringBuffer();
    out.writeln('| タイプ | 植えた回数(新しい植物) 7日/14日/30日/60日 | 残高 中央値 7/30/60日 | 上限7に張り付いた人 30日/60日 | 0の日の割合(開いた日) | 庭が満ぱいで使えない日の割合 | 払えず見送った回数/人(60日) |');
    out.writeln('|---|---|---|---|---|---|---|');
    for (final p in personas) {
      final plantsAt = {7: <int>[], 14: <int>[], 30: <int>[], 60: <int>[]};
      final balAt = {7: <int>[], 30: <int>[], 60: <int>[]};
      var openCount = 0, zeroOpens = 0, fullOpens = 0, blocked = 0;
      var capped30 = 0, capped60 = 0;
      for (var s = 0; s < runs; s++) {
        final rng = Random(s);
        final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
        // 新規: たね7。最初の1本(チュートリアル)を植える。
        final first = morningChoices(g).first;
        g.plant(first);
        var t = DateTime(2027, 1, 4, 20); // 月曜
        simCatchUp(g, t, rng);
        var lastLetterWeek = '';
        var spentPlants = 1;
        for (var d = 1; d <= days; d++) {
          t = DateTime(2027, 1, 4 + d, 8);
          final opened = p.opens(d, rng);
          if (opened) {
            simCatchUp(g, t, rng); // 毎日ぶんは settleSeeds が日付差で足す
            openCount++;
            if (p.alarm && rng.nextDouble() < 0.8) g.pocket.grantMorning(t);
            // 週の手紙: 月曜をまたいで初めて開いた週に1回読む(記録がある前提=来訪があれば)
            final wk = '${weekStartOf(t)}';
            if (wk != lastLetterWeek && d > 7) {
              lastLetterWeek = wk;
              g.pocket.grantLetter(weekStartOf(t));
            }
            // 植える行動(仮定): 庭に空きがあれば、払える中で新しい鳥につながるものを1つ。
            // 空きが無ければ、5日おきに1つ取り除いて別の新しい植物を試す。
            if (g.planted.length >= g.maxPlants && d % 5 == 0) {
              g.remove(g.planted.first);
            }
            if (g.planted.length < g.maxPlants) {
              final c = morningChoices(g);
              if (c.isNotEmpty) {
                g.plant(c.first);
                spentPlants++;
              } else {
                // 払えるものが無い: 高いもので見送ったか(新しい植物が残っているのに)
                final left = g.availablePlants.where((x) => !g.pocket.grown.contains(x));
                if (left.isNotEmpty) {
                  blocked++;
                  zeroOpens++;
                }
              }
            } else {
              fullOpens++;
            }
          }
          for (final k in plantsAt.keys) {
            if (d == k) plantsAt[k]!.add(spentPlants);
          }
          for (final k in balAt.keys) {
            if (d == k) balAt[k]!.add(g.pocket.balance);
          }
          if (d == 30 && g.pocket.balance >= 7) capped30++;
          if (d == 60 && g.pocket.balance >= 7) capped60++;
        }
      }
      String pl(int k) => q(plantsAt[k]!, 0.5).toStringAsFixed(0);
      out.writeln('| ${p.name} | ${pl(7)} / ${pl(14)} / ${pl(30)} / ${pl(60)} '
          '| ${q(balAt[7]!, 0.5).toStringAsFixed(0)} / ${q(balAt[30]!, 0.5).toStringAsFixed(0)} / ${q(balAt[60]!, 0.5).toStringAsFixed(0)} '
          '| ${(capped30 * 100 / runs).toStringAsFixed(0)}% / ${(capped60 * 100 / runs).toStringAsFixed(0)}% '
          '| ${(zeroOpens * 100 / openCount).toStringAsFixed(0)}% '
          '| ${(fullOpens * 100 / openCount).toStringAsFixed(0)}% '
          '| ${(blocked / runs).toStringAsFixed(1)} |');
    }
    File('/tmp/sim_seeds.md').writeAsStringSync(out.toString());
    // ignore: avoid_print
    print(out);
  });
}
