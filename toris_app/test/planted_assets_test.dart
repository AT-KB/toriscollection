/// 植えた物の切り抜き(**本物の素材**)が、庭の絵の約束を守るか(CEO 2026-12-13「植える植物わどこだ」→「いいね続けて」)。
///
/// 素材は `assets/garden/plants/<土地>/`(PJ管理部長が `tools/garden_render/cutouts.py` で作り、
/// `tools/plant_cutouts_to_app.py` がアプリに入れる)。土地の絵は案B(大きな木なし・遠くの森を奥へ・京都にも餌台)。
///
/// 見ること:
///  A1 どの土地の植物も、形(木 / 低い)と①〜④の切り抜きがある。切り抜きは土地の絵と**同じ絵から**作った
///     (大きさと問い合わせが同じ)。`hides` はどれも土地の絵の場所1つに当たる。植物の場所には `plant`・`spot`・`g`。
///  A2 植物の上の場所でも、その土地のいちばん大きい絵が絵の中に収まる(全部の幅・倍率で)。
///  A3 どの植物をどの場所に植えても(1本ずつ全部・組み合わせ・いちばん隠す組み合わせ):
///     - 隣から隣へ(2.2m)どの場所へも行ける(池の浅瀬を除いても)。シャーロットはリス・タカがいる所を除いても。
///     - どの段にも、その土地のいちばん大きい4羽が重ならずに止まれる(幅 320・371・411・480、倍率 2.625・3.0)。
///  A4 その植物を食べる鳥は、その植物の上の場所を先に選ぶ(本物のデータの `eats_plants`)。外れるのは、
///     そこに止まるとその鳥自身が全部の段へ行けない場所か、余地を潰す場所だけ(ここで数え直す)。
///     空いている場所が一時的に通れなくなるだけなら、食べる鳥は植物の上にとまる(CEO 2026-12-14「1で進めて」)。
///  A8 京都の①の低い植物と、それを食べる大きめの鳥(前は決まりで植物にとまれなかった3組)が、植物の上にとまる。
///  A9 ほかの鳥を閉じ込める場面では、食べる鳥でも植物の上を選ばない(左奥に大きい鳥がいるとき)。
///     閉じ込めない場面(左奥に小さい鳥)では、植物の上にとまる。
///  A5 画面の上で、切り抜きは本物のアセットで、絵と同じ位置合わせ・奥から。
///
/// A3 が落ちたら、**アプリの側で直さない**(絵の側で直す。PJ管理部長に報告する)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/plant_season.dart';
import 'package:toris_app/garden/planted_scene.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';
import 'planted_fixture.dart';

const _widths = [320.0, 371.0, 411.0, 480.0];
const _dprs = [2.625, 3.0];
const _tiers = ['b1', 'b2', 'b3'];
const _lands = ['kyoto', 'charlotte'];

/// 土地の植物(`plants.json` の biome、ID 順)。
List<String> _landPlants(String land) {
  final plants = (jsonDecode(File('assets/data/plants.json').readAsStringSync()) as Map)
      .cast<String, dynamic>();
  return [
    for (final e in plants.entries)
      if (((e.value as Map)['biome'] as List).contains(land)) e.key
  ]..sort();
}

/// 隣から隣へ(2.2m)、[ok] の場所だけを通って、[ok] の場所が全部つながっているか。つながらない場所を返す。
List<int> _unreached(GardenSceneData s, bool Function(int) ok) {
  final nodes = [for (var i = 0; i < s.perches.length; i++) if (ok(i)) i];
  if (nodes.isEmpty) return const [];
  final seen = <int>{nodes.first};
  final queue = [nodes.first];
  while (queue.isNotEmpty) {
    final i = queue.removeLast();
    for (final j in s.neighbors[i]) {
      if (ok(j) && seen.add(j)) queue.add(j);
    }
  }
  return [for (final i in nodes) if (!seen.contains(i)) i];
}

/// [birds](鳥ID と大きさ)が [tier] の段に、重ならず(1ドットのすき間込み)・リス・タカの居場所にかからずに
/// 全員止まれるか(深さ優先で探す)。池の浅瀬はアオサギだけ。
bool _fit(GardenSceneData s, double scale, List<(String, ChibiSize)> birds, String tier) {
  final animals = anchorBoxes(s, scale);
  final cands = [
    for (final (id, size) in birds)
      [
        for (var i = 0; i < s.perches.length; i++)
          if (s.perches[i].tier == tier && canPerch(id, s.perches[i]))
            if (birdBox(s.perches[i], size, scale) case final b when !animals.any(b.hits)) b
      ]
  ];
  final chosen = <BirdBox>[];
  bool dfs(int k) {
    if (k == birds.length) return true;
    for (final b in cands[k]) {
      if (chosen.any(b.hits)) continue;
      chosen.add(b);
      if (dfs(k + 1)) return true;
      chosen.removeLast();
    }
    return false;
  }

  return dfs(0);
}

/// [id] の鳥が、ほかに誰もいない庭の [i] に止まると、その鳥自身がそこから全部の段へ行けないか
/// (実装の閉じ込めの1つめ。食べる植物の上で数えるのは、ほかに鳥がいなければこれだけ。CEO 2026-12-14「1で進めて」)。
bool _selfTrappedAlone(GardenSceneData s, String id, int i) {
  final tiers = {for (final p in s.perches) p.tier};
  final t = hopTree(s, i, ok: (v) => canPerch(id, s.perches[v]));
  final reach = {
    for (var v = 0; v < s.perches.length; v++)
      if (t.reaches(v)) s.perches[v].tier
  };
  return reach.length < tiers.length;
}

