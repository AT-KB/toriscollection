// 一時的なシミュレーション(issue #67 A: 植栽の5枠目)。
// 「5枠目をたね P 個で買える」とき、来訪・図鑑の数字がどう変わるか。来訪は本物の `core.evolveWhileAway`、
// たねは本物の `SeedPocket`。`max_plants` はこの試験の中だけ 4→5 に書き換える(本体のデータは触らない)。
// 人の行動は**仮定**(sim_seeds_test.dart と同じ。買えるときに5枠目を買う)。
// 実行: `flutter test tool/sim_slot5_test.dart`(結果は /tmp/sim_slot5.md)
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/morning_card.dart' show morningChoices;
import 'package:toris_app/garden/attachment.dart' show weekStartOf;
import 'package:toris_app/garden/garden_state.dart';

import 'sim_seeds_test.dart' show simCatchUp, q;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _data() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

class P {
  final String name;
  final bool Function(int, Random) opens;
  final bool alarm;
  const P(this.name, this.opens, {this.alarm = false});
}

void main() {
  final personas = [
    P('毎日開く', (d, r) => true),
    P('毎日開く+目覚まし', (d, r) => true, alarm: true),
    P('2日に1回', (d, r) => d % 2 == 0),
    P('週に1回', (d, r) => d % 7 == 0),
    P('気まぐれ(40%)', (d, r) => r.nextDouble() < 0.4),
  ];
  // 5枠目の値段。0 = 5枠目なし(基準・いまの庭)。
  const prices = [0, 6, 10, 15, 20];
  const runs = 200, days = 60;
  test('sim', () {
    final out = StringBuffer();
    out.writeln('| タイプ | 5枠目の値段 | 図鑑に載った種 30日(中央/下位10%) | 60日(中央/下位10%) | 60日の来訪の回数(中央) | 5枠目を買った人 14日/60日 | 買った日(中央) | 60日の残高(中央) | 払えず見送った回数/人 |');
    out.writeln('|---|---|---|---|---|---|---|---|---|');
    for (final p in personas) {
      for (final price in prices) {
        final d30 = <int>[], d60 = <int>[], arr = <int>[], bal = <int>[], buyDay = <int>[];
        var b14 = 0, b60 = 0, blocked = 0;
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final data = _data();
          final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
          g.plant(morningChoices(g).first);
          var t = DateTime(2027, 1, 4, 20);
          simCatchUp(g, t, rng);
          var lastWeek = '';
          var arrivals = 0;
          var bought = false;
          for (var d = 1; d <= days; d++) {
            t = DateTime(2027, 1, 4 + d, 8);
            if (p.opens(d, rng)) {
              simCatchUp(g, t, rng);
              arrivals += g.lastArrivals.length;
              if (p.alarm && rng.nextDouble() < 0.8) g.pocket.grantMorning(t);
              final wk = '${weekStartOf(t)}';
              if (wk != lastWeek && d > 7) {
                lastWeek = wk;
                g.pocket.grantLetter(weekStartOf(t));
              }
              if (price > 0 && !bought && g.pocket.balance >= price) {
                g.pocket.balance -= price;
                data.biomes['kyoto']['max_plants'] = 5;
                bought = true;
                buyDay.add(d);
                if (d <= 14) b14++;
                b60++;
              }
              if (g.planted.length >= g.maxPlants && d % 5 == 0) {
                g.remove(g.planted.first);
              }
              if (g.planted.length < g.maxPlants) {
                final c = morningChoices(g);
                if (c.isNotEmpty) {
                  g.plant(c.first);
                } else if (g.availablePlants.any((x) => !g.pocket.grown.contains(x))) {
                  blocked++;
                }
              }
            }
            if (d == 30) d30.add(g.discovered.length);
            if (d == 60) d60.add(g.discovered.length);
          }
          arr.add(arrivals);
          bal.add(g.pocket.balance);
        }
        String m(List<int> x) => '${q(x, 0.5).toStringAsFixed(0)}/${q(x, 0.1).toStringAsFixed(0)}';
        out.writeln('| ${p.name} | ${price == 0 ? "なし(基準)" : price} | ${m(d30)} | ${m(d60)} '
            '| ${q(arr, 0.5).toStringAsFixed(0)} | ${(b14 * 100 / runs).toStringAsFixed(0)}% / ${(b60 * 100 / runs).toStringAsFixed(0)}% '
            '| ${buyDay.isEmpty ? "-" : q(buyDay, 0.5).toStringAsFixed(0)} | ${q(bal, 0.5).toStringAsFixed(0)} | ${(blocked / runs).toStringAsFixed(1)} |');
      }
    }
    File('/tmp/sim_slot5.md').writeAsStringSync(out.toString());
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 30)));

  // 値段決め(issue #67 §4): 「5枠目(設計のみ)の値段 S」+「水場(実装)の値段 D」の両方を出口にしたとき、
  // 60日の残高と、払えず見送った回数・払えず困った人の割合。かざりは「たね D+3 以上あるとき」に買う(仮定)。
  test('sim sinks', () {
    final out = StringBuffer();
    out.writeln('| タイプ | 5枠目 | 水場 | 60日の残高(中央/上位10%) | 払えず見送った回数/人 | 見送った人の割合 | 5枠目を買った日 | 水場を買った日 |');
    out.writeln('|---|---|---|---|---|---|---|---|');
    const combos = [(0, 0), (0, 8), (10, 8), (10, 12), (15, 8)];
    for (final p in personas) {
      for (final (slotPrice, decorPrice) in combos) {
        final bal = <int>[], sb = <int>[], db = <int>[];
        var blockedTotal = 0, blockedPeople = 0;
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final data = _data();
          final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
          g.plant(morningChoices(g).first);
          var t = DateTime(2027, 1, 4, 20);
          simCatchUp(g, t, rng);
          var lastWeek = '';
          var slot = false, decor = false, blocked = 0;
          for (var d = 1; d <= days; d++) {
            t = DateTime(2027, 1, 4 + d, 8);
            if (!p.opens(d, rng)) continue;
            simCatchUp(g, t, rng);
            if (p.alarm && rng.nextDouble() < 0.8) g.pocket.grantMorning(t);
            final wk = '${weekStartOf(t)}';
            if (wk != lastWeek && d > 7) {
              lastWeek = wk;
              g.pocket.grantLetter(weekStartOf(t));
            }
            if (g.planted.length >= g.maxPlants && d % 5 == 0) g.remove(g.planted.first);
            if (g.planted.length < g.maxPlants) {
              final c = morningChoices(g);
              if (c.isNotEmpty) {
                g.plant(c.first);
              } else if (g.availablePlants.any((x) => !g.pocket.grown.contains(x))) {
                blocked++;
              }
            }
            // 出口: 余りがあるときだけ(植物を迎える分を3残す)。
            if (slotPrice > 0 && !slot && g.pocket.balance >= slotPrice + 3) {
              g.pocket.balance -= slotPrice;
              data.biomes['kyoto']['max_plants'] = 5;
              slot = true;
              sb.add(d);
            }
            if (decorPrice > 0 && !decor && g.pocket.balance >= decorPrice + 3) {
              g.pocket.balance -= decorPrice;
              decor = true;
              db.add(d);
            }
          }
          bal.add(g.pocket.balance);
          blockedTotal += blocked;
          if (blocked > 0) blockedPeople++;
        }
        String day(List<int> x) => x.isEmpty ? '-' : q(x, 0.5).toStringAsFixed(0);
        out.writeln('| ${p.name} | ${slotPrice == 0 ? "なし" : slotPrice} | ${decorPrice == 0 ? "なし" : decorPrice} '
            '| ${q(bal, 0.5).toStringAsFixed(0)}/${q(bal, 0.9).toStringAsFixed(0)} '
            '| ${(blockedTotal / runs).toStringAsFixed(1)} | ${(blockedPeople * 100 / runs).toStringAsFixed(0)}% '
            '| ${day(sb)} | ${day(db)} |');
      }
    }
    File('/tmp/sim_sinks.md').writeAsStringSync(out.toString());
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 30)));
}
