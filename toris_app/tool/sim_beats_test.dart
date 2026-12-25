// 声→着地の2コマ(issue #51)の前後比較。到来の仕組みは変えていないので、来訪・登録の数字は
// 「2コマの計画を作る/作らない」で同じ乱数なら完全に一致するはず。それを確かめ、待ち時間も数える。
// 実行: flutter test tool/sim_beats_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/arrival_beats.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/popups.dart';

import 'sim_first_bird_test.dart' show simCatchUp;
import 'dart:convert';
import 'dart:io';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));

  test('2コマの前後(2本で始め、朝8時・夜21時に開く、400回×14日)', () {
    for (final biome in ['kyoto', 'charlotte']) {
      final plants = [
        for (final e in data.plants.entries)
          if ('${(e.value as Map)['biome']}'.contains(biome)) e.key
      ];
      const runs = 400;
      // 前=計画なし / 後=計画あり。同じ乱数。
      final res = <bool, List<double>>{};
      var opens = 0, withArr = 0, full = 0, short = 0, ms = 0;
      var quiet = 0, quietOpens = 0;
      for (final withBeat in [false, true]) {
        var cum14 = 0.0, newSp = 0.0, visits = 0.0;
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final g = Garden(data, biomeId: biome)..settleFeeders();
          final pick = [...plants]..shuffle(rng);
          g.plant(pick[0]);
          g.plant(pick[1]);
          var t = DateTime(2026, 11, 20, 20);
          simCatchUp(g, t, rng);
          for (var d = 1; d <= 14; d++) {
            for (final h in [8, 21]) {
              t = DateTime(2026, 11, 20 + d, h);
              final od = g.openDays;
              final away = g.lastSeenAt == null
                  ? 0.0
                  : t.difference(g.lastSeenAt!).inMinutes / 60.0;
              simCatchUp(g, t, rng);
              visits += g.lastArrivals.length;
              newSp += g.lastFirstTimers.length;
              if (withBeat) {
                final arr = [
                  for (final b in g.lastArrivals)
                    MetBird(b, g.lastFirstTimers.contains(b))
                ];
                final beat = planArrivalBeat(arr);
                opens++;
                if (arr.isNotEmpty) withArr++;
                switch (beat.kind) {
                  case BeatKind.full:
                    full++;
                  case BeatKind.short:
                    short++;
                  case BeatKind.none:
                    break;
                }
                ms += beat.firstFrameMs;
                if (arr.isEmpty && g.visiting.isNotEmpty) {
                  quietOpens++;
                  if (g.openDays > od && away >= 6 && familiarLine(g, arr) != null) {
                    quiet++;
                  }
                }
              }
            }
          }
          cum14 += g.discovered.length;
        }
        res[withBeat] = [visits / runs, newSp / runs, cum14 / runs];
      }
      // ignore: avoid_print
      print('$biome 前: 来訪 ${res[false]![0].toStringAsFixed(2)} 新種 ${res[false]![1].toStringAsFixed(2)} 14日累計 ${res[false]![2].toStringAsFixed(2)}\n'
          '$biome 後: 来訪 ${res[true]![0].toStringAsFixed(2)} 新種 ${res[true]![1].toStringAsFixed(2)} 14日累計 ${res[true]![2].toStringAsFixed(2)}\n'
          '  開いた回 $opens / 来訪のあった回 $withArr(${(100 * withArr / opens).round()}%) / 丁寧(full) $full(${(100 * full / opens).toStringAsFixed(1)}%) / 短い $short(${(100 * short / opens).toStringAsFixed(1)}%) / 2コマなし(来訪あり) ${withArr - full - short}\n'
          '  1回開くあたりの追加の待ち 平均 ${(ms / opens / 1000).toStringAsFixed(2)}秒(来訪のあった回だけなら ${(ms / withArr / 1000).toStringAsFixed(2)}秒)。タップで飛ばせる\n'
          '  来訪が無く庭に知っている鳥がいる回 $quietOpens のうち、おかえりの一文だけの板が出る回 $quiet(${(100 * quiet / opens).toStringAsFixed(1)}% of 全回)');
      expect(res[true], res[false]); // 来訪・新種・登録は一致
    }
  });
}