/// 大きさ [size] の鳥が [i] に止まると、その土地のいちばん大きい鳥([bound])で、どこかの段へ行けない
/// (鳥がまだいない)場所が増えるか(実装の閉じ込めの3つめ。食べる植物の上では数えない)。
bool _strandsEmptyPlaces(GardenSceneData s, ChibiSize size, ChibiSize bound, double scale, int i) {
  final tiers = {for (final p in s.perches) p.tier};
  int stranded(List<BirdBox> walls) {
    final n = s.perches.length;
    final free = [
      for (var q = 0; q < n; q++)
        s.perches[q].kind != 'water' && !walls.any(birdBox(s.perches[q], bound, scale).hits)
    ];
    final seen = List<bool>.filled(n, false);
    var out = 0;
    for (var q = 0; q < n; q++) {
      if (!free[q] || seen[q]) continue;
      seen[q] = true;
      final stack = [q];
      final got = <String>{};
      var size = 0;
      while (stack.isNotEmpty) {
        final u = stack.removeLast();
        size++;
        got.add(s.perches[u].tier);
        for (final v in s.neighbors[u]) {
          if (free[v] && !seen[v]) {
            seen[v] = true;
            stack.add(v);
          }
        }
      }
      if (got.length < tiers.length) out += size;
    }
    return out;
  }

  return stranded([birdBox(s.perches[i], size, scale)]) > stranded(const []);
}

