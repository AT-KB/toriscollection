// 一時的なシミュレーション(issue #74 常連さんのなかよし閾値)。来訪は本物の `Garden.catchUp`(本物の core)、台帳は本物の `RegularBook`。
// 人の行動(開く日・そばに来てもらう儀式)は**仮定**。実行: `flutter test tool/sim_bond_test.dart`(結果は /tmp/sim_bond.md)
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/morning_card.dart' show morningChoices;
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/regulars.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

double med(List<num> xs) {
  if (xs.isEmpty) return double.nan;
  final s = [...xs]..sort();
  return s[s.length ~/ 2].toDouble();
}

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'),
      _j('season_offset'), _j('predators'));
  test('ledger: 毎日会う種 / 週3回の種(理想化。台帳だけ)', () {
    final out = StringBuffer('## A. 台帳だけの理想化(その種に、開いた日は必ず会える)\n\n');
    out.writeln('| 会い方 | 1日の点 | 段1(3) | 段2(10) | 段3(25) | 段4(50) | 段5(100) |');
    out.writeln('|---|---|---|---|---|---|---|');
    for (final c in [
      ('毎日会う・そばには来ない', 2, 1),
      ('毎日会う・毎日そばに来る', 3, 1),
      ('毎日会う・1日に2回来て・そばにも来る(上限4)', 4, 1),
      ('週3回会う・そばには来ない', 2, 7 ~/ 3),
      ('週3回会う・毎回そばに来る', 3, 7 ~/ 3),
      ('週1回会う', 2, 7),
    ]) {
      final b = RegularBook();
      final reach = <int>[];
      var day = 0;
      final t0 = DateTime(2027, 1, 1);
      // 週3回 = 月・水・金 (0,2,4) の繰り返し。毎日 = 毎日。週1 = 7日おき。
      while (reach.length < 5 && day < 3000) {
        final dt = t0.add(Duration(days: day));
        final k = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        final meets = c.$3 == 1 ? true : (c.$3 == 7 ? day % 7 == 0 : const [0, 2, 4].contains(day % 7));
        if (meets) {
          b.noteDay('x', k);
          if (c.$2 >= 3) b.noteClose('x', k);
          if (c.$2 >= 4) b.noteRepeat('x', k);
          while (reach.length < b.tierOf('x')) {
            reach.add(day + 1);
          }
        }
        day++;
      }
      out.writeln('| ${c.$1} | ${c.$2} | ${reach.map((d) => '$d日目').join(' | ')} |');
    }

    // B. 本物の来訪の式。
    out.writeln('\n## B. 本物の来訪(`Garden.catchUp`)。京都・植物4本・200人ぶんの乱数の中央値\n');
    out.writeln('| 開き方 | そばに来てもらう? | 庭守りpt 30日/90日/180日/365日 | 称号1(50)/2(150)/3(400)/4(1000)/5(2500)/6(4000) に着く日(中央値) | 会った種の数 90日 | 最多の種: 段1/2/3/4/5 に着く日(中央値) | 365日で段3以上になった種(中央値) | 羽根(365日) |');
    out.writeln('|---|---|---|---|---|---|---|---|');
    final personas = <(String, bool Function(int))>[
      ('毎日', (d) => true),
      ('週3回(月水金)', (d) => const [0, 2, 4].contains(d % 7)),
      ('週1回', (d) => d % 7 == 0),
    ];
    const runs = 30, days = 900; // issue #112: 6段目(4000)まで見るため 365 → 900
    for (final close in [false, true]) {
      for (final p in personas) {
        final kp = {30: <int>[], 90: <int>[], 180: <int>[], 365: <int>[]};
        final keeperDay = List.generate(6, (_) => <int>[]);
        final met90 = <int>[], tier3 = <int>[], feathers = <int>[];
        final topDay = List.generate(5, (_) => <int>[]);
        for (var s = 0; s < runs; s++) {
          final rng = Random(s);
          final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
          for (final pl in morningChoices(g)) {
            if (g.planted.length >= g.maxPlants) break;
            g.plant(pl);
          }
          var t = DateTime(2027, 1, 4, 20);
          g.catchUp(rng, at: t);
          final reached = <String, List<int>>{};
          var kt = 0;
          var lastPts = 0;
          var lastMet = 0;
          for (var d = 1; d <= days; d++) {
            t = DateTime(2027, 1, 4 + d, 8);
            if (!p.$2(d - 1)) {
              // 開かなかった日: 直前までの値をそのまま(減らない)。
              if (kp.containsKey(d)) kp[d]!.add(lastPts);
              if (d == 90) met90.add(lastMet);
              continue;
            }
            g.catchUp(rng, at: t);
            if (close) {
              for (final b in g.visiting.toList()) {
                g.noteClose(b, at: t);
              }
            }
            for (final e in g.book.regs.entries) {
              final r = reached.putIfAbsent(e.key, () => []);
              while (r.length < e.value.tier) {
                r.add(d);
              }
            }
            final pts = g.book.keeperPoints(g.openDays);
            while (kt < 6 && keeperTierOf(pts) > kt) {
              keeperDay[kt].add(d);
              kt++;
            }
            lastPts = pts;
            lastMet = g.book.regs.length;
            if (kp.containsKey(d)) kp[d]!.add(pts);
            if (d == 90) met90.add(g.book.regs.length);
          }
          tier3.add(g.book.regs.values.where((r) => r.tier >= 3).length);
          feathers.add(g.book.featherCount);
          // 最多の種
          if (g.book.regs.isNotEmpty) {
            final top = g.book.regs.entries.reduce((a, b) => a.value.points >= b.value.points ? a : b).key;
            final r = reached[top] ?? [];
            for (var i = 0; i < 5; i++) {
              if (r.length > i) topDay[i].add(r[i]);
            }
          }
        }
        String m(List<int> xs) => xs.isEmpty ? '—' : '${med(xs).toStringAsFixed(0)}日(${xs.length}/$runs人)';
        out.writeln('| ${p.$1} | ${close ? 'はい(毎回、庭の鳥全員)' : 'いいえ'} | '
            '${kp[30]!.isEmpty ? '' : med(kp[30]!).toStringAsFixed(0)} / ${med(kp[90]!).toStringAsFixed(0)} / ${med(kp[180]!).toStringAsFixed(0)} / ${med(kp[365]!).toStringAsFixed(0)} | '
            '${[for (final x in keeperDay) m(x)].join(' / ')} | ${med(met90).toStringAsFixed(0)} | '
            '${[for (final x in topDay) m(x)].join(' / ')} | ${med(tier3).toStringAsFixed(0)} | ${med(feathers).toStringAsFixed(0)} |');
      }
    }
    File('/tmp/sim_bond.md').writeAsStringSync(out.toString());
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 20)));
}
