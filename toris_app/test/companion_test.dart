/// 寄り添い(issue #101。#83 の案C)。
///
///  C1 別の種で、どちらも段3以上で、近いときだけ組になる(段2以下・同じ種・遠い・段が違うは組にならない)
///  C2 頻度: 1枠(120秒)に最大1回。期待は約400秒に1回。個々の「歌う」より桁違いに少ない
///  C3 交互に鳴く(同時に鳴かない)・長さは3.2秒・範囲外は null
///  C4 記録は実際に起きたときだけ: 段3未満・同じ種・日付が壊れている・同じ日の同じ組は書かない
///  C5 保存: 往復できる・古い台帳(sc 無し)を壊さない・壊れた行は捨てる
///  C6 庭の歩み: 日付のある記録だけ・現在の名前で出す・記録が無ければ出ない
///  C7 画面の上: 動いてよいときだけ起き、起きたら1度だけ知らせる。「動きを減らす」では起きない
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/scene_life.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_app/i18n.dart';

import 'garden_scene_fixture.dart';

({double x, double y, double z, String tier}) _at(double x, [String tier = 'b1']) =>
    (x: x, y: 0, z: 0, tier: tier);

RegularBook _book(Map<String, int> pts) {
  final b = RegularBook();
  pts.forEach((k, v) => b.regs[k] = Regular()..points = v);
  return b;
}

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('C1 組になるのは、別の種・どちらも段3以上・近い・同じ段のときだけ', () {
    final at = {'a': _at(0), 'b': _at(1.0), 'c': _at(1.2), 'd': _at(9), 'e': _at(0.5, 'b2')};
    final tier = {'a': 3, 'b': 5, 'c': 2, 'd': 4, 'e': 5};
    final r = companionPairs(at, tier);
    expect(r, [('a', 'b')]); // c は段2・d は遠い・e は段が違う
    expect(companionPairs(at, {'a': 2, 'b': 2, 'c': 2, 'd': 2, 'e': 2}), isEmpty);
    expect(companionPairs({'a': _at(0)}, {'a': 5}), isEmpty); // 1羽では起きない(複製しない)
  });

  test('C2 頻度: 1枠に最大1回。期待は約400秒に1回', () {
    var fired = 0;
    const n = 20000;
    for (var s = 0; s < n; s++) {
      if (companionSlotFires(s)) fired++;
      final st = companionStartIn(s);
      expect(st, greaterThanOrEqualTo(8));
      expect(st + kCompanionLength, lessThan(kCompanionSlot)); // 枠をまたがない
    }
    final rate = fired / n;
    expect(rate, closeTo(kCompanionChance, 0.02));
    // 開いたままで 120/0.3 = 400秒に1回。個々の「歌う」(perch で約16秒に1回)の20倍以上まれ。
    expect(kCompanionSlot / rate, greaterThan(350));
    expect(kCompanionSlot / rate, lessThan(450));
  });

  test('C3 交互に鳴く。同時に鳴かない・長さ内だけ', () {
    for (var i = 0; i < 400; i++) {
      final u = i * 0.01 - 0.2;
      final a = companionPose(true, u), b = companionPose(false, u);
      expect(a != null && b != null, isFalse, reason: 'u=$u 同時に鳴いている');
      if (u < 0 || u >= kCompanionLength) expect(a ?? b, isNull);
    }
    expect(companionPose(true, 0.5), isNotNull);
    expect(companionPose(false, 0.5), isNull);
    expect(companionPose(false, 2.0), isNotNull);
    expect(companionPose(true, 2.0), isNull);
  });

  test('C4 記録は実際に起きたときだけ。同じ日の同じ組は1件', () {
    final b = _book({'a': 25, 'b': 50, 'c': 10});
    expect(b.noteScene('b', 'a', '2026-12-27'), isTrue);
    expect(b.noteScene('a', 'b', '2026-12-27'), isFalse); // 順が逆でも同じ組
    expect(b.noteScene('a', 'b', '2026-12-28'), isTrue); // 別の日は書く
    expect(b.noteScene('a', 'c', '2026-12-27'), isFalse); // 段2
    expect(b.noteScene('a', 'a', '2026-12-27'), isFalse); // 同じ種
    expect(b.noteScene('a', 'b', 'きのう'), isFalse); // 日付が正しくない
    expect(b.noteScene('a', 'zz', '2026-12-27'), isFalse); // 台帳に居ない鳥
    expect(b.scenes.length, 2);
    expect(b.scenes.every((s) => s.a.compareTo(s.b) < 0), isTrue);
  });

  test('C5 保存: 往復・古い台帳を壊さない・壊れた行は捨てる', () {
    final b = _book({'a': 50, 'b': 50})..noteScene('a', 'b', '2026-12-27');
    final r = RegularBook.fromJsonString(b.toJsonString())!;
    expect(r.scenes.single.day, '2026-12-27');
    expect(r.pointsOf('a'), 50);
    // 寄り添いが無い台帳は、書き出しにも sc を出さない(古い版と同じ形)
    expect(jsonDecode(_book({'a': 50}).toJsonString()).containsKey('sc'), isFalse);
    // 古い台帳
    final old = RegularBook.fromJsonString(jsonEncode({'asked': [], 'regs': {'a': {'p': 12}}}))!;
    expect(old.scenes, isEmpty);
    expect(old.pointsOf('a'), 12);
    // 壊れた行
    final bad = RegularBook.fromJsonString(jsonEncode({
      'sc': [
        ['2026-12-27', 'a', 'a'],
        ['x', 'a', 'b'],
        ['2026-12-27', 'a'],
        'zzz',
        ['2026-12-27', 'b', 'a'],
      ]
    }))!;
    expect(bad.scenes.length, 1);
    expect(bad.scenes.single.a, 'a'); // 順は a < b にそろう
  });

  test('C6 庭の歩み: 日付のある記録だけ。現在の名前で出る。無ければ出ない', () {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
    final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'),
        _j('season_offset'), _j('predators'));
    final birds = data.birds.keys.toList()..sort();
    final x = birds[0], y = birds[1];
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    expect(gardenWalk(g).entries.where((e) => e.kind == WalkKind.companion), isEmpty);
    g.book.regs[x] = Regular()..points = 50;
    g.book.regs[y] = Regular()..points = 50;
    g.book.noteScene(x, y, '2026-12-27');
    final e = gardenWalk(g).entries.singleWhere((e) => e.kind == WalkKind.companion);
    expect(e.day, '2026-12-27');
    g.book.setName(x, 'モモ');
    final line = walkLine(e, g);
    expect(line, contains('モモ')); // 記録時でなく、いまの名前
    // 音は鳴らないので、声・鳴き声を言わない。起きた「そぶり」だけ(#104)
    expect(line, contains('背のび'));
    expect(line, contains('そぶり'));
    expect(line, isNot(contains('鳴')));
    expect(line, isNot(contains('声')));
    for (final w in ['つがい', '夫婦', '恋人']) {
      expect(line, isNot(contains(w)));
    }
    L10n.lang.value = Lang.en;
    final en = walkLine(e, g);
    expect(en, contains('stretched up in turn'));
    for (final w in ['sang', 'sing', 'call', 'voice', 'chirp']) {
      expect(en.toLowerCase(), isNot(contains(w)));
    }
    for (final w in ['mate', 'pair', 'couple', 'lover']) {
      expect(en.toLowerCase(), isNot(contains(w)));
    }
    L10n.lang.value = Lang.ja;
  });

  Future<List<(String, String)>> run(WidgetTester tester,
      {required bool reduce, required Map<String, int> tiers, int seconds = 1500}) async {
    final s = sceneOf('kyoto');
    final got = <(String, String)>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: Scaffold(
            body: SizedBox(
              width: 400,
              child: TreeScene(
                scene: s,
                birds: [
                  for (final id in tiers.keys)
                    PerchedBird(
                        id: id,
                        english: id,
                        depth: 'b1',
                        chibi: 'assets/sprites/chibi/$id.png',
                        dots: chibiSizes()[id],
                        data: const {'wariness': 0.2},
                        bondTier: tiers[id]!),
                ],
                onCompanion: (a, b) => got.add((a, b)),
              ),
            ),
          ),
        ),
      ),
    ));
    for (var i = 0; i < seconds * 8; i++) {
      await tester.pump(const Duration(milliseconds: 125));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    return got;
  }

  testWidgets('C7 画面の上: 段3以上の別種2羽は起き、段2以下・1羽・動きを減らすでは起きない', (tester) async {
    final hi = await run(tester, reduce: false, tiers: {for (final id in landIds('kyoto').take(4)) id: 4});
    expect(hi, isNotEmpty); // 25分(1500秒)の間に、近くに寄った別種の2羽で実際に起きる
    // 近さは置き場所しだいなので、起きたなら必ず別種の組・日ごとの枠の上限内
    for (final p in hi) {
      expect(p.$1.compareTo(p.$2) < 0, isTrue);
    }
    expect(hi.length, lessThanOrEqualTo(1500 ~/ 120)); // 1枠1回の上限
    final low = await run(tester, reduce: false, tiers: {for (final (i, id) in landIds('kyoto').take(4).indexed) id: i == 0 ? 5 : 2});
    expect(low, isEmpty); // 段2では起きない
    final one = await run(tester, reduce: false, tiers: {landIds('kyoto').first: 5});
    expect(one, isEmpty); // 1羽では起きない(複製しない)
    final still = await run(tester, reduce: true, tiers: {for (final id in landIds('kyoto').take(4)) id: 4});
    expect(still, isEmpty); // 動きを減らすでは起きない
  });
}
