/// 近づくと逃げる・じっとしていると寄ってくる(企画部の案B、2026-12-03)— **決まり**の試験。
///
/// 案: `docs/team/proposals/2026-12-03_近づくと逃げる_寄ってくる_案.md` §9(受け入れ K1〜K14)。
/// ここは純粋な決まり(`approach.dart`)を、固定の乱数と「絵が見えていた時間」で回す。
/// 画面の上での見え方(跳ぶ・光る・羽・電池)は `approach_scene_test.dart`、
/// 庭の画面の配線(記録・保存・耳を澄ます)は `approach_page_test.dart`。
///
/// 誤差の幅は**先に決めておく**(K6): 見込みの比べ方は「相対で ±5%」。
/// 1つの見込みあたり 5000回以上起こしてから比べる(ばらつきの目安 1.4% の約3.5倍)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/approach.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_core/toris_core.dart' as core;

/// 引いた回数を数える乱数(止めている間に1回も引かないことを見る)。
class _Counting implements Random {
  _Counting(int seed) : _r = Random(seed);
  final Random _r;
  int draws = 0;

  @override
  double nextDouble() {
    draws++;
    return _r.nextDouble();
  }

  @override
  int nextInt(int max) {
    draws++;
    return _r.nextInt(max);
  }

  @override
  bool nextBool() {
    draws++;
    return _r.nextBool();
  }
}

/// 決めた値を順に返す乱数(尽きたら [rest])。
class _Script implements Random {
  _Script(this.values, {this.rest = 0.5});
  final List<double> values;
  final double rest;
  int _i = 0;

  @override
  double nextDouble() => _i < values.length ? values[_i++] : rest;

  @override
  int nextInt(int max) => min(max - 1, (nextDouble() * max).floor());

  @override
  bool nextBool() => nextDouble() < 0.5;
}

ApproachModel _model(Random r, Map<String, String> usual, Map<String, double> w) =>
    ApproachModel(r)..sync(usual, w);

/// [m] で、[id] の鳥が段を移るまで、0.5秒おきにつつく(窓の中で n が増える)。移ったら true。
bool _pokeUntilMoved(ApproachModel m, String id, {int max = 200}) {
  final before = m.tierOf(id);
  for (var i = 0; i < max; i++) {
    m.advanceTo(m.visibleSeconds + 0.5);
    final t = m.touch(poked: id);
    if (t.pokedMoved || m.tierOf(id) != before) return true;
  }
  return false;
}

