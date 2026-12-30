// シミュレーション(提案 2026-12-30「毎日開く価値」)。**毎日1回開いた人に、その日「初めて見るもの」が何日あるか。**
// 来訪は本物の `Garden.catchUp`、文は本物の `receiptSentence`、なかよしは本物の `RegularBook`。
// 「しぐさ」は**まだ無い機能の試算**: 庭にいる鳥のうち1羽が、まだ見ていないしぐさを1日1つ見せる(1種にK個)。
// 人の行動(毎朝8時に1回開く・植え替えの間隔)は**仮定**。
// 実行: `flutter test tool/sim_daily_worth_test.dart`
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/morning_card.dart' show morningChoices;
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/why_came.dart' show receiptSentence;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'),
      _j('season_offset'), _j('predators'));
  const runs = 100, days = 90;
  const gestures = [2, 3, 4, 6];
  const bands = [(1, 7), (8, 14), (15, 30), (31, 60), (61, 90)];
  for (final land in ['kyoto', 'charlotte']) {
    for (final swap in [0, 7]) {
      test('$land swap=$swap', () {
        final n = List.filled(bands.length, 0);
        final c = {
          for (final k in ['新種', '来訪', '初めての一文', '段・節目', '来訪なし', '前日と同じ顔ぶれ', '初めてが何も無い',
              for (final k in gestures) '初めてがある(しぐさ1種$k個を足す)'])
            k: List.filled(bands.length, 0),
        };
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final rng2 = Random(s + 9999);
          final g = Garden(data, biomeId: land)..settleFeeders();
          for (final p in morningChoices(g)) {
            if (g.planted.length >= g.maxPlants) break;
            g.plant(p);
          }
          g.catchUp(rng, at: DateTime(2027, 1, 4, 20));
          final said = <String>{};
          final shown = {for (final k in gestures) k: <String, int>{}};
          var prev = g.visiting.toSet();
          var fe = g.book.featherCount;
          for (var d = 1; d <= days; d++) {
            if (swap > 0 && d % swap == 0 && g.planted.isNotEmpty) {
              g.remove(g.planted.first);
              final all = data.plants.keys
                  .where((p) => '${data.plants[p]['biome']}'.contains(land) && !g.planted.contains(p))
                  .toList()
                ..shuffle(rng);
              if (all.isNotEmpty) g.plant(all.first);
            }
            g.catchUp(rng, at: DateTime(2027, 1, 4 + d, 8));
            final b = bands.indexWhere((x) => d >= x.$1 && d <= x.$2);
            n[b]++;
            final isNew = g.lastFirstTimers.isNotEmpty;
            var line = false;
            for (final a in g.lastArrivals) {
              final r = receiptSentence(g, a);
              if (r != null && said.add(r)) line = true;
            }
            final f = g.book.featherCount;
            final now = g.visiting.toSet();
            if (isNew) c['新種']![b]++;
            if (g.lastArrivals.isNotEmpty) c['来訪']![b]++;
            if (line) c['初めての一文']![b]++;
            if (f > fe) c['段・節目']![b]++;
            if (g.lastArrivals.isEmpty) c['来訪なし']![b]++;
            if (now.length == prev.length && now.containsAll(prev)) c['前日と同じ顔ぶれ']![b]++;
            if (!isNew && !line && f <= fe) c['初めてが何も無い']![b]++;
            for (final k in gestures) {
              final m = shown[k]!;
              final left = now.where((b) => (m[b] ?? 0) < k).toList();
              if (left.isNotEmpty) {
                final b = left[rng2.nextInt(left.length)];
                m[b] = (m[b] ?? 0) + 1;
              }
              if (left.isNotEmpty || isNew || line || f > fe) {
                c['初めてがある(しぐさ1種$k個を足す)']![b]++;
              }
            }
            fe = f;
            prev = now;
          }
        }
        final o = StringBuffer('\n$land / ${swap == 0 ? '植え替えない' : '$swap日ごとに1本植え替える'}\n');
        o.writeln('| 開いた日の割合 | ${bands.map((x) => '${x.$1}〜${x.$2}日').join(' | ')} |');
        for (final e in c.entries) {
          o.writeln('| ${e.key} | ${[for (var i = 0; i < bands.length; i++) '${(100 * e.value[i] / n[i]).round()}%'].join(' | ')} |');
        }
        // ignore: avoid_print
        print(o);
      }, timeout: const Timeout(Duration(minutes: 5)));
    }
  }
}
