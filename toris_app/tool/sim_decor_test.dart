// 一時的なシミュレーション(issue #69)。かざり4+枠3(すべて買い切り・見た目だけ)の値段と入手側の絞り方。
// 来訪は本物の `core.evolveWhileAway`、たねは本物の `SeedPocket`。人の行動は**仮定**(実データではない)。
// 買う仮定: 「その物の値段+植物1本ぶん(3)の余りがあるときだけ、安い順に1日1つまで」(買ったせいで植えられない人を作らない)。
// `flutter test tool/sim_decor_test.dart` で回す。結果は /tmp/sim_decor.md。
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/morning_card.dart' show morningChoices;
import 'package:toris_app/garden/attachment.dart' show weekStartOf;
import 'package:toris_app/garden/garden_state.dart';

import 'sim_seeds_test.dart' show Persona, q, simCatchUp;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

class Inflow {
  final String name;
  final int morningPerWeek; // 朝露を渡せる週の上限(99 = 無制限、0 = 渡さない)
  final int letterGift; // 週の手紙のたね
  const Inflow(this.name, {this.morningPerWeek = 99, this.letterGift = 2});
}

class Prices {
  final String name;
  final List<int> costs; // 7つ(かざり4+枠3)
  const Prices(this.name, this.costs);
}

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  final personas = [
    Persona('毎日開く', (d, r) => true),
    Persona('毎日開く+目覚まし', (d, r) => true, alarm: true),
    Persona('2日に1回', (d, r) => d % 2 == 0),
    Persona('週に1回', (d, r) => d % 7 == 0),
    Persona('気まぐれ(40%)', (d, r) => r.nextDouble() < 0.4),
  ];
  const none = Prices('出口なし', []);
  const lo = Prices('安い(3〜6)', [3, 3, 4, 5, 4, 5, 6]);
  const cur = Prices('提案(4〜8)', [4, 5, 5, 6, 6, 8, 8]);
  const hi = Prices('高い(6〜12)', [6, 8, 8, 10, 9, 10, 12]);
  const a = Inflow('A 現行');
  const b = Inflow('B 朝露を週3回まで', morningPerWeek: 3);
  const c = Inflow('C 手紙 2→1', letterGift: 1);
  const d0 = Inflow('D 朝露なし(参考)', morningPerWeek: 0);
  final combos = [
    (a, none), (a, lo), (a, cur), (a, hi), (b, cur), (c, cur), (d0, cur),
  ];
  const runs = 100;
  const days = 60;
  test('sim', () {
    final out = StringBuffer();
    out.writeln('| タイプ | 入手 | 値段 | 60日の残高 中央/上位10% | 買えた数(7つ中) 30日/60日 | 最初に買った日(中央) | 全部そろった日(中央・そろわない人の割合) | 植物を払えず見送った回数/人 |');
    out.writeln('|---|---|---|---|---|---|---|---|');
    for (final p in personas) {
      for (final (inflow, prices) in combos) {
        final bal = <int>[], own30 = <int>[], own60 = <int>[], first = <int>[], full = <int>[];
        var blocked = 0, notFull = 0;
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
          g.plant(morningChoices(g).first);
          var t = DateTime(2027, 1, 4, 20);
          simCatchUp(g, t, rng);
          var lastLetterWeek = '';
          final morningWeeks = <String, int>{};
          final owned = <int>[];
          final order = List.generate(prices.costs.length, (i) => i)
            ..sort((x, y) => prices.costs[x].compareTo(prices.costs[y]));
          int? firstDay, fullDay;
          for (var d = 1; d <= days; d++) {
            t = DateTime(2027, 1, 4 + d, 8);
            if (p.opens(d, rng)) {
              simCatchUp(g, t, rng);
              if (p.alarm && rng.nextDouble() < 0.8) {
                final wk = '${weekStartOf(t)}';
                final n = morningWeeks[wk] ?? 0;
                if (n < inflow.morningPerWeek && g.pocket.grantMorning(t)) {
                  morningWeeks[wk] = n + 1;
                }
              }
              final wk = '${weekStartOf(t)}';
              if (wk != lastLetterWeek && d > 7) {
                lastLetterWeek = wk;
                if (g.pocket.grantLetter(weekStartOf(t))) {
                  g.pocket.balance -= 2 - inflow.letterGift;
                }
              }
              if (g.planted.length >= g.maxPlants && d % 5 == 0) {
                g.remove(g.planted.first);
              }
              if (g.planted.length < g.maxPlants) {
                final ch = morningChoices(g);
                if (ch.isNotEmpty) {
                  g.plant(ch.first);
                } else if (g.availablePlants.any((x) => !g.pocket.grown.contains(x))) {
                  blocked++;
                }
              }
              // 出口: 余り(値段+3)があるときだけ、安い順に1つ。
              for (final i in order) {
                if (owned.contains(i)) continue;
                if (g.pocket.balance >= prices.costs[i] + 3) {
                  g.pocket.balance -= prices.costs[i];
                  owned.add(i);
                  firstDay ??= d;
                  if (owned.length == prices.costs.length) fullDay = d;
                }
                break;
              }
            }
            if (d == 30) own30.add(owned.length);
          }
          bal.add(g.pocket.balance);
          own60.add(owned.length);
          if (firstDay != null) first.add(firstDay);
          if (fullDay != null) {
            full.add(fullDay);
          } else if (prices.costs.isNotEmpty) {
            notFull++;
          }
        }
        String m(List<int> xs) => xs.isEmpty ? '-' : q(xs, .5).toStringAsFixed(0);
        out.writeln('| ${p.name} | ${inflow.name} | ${prices.name} '
            '| ${m(bal)} / ${q(bal, .9).toStringAsFixed(0)} '
            '| ${m(own30)} / ${m(own60)} | ${m(first)} '
            '| ${m(full)}(${(notFull * 100 / runs).toStringAsFixed(0)}%) '
            '| ${(blocked / runs).toStringAsFixed(1)} |');
      }
    }
    File('/tmp/sim_decor.md').writeAsStringSync(out.toString());
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 30)));
}