void main() {
  // ── 数と純粋な関数(案 §3・§7。K4)──────────────────────────
  group('数(案 §7)', () {
    test('臆病さ w\' = wariness × (1 − 0.5 × 慣れ)。会いきると半分。0 にはしない。値が無ければ 0.5', () {
      expect(effectiveWariness(0.4, 0), closeTo(0.4, 1e-12));
      expect(effectiveWariness(0.4, 3), closeTo(0.30, 1e-12), reason: 'メジロ・会った3回');
      expect(effectiveWariness(0.2, 7), closeTo(0.10, 1e-12), reason: 'スズメ・会った7回');
      expect(effectiveWariness(0.7, 0), closeTo(0.70, 1e-12), reason: 'カワセミ・はじめて');
      expect(effectiveWariness(null, 0), kDefaultWariness);
      for (var m = 0; m < 30; m++) {
        expect(effectiveWariness(0.8, m), greaterThan(0), reason: 'なじみでも野生の鳥');
        expect(effectiveWariness(0.8, m + 1), lessThanOrEqualTo(effectiveWariness(0.8, m)),
            reason: '会うほど臆病さは下がる(上がらない)');
      }
      // 慣れは pacing.dart の tameness そのもの(新しい指標は作らない)。
      for (var m = 0; m < 10; m++) {
        expect(effectiveWariness(1.0, m), closeTo(1 - 0.5 * core.tameness(m), 1e-12));
      }
    });

    test('K4: 1回目は下がる確率0。2回目からは臆病なほど大きく、会うほど小さく、0.9 を超えない', () {
      for (var w = 0.0; w <= 1.0; w += 0.05) {
        expect(retreatChance(w, 0), 0);
        expect(retreatChance(w, 1), 0, reason: '1回目では決して下がらない(今の D5 のまま跳ぶだけ)');
        for (var n = 2; n < 12; n++) {
          final p = retreatChance(w, n);
          expect(p, closeTo(min(0.9, 0.6 * w * (n - 1)), 1e-12));
          expect(p, lessThanOrEqualTo(0.9));
          expect(retreatChance(w + 0.05, n), greaterThanOrEqualTo(p), reason: '臆病なほど下がりやすい');
          expect(retreatChance(w, n + 1), greaterThanOrEqualTo(p), reason: '続けるほど下がりやすい');
        }
      }
      // 会うほど小さい(w' が下がるため)。
      for (var m = 0; m < 8; m++) {
        expect(retreatChance(effectiveWariness(0.7, m + 1), 3),
            lessThanOrEqualTo(retreatChance(effectiveWariness(0.7, m), 3)));
      }
    });

    test('案 §3 の表どおり(2回目で下がる・3回目までに下がる・1段戻るまで)', () {
      double by3(double w) => 1 - (1 - retreatChance(w, 2)) * (1 - retreatChance(w, 3));
      final table = <double, (double, double, double)>{
        // wariness: (2回目, 3回目まで, 戻るまでの秒・ゆらぎ抜き)
        0.20: (0.12, 0.33, 10.0), // スズメ
        0.30: (0.18, 0.48, 12.0), // シジュウカラ
        0.40: (0.24, 0.60, 14.0), // メジロ
        0.50: (0.30, 0.72, 16.0), // エナガ・値の無い3種
        0.70: (0.42, 0.91, 20.0), // カワセミ・ウグイス・ハシブトガラス
        0.80: (0.48, 0.95, 22.0), // エボシクマゲラ
      };
      table.forEach((w, row) {
        expect(retreatChance(w, 2), closeTo(row.$1, 0.005), reason: 'w=$w 2回目');
        expect(by3(w), closeTo(row.$2, 0.006), reason: 'w=$w 3回目まで');
        expect(returnSeconds(w, 0), closeTo(row.$3, 1e-9), reason: 'w=$w 戻るまで');
        expect(returnSeconds(w, 1), closeTo(row.$3 + 3, 1e-9), reason: 'ゆらぎは +0〜3秒');
      });
      // 会いきったスズメ(0.10)は、3回目までに17%しか下がらない(懐いている)。
      expect(by3(effectiveWariness(0.2, 6)), closeTo(0.17, 0.005));
    });

    test('寄る見込み = 0.04 × (1 − 0.8 × w\')。臆病な鳥ほどめったに寄らない(案 §4 の例)', () {
      expect(approachRate(0.30), closeTo(0.0304, 1e-12), reason: 'メジロ(中)');
      expect(approachRate(0.70), closeTo(0.0176, 1e-12), reason: 'カワセミ(奥)');
      expect(1 / approachRate(0.10), closeTo(27.2, 0.1), reason: 'スズメ 平均27秒に1回ほど');
      // 1羽だけのとき、静けさ6秒のあとの平均(案 §4): スズメ30・シジュウカラ33・メジロ37・エナガ42・カワセミ57・エボシクマゲラ69秒。
      final means = <double, int>{0.20: 30, 0.30: 33, 0.40: 37, 0.50: 42, 0.70: 57, 0.80: 69};
      means.forEach((w, s) => expect(1 / approachRate(w), closeTo(s, 0.6), reason: 'w=$w'));
      expect(stayAfterApproach(0), kStayMinSeconds);
      expect(stayAfterApproach(1), kStayMaxSeconds);
      expect((kStayMinSeconds, kStayMaxSeconds), (60.0, 120.0));
    });

    test('段の名前と番号', () {
      expect([for (final t in ['b1', 'b2', 'b3']) tierIndex(t)], [1, 2, 3]);
      expect([for (final i in [1, 2, 3]) tierName(i)], ['b1', 'b2', 'b3']);
    });
  });

  // ── つつく(K4)──────────────────────────────────────────────
  group('つつく', () {
    test('K4: 1回目では、どんな乱数でも下がらない。2回目(10秒の窓の中)で下がりうる', () {
      for (final usual in ['b1', 'b2']) {
        final m = _model(_Script([], rest: 0.0), {'a': usual}, {'a': 0.9});
        final first = m.touch(poked: 'a');
        expect(first.pokedMoved, isFalse);
        expect(m.tierOf('a'), usual, reason: '1回目は跳ぶだけ');
        m.advanceTo(m.visibleSeconds + 3);
        final second = m.touch(poked: 'a');
        expect(second.pokedMoved, isTrue, reason: '2回目は 0.6 × 0.9 = 54% で下がる(乱数0)');
        expect(m.tierOf('a'), usual == 'b1' ? 'b2' : 'b3');
        expect(m.pokesOf('a'), 0, reason: '下がったら n は0に戻る');
      }
    });

    test('K4: 10秒の窓の外のつつきは数えない(10秒に1回より少なく触る人は、一度も下がらない)', () {
      final m = _model(_Script([], rest: 0.0), {'a': 'b1'}, {'a': 1.0});
      for (var i = 0; i < 50; i++) {
        final t = m.touch(poked: 'a');
        expect(t.pokedMoved, isFalse, reason: '$i 回目');
        expect(m.pokesOf('a'), 1);
        m.advanceTo(m.visibleSeconds + 10.0);
      }
      expect(m.tierOf('a'), 'b1');
    });

    test('K4: 奥(b3)の鳥は、何度つついても下がらない(跳ぶだけ)', () {
      final m = _model(_Script([], rest: 0.0), {'a': 'b3'}, {'a': 1.0});
      for (var i = 0; i < 40; i++) {
        expect(m.touch(poked: 'a').pokedMoved, isFalse);
        m.advanceTo(m.visibleSeconds + 0.2);
      }
      expect(m.tierOf('a'), 'b3');
    });

    test('K4: 下がる割合は確率どおり(2回目、固定の乱数で多数回)', () {
      for (final w in [0.1, 0.4, 0.8]) {
        final r = Random(40 + (w * 10).round());
        var moved = 0;
        const n = 20000;
        for (var i = 0; i < n; i++) {
          final m = _model(r, {'a': 'b1'}, {'a': w});
          m.touch(poked: 'a');
          m.advanceTo(1);
          if (m.touch(poked: 'a').pokedMoved) moved++;
        }
        expect(moved / n, closeTo(retreatChance(w, 2), retreatChance(w, 2) * 0.05 + 0.003),
            reason: 'w=$w');
      }
    });

    test('羽は下がった4回に1回(1〜2枚)。下がらなければ羽は無い', () {
      final r = Random(7);
      var retreats = 0, withFeathers = 0;
      final counts = <int>{};
      for (var i = 0; i < 40000; i++) {
        final m = _model(r, {'a': 'b1'}, {'a': 0.9});
        m.touch(poked: 'a');
        m.advanceTo(1);
        final t = m.touch(poked: 'a');
        final ev = t.events.where((e) => e.kind == ApproachKind.retreat).toList();
        if (!t.pokedMoved) {
          expect(ev, isEmpty);
          continue;
        }
        retreats++;
        expect(ev, hasLength(1));
        if (ev.single.feathers > 0) withFeathers++;
        counts.add(ev.single.feathers);
      }
      expect(withFeathers / retreats, closeTo(kFeatherChance, 0.02));
      expect(counts, {0, 1, 2});
    });
  });

  // ── 戻る(K5)────────────────────────────────────────────────
  test('K5: 下がった鳥は、触らずに見ているだけで、1段あたり 6 + 20 × w\' + 3 秒以内に、ふだんの段へ戻る', () {
    final r = Random(5);
    for (final w in [0.05, 0.3, 0.6, 0.9]) {
      for (var trial = 0; trial < 200; trial++) {
        final m = _model(r, {'a': 'b1'}, {'a': w});
        // 2段下がるまでつつく(b1 → b2 → b3)。
        expect(_pokeUntilMoved(m, 'a'), isTrue);
        m.advanceTo(m.visibleSeconds + 0.5);
        expect(_pokeUntilMoved(m, 'a'), isTrue);
        expect(m.tierOf('a'), 'b3');
        var last = m.visibleSeconds; // 最後に触った時刻
        final limit = 6 + 20 * w + 3;
        final backs = <double>[];
        // 1秒ずつ見ていく(触らない)。
        for (var s = 0; s < 200 && m.tierOf('a') != 'b1'; s++) {
          for (final e in m.advanceTo(m.visibleSeconds + 1)) {
            if (e.kind == ApproachKind.back) backs.add(e.at);
          }
        }
        expect(m.tierOf('a'), 'b1', reason: 'w=$w 戻りきらない');
        expect(backs, hasLength(2));
        for (final t in backs) {
          expect(t - last, lessThanOrEqualTo(limit + 1e-9), reason: 'w=$w 1段 ${t - last}秒');
          expect(t - last, greaterThanOrEqualTo(6 + 20 * w - 1e-9), reason: 'w=$w 早すぎる');
          last = t;
        }
      }
    }
  });

  test('K5: 触ると、戻るまでの静けさは0から数え直す(下がっている間に触り続ければ戻らない)', () {
    final m = _model(Random(3), {'a': 'b1', 'b': 'b3'}, {'a': 0.5, 'b': 0.5});
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    expect(m.tierOf('a'), 'b2');
    // 5秒ごとに絵に触る(鳥のいないところ)。戻るには最低 6 + 10 = 16秒の静けさが要る。
    for (var i = 0; i < 40; i++) {
      final ev = m.advanceTo(m.visibleSeconds + 5);
      expect(ev.where((e) => e.kind == ApproachKind.back), isEmpty);
      m.touch();
    }
    expect(m.tierOf('a'), 'b2');
  });

  // ── 寄る・光る(K6)──────────────────────────────────────────
  group('寄る・光る(K6)', () {
    /// 1羽だけ(ふだんの段 [usual])を、触らずに長く見る。寄った回数と、寄れた時間の合計。
    ({int n, double exposure}) watchOne(double w, String usual, int seed, int want) {
      final m = _model(Random(seed), {'x': usual}, {'x': w});
      var n = 0;
      var exposure = 0.0;
      var openFrom = kQuietBeforeApproach; // 開いて6秒は寄らない
      while (n < want) {
        for (final e in m.advanceTo(m.visibleSeconds + 500)) {
          if (e.kind == ApproachKind.comeCloser) {
            exposure += e.at - openFrom;
            n++;
          } else if (e.kind == ApproachKind.settle) {
            openFrom = e.at; // ふだんの段に戻ったら、また寄れる(静けさはもう6秒を超えている)
          }
        }
      }
      return (n: n, exposure: exposure);
    }

    test('触らずに見ていると、寄る回数が1秒あたり 0.04 × (1 − 0.8 × w\') に合う(相対 ±5%)', () {
      for (final (i, w) in [0.1, 0.3, 0.5, 0.7, 0.9].indexed) {
        for (final usual in ['b2', 'b3']) {
          final r = watchOne(w, usual, 100 + i, 5000);
          final rate = r.n / r.exposure;
          expect(rate, closeTo(approachRate(w), approachRate(w) * 0.05),
              reason: 'w=$w $usual: ${rate.toStringAsFixed(5)} / 秒');
        }
      }
    });

    test('案 §4 の例: メジロ(中・0.30)とカワセミ(奥・0.70)。開いて30秒までに寄るのは約68%、先に寄るのはメジロ約63%', () {
      final r = Random(2024);
      var by30 = 0, mejiroFirst = 0;
      const n = 20000;
      for (var i = 0; i < n; i++) {
        final m = _model(r, {'mejiro': 'b2', 'kawasemi': 'b3'}, {'mejiro': 0.30, 'kawasemi': 0.70});
        final ev = m.advanceTo(400).where((e) => e.kind == ApproachKind.comeCloser).toList();
        expect(ev, isNotEmpty);
        if (ev.first.at <= 30) by30++;
        if (ev.first.bird == 'mejiro') mejiroFirst++;
        // 開いて6秒は何も起きない。
        expect(ev.first.at, greaterThan(kQuietBeforeApproach));
      }
      expect(by30 / n, closeTo(0.684, 0.02));
      expect(mejiroFirst / n, closeTo(0.633, 0.02));
    });

    test('絵に触れてから6秒は寄らない・光らない(触る間隔をいろいろに)', () {
      final r = Random(66);
      for (var trial = 0; trial < 300; trial++) {
        final m = _model(r, {'a': 'b3', 'b': 'b2', 'c': 'b1'}, {'a': 0.2, 'b': 0.3, 'c': 0.1});
        var lastTouch = 0.0;
        for (var k = 0; k < 40; k++) {
          for (final e in m.advanceTo(m.visibleSeconds + r.nextDouble() * 15)) {
            if (e.kind == ApproachKind.comeCloser || e.kind == ApproachKind.glow) {
              expect(e.at - lastTouch, greaterThan(kQuietBeforeApproach - 1e-9), reason: '$e');
            }
          }
          if (r.nextDouble() < 0.6) {
            m.touch(poked: r.nextBool() ? null : 'c');
            lastTouch = m.visibleSeconds;
          }
        }
      }
    });

    test('ふだんの段が手前の鳥は寄らない(光るだけ)。光るのは前の光から20秒あけて', () {
      final m = _model(Random(9), {'a': 'b1', 'b': 'b1', 'c': 'b1', 'd': 'b1'},
          {'a': 0.1, 'b': 0.2, 'c': 0.3, 'd': 0.05});
      final glows = <double>[];
      for (final e in m.advanceTo(20000)) {
        expect(e.kind, ApproachKind.glow, reason: '手前の鳥は段を移らない: $e');
        glows.add(e.at);
      }
      expect(glows.length, greaterThan(400));
      expect(glows.first, greaterThan(kQuietBeforeApproach));
      for (var i = 1; i < glows.length; i++) {
        expect(glows[i] - glows[i - 1], greaterThanOrEqualTo(kGlowGapSeconds - 1e-9));
      }
      for (final id in ['a', 'b', 'c', 'd']) {
        expect(m.tierOf(id), 'b1');
      }
    });

    test('寄ってきた鳥の光のあと20秒は、なじみの鳥は光らない。寄るのは同時に1羽まで(K3)', () {
      final r = Random(31);
      for (var trial = 0; trial < 200; trial++) {
        final m = _model(r, {'s': 'b1', 'm': 'b2', 'k': 'b3', 'h': 'b3'},
            {'s': 0.1, 'm': 0.3, 'k': 0.7, 'h': 0.35});
        double? lastLight;
        for (final e in m.advanceTo(3000)) {
          if (e.kind == ApproachKind.glow) {
            expect(e.at - (lastLight ?? -1e9), greaterThanOrEqualTo(kGlowGapSeconds - 1e-9));
          }
          if (e.kind == ApproachKind.glow || e.kind == ApproachKind.comeCloser) lastLight = e.at;
          final closer = [
            for (final id in m.birds)
              if (tierIndex(m.tierOf(id)!) < tierIndex(m.usualOf(id)!)) id
          ];
          expect(closer.length, lessThanOrEqualTo(1));
        }
      }
    });

    test('いつもより近い鳥は60〜120秒そばにいて、ふだんの段へ戻る。触れると確率 w\' で戻る', () {
      final r = Random(77);
      for (var i = 0; i < 300; i++) {
        final m = _model(r, {'a': 'b3'}, {'a': 0.4});
        final ev = m.advanceTo(5000);
        final c = ev.firstWhere((e) => e.kind == ApproachKind.comeCloser);
        final s = ev.firstWhere((e) => e.kind == ApproachKind.settle && e.at > c.at);
        expect(s.at - c.at, inInclusiveRange(60 - 1e-9, 120 + 1e-9));
      }
      for (final w in [0.2, 0.7]) {
        var back = 0;
        const n = 20000;
        for (var i = 0; i < n; i++) {
          final m = _model(r, {'a': 'b2'}, {'a': w});
          m.advanceTo(10);
          while (m.closerBird == null) {
            m.advanceTo(m.visibleSeconds + 30);
          }
          final t = m.touch();
          if (t.events.any((e) => e.kind == ApproachKind.settle)) back++;
        }
        expect(back / n, closeTo(w, 0.02), reason: 'w=$w');
      }
    });
  });

  // ── 段の範囲(K2・K3)と、元に戻す(K13)────────────────────────
  test('K2・K3: 何をしても、いまの段は奥〜ふだんの1段手前。いつもより手前の鳥は同時に1羽まで。誰も帰らない', () {
    final r = Random(2);
    const ids = ['a', 'b', 'c', 'd'];
    for (var seq = 0; seq < 2000; seq++) {
      final usual = {for (final id in ids) id: ['b1', 'b2', 'b3'][r.nextInt(3)]};
      final w = {for (final id in ids) id: r.nextDouble()};
      final m = _model(r, usual, w);
      for (var op = 0; op < 30; op++) {
        final x = r.nextDouble();
        if (x < 0.4) {
          m.touch(poked: ids[r.nextInt(4)]);
        } else if (x < 0.5) {
          m.touch();
        } else {
          m.advanceTo(m.visibleSeconds + r.nextDouble() * 40);
        }
        var closer = 0;
        for (final id in ids) {
          final now = tierIndex(m.tierOf(id)!);
          final u = tierIndex(usual[id]!);
          expect(['b1', 'b2', 'b3'], contains(m.tierOf(id)));
          expect(now, greaterThanOrEqualTo(max(1, u - 1)), reason: '$id いつもより2段以上手前');
          if (now < u) closer++;
        }
        expect(closer, lessThanOrEqualTo(1));
        expect(m.birds, ids, reason: '庭から帰った鳥がいる');
      }
    }
  });

  test('K13: 顔ぶれ・ふだんの段・土地が変わったら元に戻す(全員ふだんの段・数えていたものは0)。同じなら何もしない', () {
    final m = _model(Random(13), {'a': 'b1', 'b': 'b3'}, {'a': 0.6, 'b': 0.5});
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    m.advanceTo(m.visibleSeconds + 2);
    m.touch(poked: 'b');
    expect(m.countersClear, isFalse);
    final e0 = m.epoch;
    expect(m.sync({'a': 'b1', 'b': 'b3'}, {'a': 0.6, 'b': 0.5}), isFalse, reason: '同じなら戻さない');
    expect(m.epoch, e0);
    expect(m.tierOf('a'), 'b2');
    // ふだんの段が変わった(会った回数が増えた等)。
    expect(m.sync({'a': 'b1', 'b': 'b2'}, {'a': 0.6, 'b': 0.5}), isTrue);
    expect(m.epoch, e0 + 1);
    expect(m.countersClear, isTrue);
    expect(m.quiet, 0);
    expect((m.tierOf('a'), m.tierOf('b')), ('b1', 'b2'));
    // 来ている鳥が変わった。
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    expect(m.sync({'a': 'b1', 'c': 'b3'}, {'a': 0.6, 'c': 0.5}), isTrue);
    expect(m.countersClear, isTrue);
    expect(m.birds, ['a', 'c']);
    // 土地を変えた(顔ぶれ・段が同じでも)。
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    expect(m.sync({'a': 'b1', 'c': 'b3'}, {'a': 0.6, 'c': 0.5}, land: 'charlotte'), isTrue);
    expect(m.countersClear, isTrue);
    expect(m.tierOf('a'), 'b1');
    // 耳を澄ますを終えた(止めたのを解いた)。
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    m.setPaused(true);
    m.setPaused(false);
    expect(m.countersClear, isTrue);
    expect(m.tierOf('a'), 'b1');
  });

  test('K13: 元に戻すと、10秒の窓も0から(戻す直前に1回つついた鳥も、戻したあとの1回目では下がらない)', () {
    // 前面に戻った・耳を澄ますを終えた、は鳥を作り直さずに元に戻す(sync とちがう道)。
    // 乱数は全部0(引けば必ず下がる)。窓が残っていると、戻したあとの1回目で下がってしまう。
    for (final how in ['reset', 'pause']) {
      final m = _model(_Script([], rest: 0.0), {'a': 'b1'}, {'a': 1.0});
      expect(m.touch(poked: 'a').pokedMoved, isFalse, reason: '1回目は下がらない');
      expect(m.pokesOf('a'), 1);
      if (how == 'reset') {
        m.reset();
      } else {
        m.setPaused(true);
        m.setPaused(false);
      }
      expect(m.pokesOf('a'), 0, reason: '$how: 窓が0に戻っていない');
      expect(m.countersClear, isTrue, reason: how);
      m.advanceTo(m.visibleSeconds + 1);
      expect(m.touch(poked: 'a').pokedMoved, isFalse,
          reason: '$how: 戻したあとの1回目なのに下がった(窓が残っている)');
      expect(m.tierOf('a'), 'b1');
    }
  });

  // ── 止めている間(K12)───────────────────────────────────────
  test('K12: 止めている間(耳を澄ましている・案内の途中)は、触っても何も変わらず、乱数も1回も引かない', () {
    final r = _Counting(12);
    final m = _model(r, {'a': 'b1', 'b': 'b3'}, {'a': 0.9, 'b': 0.9});
    expect(_pokeUntilMoved(m, 'a'), isTrue);
    final tierA = m.tierOf('a');
    m.setPaused(true);
    final draws = r.draws;
    final epoch = m.epoch;
    for (var i = 0; i < 500; i++) {
      final t = m.touch(poked: i.isEven ? 'a' : 'b');
      expect(t.pokedMoved, isFalse);
      expect(t.events, isEmpty);
      m.touch();
      expect(m.advanceTo(m.visibleSeconds + 3), isEmpty, reason: '止めている間は何も起きない');
    }
    expect(r.draws, draws, reason: '止めている間に乱数を引いた(儀式の動きが触った回で変わりうる)');
    expect(m.epoch, epoch);
    expect(m.nextEventAt, isNull, reason: '止めている間は予定が無い(タイマーも要らない)');
    expect(m.tierOf('a'), isNull, reason: '止めている間は、呼ぶ側の段(儀式の枝)をそのまま使う');
    expect(tierA, 'b2');
  });

  // ── 記録は動かない(K1)──────────────────────────────────────
  test('K1: 固定の乱数で「つつく・絵に触れる・待つ・見えなくなる」を1万通り回しても、記録も保存も1ビットも変わらない', () async {
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic> j(String n) =>
        (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();
    final g = Garden(GardenData(j('birds'), j('plants'), j('insects'), j('biomes'),
        j('season_offset'), j('predators')));
    g.plant('sakura');
    g.plant('camellia');
    g.visiting.addAll(['mejiro', 'hiyodori', 'suzume', 'kawasemi']);
    g.observed.addAll({'mejiro': 3, 'suzume': 7, 'hiyodori': 1});
    g.discovered.addAll(g.visiting);
    g.birdDays.addAll({'mejiro': 4, 'suzume': 9});
    g.ritualDoneFor = {'mejiro'};
    g.lastSeenAt = DateTime.utc(2026, 12, 3, 9);
    await g.save();
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> dump() => {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final before = (
      state: core.encodeCurrentState(g.toState(), now: DateTime.utc(2026)),
      observed: Map.of(g.observed),
      birdDays: Map.of(g.birdDays),
      discovered: Set.of(g.discovered),
      visiting: List.of(g.visiting),
      done: Set.of(g.ritualDoneFor!),
      saved: dump(),
    );

    final r = Random(1);
    final usual = {for (final b in g.visiting) b: g.depthOf(b)};
    final w = {
      for (final b in g.visiting)
        b: effectiveWariness((g.data.birds[b] as Map)['wariness'] as num?, g.observed[b] ?? 0)
    };
    var events = 0;
    for (var seq = 0; seq < 10000; seq++) {
      final m = _model(r, usual, w);
      var visible = true;
      for (var op = 0; op < 12; op++) {
        final x = r.nextDouble();
        if (x < 0.35) {
          events += m.touch(poked: g.visiting[r.nextInt(g.visiting.length)]).events.length;
        } else if (x < 0.5) {
          events += m.touch().events.length;
        } else if (x < 0.85) {
          // 待つ(見えている間だけ時間が進む)。
          if (visible) events += m.advanceTo(m.visibleSeconds + r.nextDouble() * 60).length;
        } else {
          visible = !visible; // 見えなくなる・また見える
        }
      }
    }
    expect(events, greaterThan(10000), reason: '回しても何も起きていない(試験が空回り)');
    expect(core.encodeCurrentState(g.toState(), now: DateTime.utc(2026)), before.state);
    expect(g.observed, before.observed);
    expect(g.birdDays, before.birdDays);
    expect(g.discovered, before.discovered);
    expect(g.visiting, before.visiting);
    expect(g.ritualDoneFor, before.done);
    expect(dump(), before.saved, reason: '端末ローカルの保存が変わった');
    expect(prefs.getKeys(), before.saved.keys.toSet(), reason: '保存のキーが増えた');
  });

  test('K1: 決まりは Garden を知らない(記録・保存に触る口が無い)', () {
    final src = File('lib/garden/approach.dart').readAsStringSync();
    for (final bad in ['garden_state', 'Garden', 'SharedPreferences', 'observed', 'birdDays',
        'discovered', 'ritualDoneFor', 'save(']) {
      final code = src.split('\n').where((l) => !l.trimLeft().startsWith('///') && !l.trimLeft().startsWith('//')).join('\n');
      expect(code.contains(bad), isFalse, reason: 'approach.dart のコードに $bad がある');
    }
  });
}