/// [i] に大きさ [size] の鳥が止まったあとも、どの段にも、いちばん大きい鳥([bound])が
/// あと(4 − その段の羽数)羽ずつ入る余地が残るか(実装の先読みと同じ見方。リス・タカの居場所は使えない)。
bool _roomyAlone(GardenSceneData s, ChibiSize size, ChibiSize bound, double scale, int i, String tier) {
  final animals = anchorBoxes(s, scale);
  final mine = birdBox(s.perches[i], size, scale);
  for (final t in {for (final p in s.perches) p.tier}) {
    final need = t == tier ? 3 : 4;
    final boxes = [
      for (final p in s.perches)
        if (p.tier == t && p.kind != 'water')
          if (birdBox(p, bound, scale) case final b when !animals.any(b.hits) && !b.hits(mine)) b
    ];
    final chosen = <BirdBox>[];
    bool dfs(int from, int left) {
      if (left == 0) return true;
      for (var j = from; j < boxes.length; j++) {
        if (chosen.any(boxes[j].hits)) continue;
        chosen.add(boxes[j]);
        if (dfs(j + 1, left - 1)) return true;
        chosen.removeLast();
      }
      return false;
    }

    if (!dfs(0, need)) return false;
  }
  return true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sizes = chibiSizes();

  // ── A1: 素材がそろっている ──
  test('A1: pubspec に植物の切り抜きのフォルダがある(下の階層は別に1行要る)', () {
    final pub = File('pubspec.yaml').readAsStringSync();
    for (final land in _lands) {
      expect(pub, contains('- assets/garden/plants/$land/'), reason: land);
    }
  });

  for (final land in _lands) {
    test('A1: $land の植物はどれも、形と①〜④の切り抜きがある。同じ絵から作り、hides は絵の場所に当たる', () {
      final scene = sceneOf(land);
      final cat = loadCatalog(land);
      expect(catalogMatchesScene(scene, cat), isTrue,
          reason: '$land の切り抜きが、アプリの庭の絵と別の絵から作られている(query か大きさが違う)');
      expect(scene.query, contains('bigtrees=0'), reason: '$land の庭の絵が案B(大きな木なし)でない');
      expect(cat.spotCount, 4);
      for (final form in ['tree', 'low']) {
        expect([...cat.spotOrder[form]!]..sort(), [1, 2, 3, 4], reason: '$land $form の順');
      }
      final kinds = _landPlants(land);
      expect(cat.form.keys.toSet(), kinds.toSet(), reason: '$land の形の一覧が植物の一覧と合わない');
      expect(cat.entries.keys.toSet(), kinds.toSet());
      for (final k in kinds) {
        expect(['tree', 'low'], contains(cat.form[k]), reason: '$land $k の形');
        for (var s = 1; s <= 4; s++) {
          final e = cat.entries[k]![s];
          expect(e, isNotNull, reason: '$land $k の $s に切り抜きが無い');
          expect(File(cat.assetOf(e!)).existsSync(), isTrue, reason: cat.assetOf(e));
          expect(e.d, greaterThan(0));
          expect(e.x0, greaterThanOrEqualTo(0));
          expect(e.y0, greaterThanOrEqualTo(0));
          expect(e.x0 + e.w, lessThanOrEqualTo(cat.w));
          expect(e.y0 + e.h, lessThanOrEqualTo(cat.h));
          for (final p in e.perches) {
            final why = '$land ${k}_$s (${p.x}, ${p.y})';
            expect(p.plant, k, reason: why);
            expect(p.spot, s, reason: why);
            expect(p.g, isNotNull, reason: '$why に g が無い');
            expect(_tiers, contains(p.tier), reason: why);
            expect(p.dot, {'b1': 6, 'b2': 5, 'b3': 4}[p.tier], reason: why);
            expect(['branch', 'shrub', 'flat', 'ground', 'water', 'feeder'], contains(p.kind),
                reason: why);
            if (p.kind == 'branch') expect(p.surface, isFalse, reason: why);
          }
          for (final h in e.hides) {
            final n = scene.perches
                .where((p) =>
                    (p.x - h.x).abs() <= 0.05 && (p.y - h.y).abs() <= 0.05 && p.kind == h.kind)
                .length;
            expect(n, 1, reason: '$land ${k}_$s の hides $h が絵の場所 $n か所に当たる');
          }
        }
      }
      // covers(ほかの場所の植物の後ろに隠れる植物の場所。tools/plant_cutouts_to_app.py が書く)は、
      // 目録にある植物・場所・番号だけを指し、手前の植物より遠い場所だけ。
      expect(File('assets/garden/plants/$land/covers_$land.json').existsSync(), isTrue);
      for (final f in cat.covers.entries) {
        final (fk, fs) = (f.key.split('@')[0], int.parse(f.key.split('@')[1]));
        final front = cat.entries[fk]?[fs];
        expect(front, isNotNull, reason: '$land covers ${f.key}');
        for (final b in f.value.entries) {
          final (bk, bs) = (b.key.split('@')[0], int.parse(b.key.split('@')[1]));
          expect(bs, isNot(fs), reason: '$land covers ${f.key} → ${b.key}: 同じ場所');
          final back = cat.entries[bk]?[bs];
          expect(back, isNotNull, reason: '$land covers → ${b.key}');
          for (final i in b.value) {
            expect(i, inInclusiveRange(0, back!.perches.length - 1), reason: '${f.key} → ${b.key} #$i');
            expect(back.perches[i].d, greaterThan(front!.d), reason: '${f.key} → ${b.key} #$i は手前');
          }
        }
      }
    });
  }

  // ── A2: 植物の上の場所でも、いちばん大きい絵が絵の中に収まる ──
  test('A10: 京都の本物寄りの4種は、表にある季節の姿を全部持つ', () {
    final cat = loadCatalog('kyoto');
    expect(sceneOf('kyoto').pale, isTrue, reason: '京都の庭は淡い絵');
    for (final k in ['kaki', 'momiji', 'nanten', 'pine']) {
      // 1年でその植物に出る姿(マツは変わらない)。
      final want = {
        for (var m = 1; m <= 12; m++)
          if (seasonStateOf(k, m) case final st?) st.name,
      };
      for (var s = 1; s <= 4; s++) {
        final e = cat.entries[k]![s]!;
        expect(e.grounded, isTrue, reason: '${k}_$s は足元の影まで描いてある');
        expect(e.states.keys.toSet(), containsAll(want), reason: '${k}_$s');
        for (final f in cat.statesOf(e).values) {
          expect(File(f).existsSync(), isTrue, reason: f);
        }
      }
    }
    expect(seasonStateOf('pine', 12), isNull);
  });

  test('A2: 植物の上のどの場所でも、その土地のいちばん大きい絵が絵の中に収まる(全部の幅・倍率で)', () {
    for (final land in _lands) {
      final s = sceneOf(land);
      final cat = loadCatalog(land);
      final bound = landBound(landIds(land), sizes);
      for (final (width, dpr) in [
        (s.w / 2.625, 2.625),
        for (final w in _widths) for (final d in _dprs) (w, d),
      ]) {
        final scale = sceneScale(s, width, dpr);
        final wp = width * dpr, hp = wp * s.h / s.w;
        for (final spots in cat.entries.values) {
          for (final e in spots.values) {
            for (final p in e.perches) {
              final b = birdBox(p, bound, scale);
              final why = '$land ${e.kind}_${e.spot} (${p.x}, ${p.y}) 幅$width 倍率$dpr: $b';
              expect(b.left, greaterThanOrEqualTo(0), reason: '左にはみ出す $why');
              expect(b.top, greaterThanOrEqualTo(0), reason: '上にはみ出す $why');
              expect(b.right, lessThanOrEqualTo(wp + 1e-9), reason: '右にはみ出す $why');
              expect(b.bottom, lessThanOrEqualTo(hp + 1e-9), reason: '下にはみ出す $why');
            }
          }
        }
      }
    }
  });

  // ── A3: どこに植えても、約束が守れる ──
  for (final land in _lands) {
    /// 確かめる組み合わせ: 1本ずつ全部(植物 × 場所)、植える・取り除くを乱数で重ねた組み合わせ、
    /// 段ごとにいちばん多く隠す組み合わせ(場所ごとに、その段の場所をいちばん多く隠す植物)。
    List<Map<String, int>> combos(GardenSceneData base, PlantCatalog cat) {
      final out = <Map<String, int>>[];
      final kinds = cat.entries.keys.toList()..sort();
      for (final k in kinds) {
        for (var s = 1; s <= 4; s++) {
          out.add({k: s});
        }
      }
      final rng = Random(1213);
      for (var n = 0; n < 40; n++) {
        var spots = <String, int>{};
        final planted = <String>[];
        for (var step = 0; step < 10; step++) {
          if (planted.length < 4 && (planted.isEmpty || rng.nextDouble() < 0.7)) {
            final k = kinds[rng.nextInt(kinds.length)];
            if (!planted.contains(k)) planted.add(k);
          } else {
            planted.removeAt(rng.nextInt(planted.length));
          }
          spots = assignPlantSpots(
              planted: planted, previous: spots, form: cat.form, spotOrder: cat.spotOrder);
        }
        while (planted.length < 4) {
          final k = kinds[rng.nextInt(kinds.length)];
          if (!planted.contains(k)) planted.add(k);
          spots = assignPlantSpots(
              planted: planted, previous: spots, form: cat.form, spotOrder: cat.spotOrder);
        }
        out.add(spots);
      }
      for (final tier in _tiers) {
        int hidden(PlantEntry e) => e.hides.where((h) => base.perches.any((p) =>
            p.tier == tier &&
            (p.x - h.x).abs() <= 0.05 &&
            (p.y - h.y).abs() <= 0.05 &&
            p.kind == h.kind)).length;
        final worst = <String, int>{};
        for (var s = 1; s <= 4; s++) {
          final best = [
            for (final k in kinds)
              if (!worst.containsKey(k)) cat.entries[k]![s]!
          ]..sort((a, b) {
              final h = hidden(b).compareTo(hidden(a));
              if (h != 0) return h;
              // 同じだけ隠すなら、その段に自分の場所が少ないほう。
              int own(PlantEntry e) => e.perches.where((p) => p.tier == tier).length;
              return own(a).compareTo(own(b));
            });
          worst[best.first.kind] = s;
        }
        out.add(worst);
      }
      return out;
    }

    test('A3: $land のどこに植えても、隣から隣へ全部つながる(池を除いても。シャーロットはリス・タカがいる所を除いても)',
        () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final shapes = {for (final id in landIds(land)) sizes[id]!};
      const states = [
        <String>{},
        {'squirrel', 'hawk'},
        {'squirrel', 'hawk', 'hawk_near'},
        {'squirrel', 'hawk_near'},
        {'squirrel', 'squirrel_near'},
        {'squirrel_near'},
      ];
      final all = combos(base, cat);
      for (final spots in all) {
        final s = plantedScene(base, cat, spots);
        expect(s.plants.length, spots.length, reason: '$spots が重ねられていない');
        for (final noWater in [false, true]) {
          final miss = _unreached(s, (i) => !noWater || s.perches[i].kind != 'water');
          expect(miss, isEmpty,
              reason: '$land $spots(池${noWater ? 'を除く' : 'を含む'}): つながらない場所 '
                  '${[for (final i in miss.take(6)) '${s.perchKey(i)} ${s.perches[i].what}(${s.perches[i].tier})']}'
                  ' — 絵の側(切り抜きの場所)で直す');
        }
        if (s.anchors.isEmpty) continue;
        for (final (width, dpr) in [(320.0, 2.625), (411.43, 2.625), (480.0, 3.0)]) {
          final scale = sceneScale(s, width, dpr);
          final named = anchorBoxesByName(s, scale);
          for (final shape in shapes) {
            for (final state in states) {
              final miss = _unreached(
                  s,
                  (i) =>
                      s.perches[i].kind != 'water' &&
                      !state.any((a) => birdBox(s.perches[i], shape, scale).hits(named[a]!)));
              expect(miss, isEmpty,
                  reason: '$land $spots 幅$width 倍率$dpr 大きさ$shape $state: つながらない場所 '
                      '${[for (final i in miss.take(6)) s.perchKey(i)]}');
            }
          }
        }
      }
    });

    test('A3: $land のどこに植えても、どの段にもいちばん大きい4羽が重ならずに止まれる(幅320・371・411・480、倍率2.625・3.0)',
        () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final four = [for (final id in biggestFour(land, sizes)) (id, sizes[id]!)];
      final failures = <String>[];
      for (final spots in combos(base, cat)) {
        final s = plantedScene(base, cat, spots);
        for (final width in _widths) {
          for (final dpr in _dprs) {
            final scale = sceneScale(s, width, dpr);
            for (final tier in _tiers) {
              if (!_fit(s, scale, four, tier)) failures.add('$spots 幅$width 倍率$dpr $tier');
            }
          }
        }
      }
      expect(failures, isEmpty,
          reason: '$land: 4羽が止まれない ${failures.length} 通り(先頭 ${failures.take(8).toList()})'
              ' — 絵の側(切り抜きの場所・hides)で直す');
    });

    test('A3: $land に4本植えても、置き方の関数がいちばん大きい4羽を重ねずに置く', () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final four = biggestFour(land, sizes);
      final bound = landBound(landIds(land), sizes);
      final rng = Random(4);
      final all = combos(base, cat).where((m) => m.length == 4).toList();
      for (var n = 0; n < 6; n++) {
        final s = plantedScene(base, cat, all[rng.nextInt(all.length)]);
        for (final (width, dpr) in [(320.0, 2.625), (411.43, 2.625), (480.0, 3.0)]) {
          final scale = sceneScale(s, width, dpr);
          for (final tier in _tiers) {
            final placed = placeBirds(
              scene: s,
              scale: scale,
              bound: bound,
              birds: [for (final id in four) SceneBird(id, tier, sizes[id]!, rng.nextDouble())],
            );
            final why = '$land ${s.name} 幅$width 倍率$dpr $tier';
            expect(placed.length, 4, reason: why);
            final boxes = [for (final e in placed.entries) birdBox(s.perches[e.value], sizes[e.key]!, scale)];
            for (var i = 0; i < 4; i++) {
              expect(s.perches[placed.values.elementAt(i)].tier, tier, reason: why);
              for (var j = i + 1; j < 4; j++) {
                expect(boxes[i].hits(boxes[j]), isFalse, reason: '$why: 重なる');
              }
            }
          }
        }
      }
    });
  }

  // ── A4: その植物を食べる鳥は、その植物の上を先に ──
  // 好みは見た目だけの決まりで、今までの2つの決まりのあとに効く(設計 §4。開発部の決まり (a) と先読み):
  //  (a) 止まると閉じ込める場所は、閉じ込めない場所があれば選ばない。ただし、食べる植物の上では、
  //      「鳥がまだいない場所が、どこかの段へ行けなくなる」は数えない(CEO 2026-12-14「1で進めて」)。
  //      ほかに鳥がいないこの試験では、残るのは「その鳥自身が、そこから全部の段へ行けない」だけ。
  //  先読み: 止まったあとも、どの段にも大きい鳥の余地が残る場所を先に選ぶ。
  // そこで「外れた回は、その段の植物の場所が、どれも (a) か先読みで後回しになる場所だったか」を、
  // 実装とは別にここで数え直して確かめる(外れた割合は数えるだけ)。
  test('A4: その植物を食べる鳥は、植えたその植物の上の場所を先に選ぶ。外れるのは、その鳥自身が閉じ込められるか余地を潰す場所だけ(本物の eats_plants)', () {
    var checked = 0, liked = 0;
    final unjust = <String>[];
    final missBy = <String, int>{};
    for (final land in _lands) {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final scale = sceneScale(base, 411.43, 2.625);
      final bound = landBound(landIds(land), sizes);
      for (final id in landIds(land)) {
        final likes = eatsPlantsOf((birdsJson[id] as Map).cast<String, dynamic>());
        for (final k in likes) {
          if (!cat.entries.containsKey(k)) continue;
          for (var spot = 1; spot <= 4; spot++) {
            final s = plantedScene(base, cat, {k: spot});
            final mine = [
              for (var i = 0; i < s.perches.length; i++)
                if (s.perches[i].plant == k) i
            ];
            for (final tier in {for (final i in mine) s.perches[i].tier}) {
              for (final j in [0.1, 0.5, 0.9]) {
                checked++;
                final m = placeBirds(
                    scene: s,
                    scale: scale,
                    bound: bound,
                    birds: [SceneBird(id, tier, sizes[id]!, j, likes: likes)]);
                if (s.perches[m[id]!].plant == k) {
                  liked++;
                  continue;
                }
                missBy['$land ${k}_$spot'] = (missBy['$land ${k}_$spot'] ?? 0) + 1;
                // 先読みで後回しになるのは、余地の残る場所がほかにあるときだけ。
                final anyRoomy = [
                  for (var q = 0; q < s.perches.length; q++)
                    if (s.perches[q].tier == tier && canPerch(id, s.perches[q])) q
                ].any((q) => _roomyAlone(s, sizes[id]!, bound, scale, q, tier));
                for (final i in mine.where((i) => s.perches[i].tier == tier)) {
                  final room = !anyRoomy || _roomyAlone(s, sizes[id]!, bound, scale, i, tier);
                  if (!_selfTrappedAlone(s, id, i) && room) {
                    unjust.add('$land $id ${k}_$spot $tier ゆらぎ$j: 植物の場所 ${s.perchKey(i)} は空いていて閉じ込めない');
                  }
                }
              }
            }
          }
        }
      }
    }
    expect(checked, greaterThan(100));
    expect(unjust, isEmpty,
        reason: '食べる鳥が、選べるのに植物の上を選ばない ${unjust.length} 回(先頭 ${unjust.take(6).toList()})');
    // ignore: avoid_print
    print('A4: liked $liked / $checked (${(100 * liked / checked).toStringAsFixed(1)}%); '
        'misses (all where the bird itself would be cut off, or room is blocked) $missBy');
  });

  // ── A8・A9: 京都の①の低い植物と、それを食べる大きめの鳥(CEO 2026-12-14「1で進めて」)──
  // 前の決まりでは、この鳥が①の植物の上にとまると、その鳥の絵が奥の段の真ん中の地面をふさぎ、
  // 左奥の石が手前の段へ行けなくなる(鳥がまだいない場所が行けなくなる)ので、植物の上を飛ばしていた。
  // いまは、食べる植物の上ではそれを数えない。鳥を閉じ込めることは、今までどおり数える。
  const eatersOnSpot1 = [
    ('camellia', 'hiyodori'),
    ('murasaki_shikibu', 'shirohara'),
    ('noibara', 'isohiyodori'),
    ('noibara', 'shirohara'),
  ];

  test('A8: 京都①のヤブツバキ×ヒヨドリ・ムラサキシキブ×シロハラ・ノイバラ×イソヒヨドリ/シロハラ。'
      'ほかに鳥がいない庭に来た食べる鳥は、その植物の上にとまる', () {
    final base = sceneOf('kyoto');
    final cat = loadCatalog('kyoto');
    final bound = landBound(landIds('kyoto'), sizes);
    var emptyPlacesCut = 0, checked = 0;
    for (final (plant, id) in eatersOnSpot1) {
      final likes = eatsPlantsOf((birdsJson[id] as Map).cast<String, dynamic>());
      expect(likes, contains(plant), reason: '$id は $plant を食べる(種データ)');
      final s = plantedScene(base, cat, {plant: 1});
      final mine = [for (var i = 0; i < s.perches.length; i++) if (s.perches[i].plant == plant) i];
      expect(mine, isNotEmpty, reason: '$plant@1 の上の場所が無い');
      final tier = s.perches[mine.first].tier;
      for (final (width, dpr) in [
        (s.w / 2.625, 2.625),
        for (final w in _widths) for (final d in _dprs) (w, d),
      ]) {
        final scale = sceneScale(s, width, dpr);
        // 前の決まりなら飛ばしていた場面か(植物の場所にとまると、鳥がまだいない場所が行けなくなる)。
        if (mine.any((i) => _strandsEmptyPlaces(s, sizes[id]!, bound, scale, i))) emptyPlacesCut++;
        for (final j in [0.0, 0.25, 0.5, 0.75, 0.99]) {
          checked++;
          final m = placeBirds(
              scene: s,
              scale: scale,
              bound: bound,
              birds: [SceneBird(id, tier, sizes[id]!, j, likes: likes)]);
          expect(s.perches[m[id]!].plant, plant,
              reason: '$id が $plant@1 にとまらない(幅$width 倍率$dpr ゆらぎ$j → ${s.perches[m[id]!].what})');
        }
      }
    }
    expect(checked, 4 * 9 * 5);
    expect(emptyPlacesCut, greaterThan(0),
        reason: '鳥がまだいない場所が行けなくなる場面が1つも無い(この組の試験になっていない)');
  });

  test('A9: 左奥の場所に先に大きい鳥がいて、①の植物の上にとまるとその鳥を閉じ込めるなら、食べる鳥はそこを選ばない。'
      '小さい鳥なら閉じ込めないので、植物の上にとまる', () {
    final base = sceneOf('kyoto');
    final cat = loadCatalog('kyoto');
    final bound = landBound(landIds('kyoto'), sizes);
    // 閉じ込められうるのは大きい鳥(アオサギ 25×28・ハシブトガラス 25×22)。カワセミのような小さい鳥は、
    // 食べる鳥の絵の横をすり抜けられる(閉じ込めない)。
    const big = ['aosagi', 'hashibuto'];
    const small = 'kawasemi';
    var cases = 0, offPlant = 0, smallOnPlant = 0, smallCases = 0;
    for (final (plant, id) in eatersOnSpot1) {
      final likes = eatsPlantsOf((birdsJson[id] as Map).cast<String, dynamic>());
      final s = plantedScene(base, cat, {plant: 1});
      final tiers = {for (final p in s.perches) p.tier};
      final mine = [for (var i = 0; i < s.perches.length; i++) if (s.perches[i].plant == plant) i];
      final tier = s.perches[mine.first].tier;
      // 左奥の場所(奥の段で、庭の左側。池の向こうの石と地面)。
      final left = [
        for (var i = 0; i < s.perches.length; i++)
          if (s.perches[i].tier == 'b3' && s.perches[i].g!.x < -2.5) i
      ];
      expect(left, isNotEmpty, reason: '左奥の場所が無い');
      for (final (width, dpr) in [(411.43, 2.625), (320.0, 2.625), (480.0, 3.0)]) {
        final scale = sceneScale(s, width, dpr);
        // 食べる鳥が [at] にとまったとき、[st] の鳥 [o] が手前の段まで行けなくなるか。
        bool cuts(String o, int st, int at) {
          final wall = birdBox(s.perches[at], sizes[id]!, scale);
          final t = hopTree(s, st,
              ok: (v) =>
                  canPerch(o, s.perches[v]) &&
                  !birdBox(s.perches[v], sizes[o]!, scale).hits(wall));
          return {
                for (var v = 0; v < s.perches.length; v++)
                  if (t.reaches(v)) s.perches[v].tier
              }.length <
              tiers.length;
        }

        Map<String, int> place(String o, int st, double j) => placeBirds(
              scene: s,
              scale: scale,
              bound: bound,
              previous: {o: st},
              birds: [
                SceneBird(o, 'b3', sizes[o]!, 0.5),
                SceneBird(id, tier, sizes[id]!, j, likes: likes),
              ],
            );

        for (final st in left) {
          for (final o in big) {
            // 先にいる鳥と食べる鳥の絵が重なる組は、閉じ込め以前に置けないので見ない。
            final mineFree = [
              for (final i in mine)
                if (!birdBox(s.perches[i], sizes[id]!, scale)
                    .hits(birdBox(s.perches[st], sizes[o]!, scale)))
                  i
            ];
            final blocking = [for (final i in mineFree) if (cuts(o, st, i)) i];
            if (blocking.isEmpty) continue;
            cases++;
            for (final j in [0.0, 0.5, 0.99]) {
              final m = place(o, st, j);
              final why = '$plant@1 × $id、$o が ${s.perchKey(st)} 幅$width 倍率$dpr ゆらぎ$j';
              expect(m[o], st, reason: '$why: 先にいた鳥が動いた');
              expect(blocking, isNot(contains(m[id])), reason: '$why: 先にいた鳥を閉じ込める場所にとまった');
              expect(cuts(o, st, m[id]!), isFalse, reason: '$why: 先にいた鳥が手前の段へ行けなくなった');
              if (s.perches[m[id]!].plant != plant) offPlant++;
            }
          }
          // 小さい鳥なら閉じ込めない → 食べる鳥は植物の上にとまる(空いた場所が通れなくなるのは許す)。
          final freeForSmall = [
            for (final i in mine)
              if (!cuts(small, st, i) &&
                  !birdBox(s.perches[i], sizes[id]!, scale)
                      .hits(birdBox(s.perches[st], sizes[small]!, scale)))
                i
          ];
          if (freeForSmall.isEmpty) continue;
          smallCases++;
          final m = place(small, st, 0.5);
          if (s.perches[m[id]!].plant == plant) smallOnPlant++;
        }
      }
    }
    expect(cases, greaterThan(0), reason: '先にいた鳥を閉じ込める場面が作れない(試験になっていない)');
    expect(smallCases, greaterThan(0));
    expect(smallOnPlant, smallCases, reason: '小さい鳥しかいないのに、食べる鳥が植物の上にとまらない回がある');
    // ignore: avoid_print
    print('A9: big bird would be cut off in $cases cases (eater went elsewhere $offPlant times); '
        'small bird on the left: eater on its plant $smallOnPlant / $smallCases');
  });

  // ── A6: 植えた物が増えたり消えたりしても(嵐・取り除く・植える)──
  for (final land in _lands) {
    test('A6: $land で4羽がいる庭の植物が増えたり消えたりしても、消えた場所の鳥は隣へ跳び、ほかは動かず、重ならない',
        () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final kinds = cat.entries.keys.toList()..sort();
      final ids = landIds(land);
      final bound = landBound(ids, sizes);
      final rng = Random(1213 + land.length);
      // 消えた場所の鳥: 植物が消えた(嵐・取り除く)/ 植えた物の後ろに隠れた、ごとに 跳んだ・消えた を数える。
      final hopped = {'removed': 0, 'planted': 0}, vanished = {'removed': 0, 'planted': 0};
      var changes = 0, hopCount = 0;
      for (final (width, dpr) in [(320.0, 2.625), (411.43, 2.625), (480.0, 3.0)]) {
        final scale = sceneScale(base, width, dpr);
        for (var trial = 0; trial < 8; trial++) {
          // はじめの庭: 0〜4本。
          var planted = <String>[];
          var spots = <String, int>{};
          for (var n = rng.nextInt(5); n > 0; n--) {
            final k = kinds[rng.nextInt(kinds.length)];
            if (!planted.contains(k)) planted.add(k);
          }
          spots = assignPlantSpots(planted: planted, form: cat.form, spotOrder: cat.spotOrder);
          var scene = plantedScene(base, cat, spots);
          // 4羽。植物を食べる鳥は、その植物の段に多めに(植物の上に止まりやすくする)。
          final birds = <SceneBird>[];
          while (birds.length < 4) {
            final id = ids[rng.nextInt(ids.length)];
            if (birds.any((b) => b.id == id)) continue;
            final likes = eatsPlantsOf((birdsJson[id] as Map).cast<String, dynamic>());
            final on = [for (final p in scene.perches) if (p.plant != null && likes.contains(p.plant)) p.tier];
            final tier = on.isNotEmpty && rng.nextBool() ? on[rng.nextInt(on.length)] : _tiers[rng.nextInt(3)];
            birds.add(SceneBird(id, tier, sizes[id]!, rng.nextDouble(), likes: likes));
          }
          var hops = PerchHops(scene);
          hops.update(scale: scale, birds: birds, bound: bound, settle: true);
          for (var step = 0; step < 6; step++) {
            final why = '$land 幅$width 倍率$dpr 試行$trial 手順$step';
            // 植物を1本消す(嵐・取り除く)か、1本植える。
            final String cause;
            if (planted.isNotEmpty && (planted.length >= 4 || rng.nextBool())) {
              planted = [...planted]..removeAt(rng.nextInt(planted.length));
              cause = 'removed';
            } else {
              final k = kinds[rng.nextInt(kinds.length)];
              if (planted.contains(k)) continue;
              planted = [...planted, k];
              cause = 'planted';
            }
            spots = assignPlantSpots(
                planted: planted, previous: spots, form: cat.form, spotOrder: cat.spotOrder);
            final next = plantedScene(base, cat, spots);
            changes++;
            final before = {
              for (final e in hops.at.entries)
                e.key: (key: scene.perchKey(e.value), p: scene.perches[e.value])
            };
            final nextKeys = {for (var i = 0; i < next.perches.length; i++) next.perchKey(i)};
            final moved = hops.rebase(next);
            for (final e in before.entries) {
              final now = moved.at[e.key];
              if (nextKeys.contains(e.value.key)) {
                // 残った場所の鳥は、絵の上で1pxも動かない。
                expect(now, isNotNull, reason: '$why: ${e.key} が消えた');
                expect((next.perches[now!].x, next.perches[now].y), (e.value.p.x, e.value.p.y),
                    reason: '$why: ${e.key} が動いた');
                expect(moved.flying(e.key), isFalse, reason: why);
              } else if (now == null) {
                vanished[cause] = vanished[cause]! + 1; // 隣が空いていない: その場から消えて、行き先に現れる
              } else {
                hopped[cause] = hopped[cause]! + 1;
                expect(perchGap(e.value.p, next.perches[now]), lessThanOrEqualTo(kNeighborRadius),
                    reason: '$why: ${e.key} が隣でない場所へ跳んだ');
                expect(moved.flying(e.key), isTrue, reason: why);
              }
            }
            // いる場所どうしが重ならない。
            final at = moved.at.entries.toList();
            for (var i = 0; i < at.length; i++) {
              for (var j = i + 1; j < at.length; j++) {
                final a = birdBox(next.perches[at[i].value], sizes[at[i].key]!, scale);
                final b = birdBox(next.perches[at[j].value], sizes[at[j].key]!, scale);
                expect(a.hits(b), isFalse, reason: '$why: ${at[i].key} と ${at[j].key} が重なる');
              }
            }
            // 降りて、行き先を決め直し、隣から隣へ跳んで着く(時計は刻まない。降りたらすぐ次へ)。
            for (final id in [...moved.at.keys]) {
              moved.land(id);
            }
            moved.update(scale: scale, birds: birds, bound: bound);
            for (var guard = 0; guard < 60; guard++) {
              final hs = moved.hopAll();
              if (hs.isEmpty) break;
              for (final h in hs) {
                hopCount++;
                expect(perchGap(next.perches[h.from], next.perches[h.to]), lessThanOrEqualTo(kNeighborRadius),
                    reason: '$why: ${h.id} が隣でない場所へ跳んだ');
                moved.land(h.id);
              }
            }
            for (final b in birds) {
              final g = moved.goal[b.id];
              if (g != null) expect(next.perches[g].tier, b.tier, reason: '$why: ${b.id} の行き先が別の段');
            }
            hops = moved;
            scene = next;
          }
        }
      }
      expect(changes, greaterThan(100));
      expect(hopped['removed']! + vanished['removed']!, greaterThan(0),
          reason: '植物の上にいた鳥が一度も移っていない(試験になっていない)');
      // 植物が消えた(嵐・取り除く)とき、上にいた鳥は隣へ跳ぶ。消えて現れるのは、隣が全部ふさがっているときだけ。
      expect(vanished['removed']!, lessThanOrEqualTo(hopped['removed']! ~/ 10 + 1),
          reason: '植物が消えて、隣へ跳べずに消えた鳥が多い(${vanished['removed']} / '
              '${hopped['removed']! + vanished['removed']!})');
      // 植えた物の後ろに隠れた鳥は、隣が全部隠れていれば消えて現れる(大きな木を手前に植えたとき。数えるだけ)。
      // ignore: avoid_print
      print('A6 $land: changes $changes, plant gone: hopped ${hopped['removed']} vanished ${vanished['removed']}; '
          'hidden by a new plant: hopped ${hopped['planted']} vanished ${vanished['planted']}; later hops $hopCount');
    });
  }

  // ── A7: 安全網で落ちる場所(2026-12-14 PJ管理部長「跳んで行けない場所は、そのあいだ使わない」)──
  // ふだんの4本植え(ちがう植物4つを、取り除かずに乱数の順で植える。場所はアプリと同じ割り当て)で数える。
  for (final land in _lands) {
    test('A7: $land の4本植えで、安全網が落とす場所は島だけ(残った場所の隣にない)。残った場所の鍵と順は同じ', () {
      final base = sceneOf(land);
      final cat = loadCatalog(land);
      final kinds = cat.entries.keys.toList()..sort();
      final rng = Random(1214);
      var gardens = 0, withDrop = 0, dropped = 0, droppedBase = 0, droppedPlant = 0, most = 0;
      final often = <String, int>{};
      final mostAt = <String>[];
      for (var n = 0; n < 1500; n++) {
        final planted = <String>[];
        while (planted.length < 4) {
          final k = kinds[rng.nextInt(kinds.length)];
          if (!planted.contains(k)) planted.add(k);
        }
        final spots = assignPlantSpots(planted: planted, form: cat.form, spotOrder: cat.spotOrder);
        final raw = plantedScene(base, cat, spots, keepIslands: true);
        final net = plantedScene(base, cat, spots);
        gardens++;
        List<String> keys(GardenSceneData s) => [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)];
        final rk = keys(raw), nk = keys(net);
        // 残った場所は、安全網なしの一覧の、順を保った部分(鍵も物も同じ)。
        var j = 0;
        for (var i = 0; i < rk.length && j < nk.length; i++) {
          if (rk[i] == nk[j]) {
            expect(net.perches[j], same(raw.perches[i]));
            j++;
          }
        }
        expect(j, nk.length, reason: '$spots: 残った場所の順が変わった');
        final gone = [for (var i = 0; i < rk.length; i++) if (!nk.contains(rk[i])) i];
        // 落とした場所は島: 残った場所(浅瀬を除く)から 2.2m 以内に無い(あれば、つながって残っている)。
        for (final i in gone) {
          for (final p in net.perches) {
            if (p.kind == 'water' && raw.perches[i].kind != 'water') continue;
            expect(perchGap(raw.perches[i], p), greaterThan(kNeighborRadius),
                reason: '$spots: 落とした ${rk[i]} のすぐ隣に残った場所がある');
          }
        }
        if (gone.isNotEmpty) withDrop++;
        for (final i in gone) {
          final p = raw.perches[i];
          final what = '${rk[i].startsWith('p') ? 'plant ${p.plant}@${p.spot}' : rk[i]} ${p.what}(${p.tier})';
          often[what] = (often[what] ?? 0) + 1;
        }
        dropped += gone.length;
        droppedBase += gone.where((i) => rk[i].startsWith('g')).length;
        droppedPlant += gone.where((i) => rk[i].startsWith('p')).length;
        if (gone.length > most) {
          most = gone.length;
          mostAt
            ..clear()
            ..add('$spots: ${[for (final i in gone) rk[i]]}');
        }
      }
      expect(gardens, 1500);
      // ignore: avoid_print
      print('A7 $land: 4-plant gardens $gardens, with a drop ${(100 * withDrop / gardens).toStringAsFixed(1)}%, '
          'dropped places per garden ${(dropped / gardens).toStringAsFixed(2)} '
          '(garden ${(droppedBase / gardens).toStringAsFixed(2)} + on plants ${(droppedPlant / gardens).toStringAsFixed(2)}), '
          'per garden with a drop ${withDrop == 0 ? 0 : (dropped / withDrop).toStringAsFixed(2)}, most $most ${mostAt.join()}; '
          'most often ${(often.entries.toList()..sort((x, y) => y.value - x.value)).take(6).map((e) => '${e.key} x${e.value}').join(', ')}');
    });
  }

  // ── A5: 画面の上で ──
  testWidgets('A5: 4本植えた京都で、切り抜きは本物のアセットで、絵と同じ位置合わせ・奥から', (tester) async {
    final base = sceneOf('kyoto');
    final cat = loadCatalog('kyoto');
    final spots = assignPlantSpots(
        planted: const ['kaki', 'nanten', 'momiji', 'rice'], form: cat.form, spotOrder: cat.spotOrder);
    final s = plantedScene(base, cat, spots);
    expect(s.plants.length, 4);
    for (var i = 1; i < s.plants.length; i++) {
      expect(s.plants[i].d, lessThanOrEqualTo(s.plants[i - 1].d), reason: '奥から');
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 411.43, child: TreeScene(scene: s, birds: const [])),
        ),
      ),
    ));
    await tester.pump();
    final img = tester.getRect(find.byKey(const ValueKey('scene_image')));
    final k = img.width / s.w;
    for (final p in s.plants) {
      expect(File(p.asset).existsSync(), isTrue, reason: p.asset);
      final r = tester.getRect(find.byKey(ValueKey('scene_plant_${p.kind}')));
      expect(r.left - img.left, closeTo(p.x0 * k, 1e-6), reason: p.kind);
      expect(r.top - img.top, closeTo(p.y0 * k, 1e-6), reason: p.kind);
      expect(r.width, closeTo(p.w * k, 1e-6), reason: p.kind);
      expect(r.height, closeTo(p.h * k, 1e-6), reason: p.kind);
    }
  });

  testWidgets('A5: 4本植えたシャーロットで、切り抜きはリスとタカより下(先に描く)', (tester) async {
    final base = sceneOf('charlotte');
    final cat = loadCatalog('charlotte');
    final spots = assignPlantSpots(
        planted: const ['dogwood', 'pokeweed', 'sunflower', 'red_cedar'],
        form: cat.form,
        spotOrder: cat.spotOrder);
    final s = plantedScene(base, cat, spots);
    expect(s.plants.length, 4);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
              width: 411.43,
              child: TreeScene(scene: s, birds: const [], hasSquirrel: true, hasRaptor: true)),
        ),
      ),
    ));
    await tester.pump();
    final order = tester
        .widgetList(find.byWidgetPredicate((w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('scene_') &&
            !'${(w.key as ValueKey).value}'.startsWith('scene_plant_img_') &&
            !'${(w.key as ValueKey).value}'.startsWith('scene_plant_shadow_') &&
            !'${(w.key as ValueKey).value}'.startsWith('scene_img_') &&
            // 案B(既定オン。issue #51)の包み・前景の葉は「層の順番」の対象外(鳥の上に重なるだけ)。
            !'${(w.key as ValueKey).value}'.startsWith('scene_watercolor') &&
            !'${(w.key as ValueKey).value}'.startsWith('scene_leaves')))
        .map((w) => '${(w.key as ValueKey).value}')
        .toList();
    expect(order.first, 'scene_backdrop');
    expect(order[1], 'scene_image');
    expect(order.sublist(2, 6), [for (final p in s.plants) 'scene_plant_${p.kind}']);
    expect(order.sublist(6).toSet(), {'scene_squirrel', 'scene_hawk'});
  });
}
