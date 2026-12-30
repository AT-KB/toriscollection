/// 「この木に来た」(CEO 2026-12-30「ちゃんと木を植えたから来た感じにしたい」)。
///
///  - G1 用のある植物の順: 来た理由の植物 → 食べる植物 → 食べる虫が付いている植物。食物網に無い植物には寄せない。
///  - G2 用のある植物が別の段にあれば、その段へ(見た目だけ)。無ければ元の段のまま。
///  - G3 庭の外から飛んでくる。「動きを減らす」・`entrances` が無いときは、その場に出る。着いたら描き直しは止まる。
///  - G4 植えたばかりの物はふわっと現れる。最初からある物・「動きを減らす」のときは、すぐ全部見える。
///  - G5 季節の姿まで描いてある植物は絵を替えるだけ(色も点も重ねない)。影まで描いてあれば楕円を足さない。
///  - G6 淡く描いた土地の絵には、案Bの色の行列を掛けない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/plant_season.dart';
import 'package:toris_app/garden/planted_scene.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_app/garden/why_came.dart';

import 'planted_fixture.dart';

const _small = (w: 18, h: 18);

GardenSceneData _with(GardenSceneData s, {String? query, List<ScenePlant>? plants}) => GardenSceneData(
    name: s.name,
    image: s.image,
    w: s.w,
    h: s.h,
    air: s.air,
    query: query ?? s.query,
    perches: s.perches,
    plants: plants ?? s.plants);

Future<void> _pump(WidgetTester tester, GardenSceneData scene, List<PerchedBird> birds,
    {bool reduce = false,
    bool gather = true,
    bool entrances = true,
    Map<String, SeasonState> seasons = const {}}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
                width: 411.43,
                child: TreeScene(
                    scene: scene,
                    birds: birds,
                    bound: _small,
                    life: false,
                    gather: gather,
                    entrances: entrances,
                    plantSeasons: seasons)),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

Offset _at(WidgetTester t, String id) => t.getTopLeft(find.byKey(ValueKey('perch_$id')));

double _opacity(WidgetTester t, String kind) =>
    t.widget<Opacity>(find.byKey(ValueKey('scene_plant_in_$kind'))).opacity;

Future<void> _settle(WidgetTester t, [int seconds = 4]) async {
  for (var i = 0; i < seconds * 60; i++) {
    await t.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  final base = tinyBase();
  final s = plantedScene(base, tinyCatalog(), const {'kaki': 1, 'nanten': 2});
  const x = PerchedBird(id: 'x', english: 'x', depth: 'b2', dots: _small, likes: {'kaki'});

  test('G1 用のある植物の順。つながりの無い植物には寄せない', () {
    ScenePerch on(String kind) => s.perches.firstWhere((p) => p.plant == kind);
    SceneBird b({Set<String> likes = const {}, Set<String> visits = const {}, String? why}) =>
        SceneBird('hibari', 'b2', _small, 0.5, likes: likes, visits: visits, why: why);
    expect(plantRank(b(why: 'nanten', likes: {'kaki', 'nanten'}), on('nanten')), 0);
    expect(plantRank(b(why: 'nanten', likes: {'kaki', 'nanten'}), on('kaki')), 1);
    expect(plantRank(b(visits: {'kaki'}), on('kaki')), 2);
    expect(plantRank(b(visits: {'kaki'}), on('nanten')), isNull);
    expect(plantRank(b(likes: {'kaki'}), base.perches.first), isNull);

    String? pick(SceneBird bird) => s
        .perches[placeBirds(scene: s, scale: 1, bound: _small, birds: [bird])['hibari']!].plant;
    for (var k = 0; k < 20; k++) {
      final j = k / 20;
      SceneBird at({Set<String> likes = const {}, Set<String> visits = const {}, String? why}) =>
          SceneBird('hibari', 'b2', _small, j, likes: likes, visits: visits, why: why);
      expect(pick(at(likes: {'kaki', 'nanten'}, why: 'nanten')), 'nanten', reason: 'ゆらぎ $j');
      expect(pick(at(likes: {'kaki'}, visits: {'nanten'})), 'kaki', reason: 'ゆらぎ $j');
      expect(pick(at(visits: {'nanten'})), 'nanten', reason: 'ゆらぎ $j');
      expect(pick(at()), isNull, reason: 'ヒバリは地面(ゆらぎ $j)');
    }
  });

  test('G2 用のある植物が別の段にあれば、その段へ。無ければ元の段のまま', () {
    // 小さな絵の植物はどれも中の段(b2)。
    SceneBird b(String tier, {Set<String> likes = const {}, Set<String> visits = const {}}) =>
        SceneBird('x', tier, _small, 0.5, likes: likes, visits: visits);
    expect(plantTierOf(s, b('b3', likes: {'kaki'})), 'b2');
    expect(plantTierOf(s, b('b1', visits: {'nanten'})), 'b2');
    expect(plantTierOf(s, b('b3')), 'b3');
    expect(plantTierOf(s, b('b3', likes: {'ume'})), 'b3', reason: '植えていない植物');
    expect(plantTierOf(base, b('b3', likes: {'kaki'})), 'b3', reason: '何も植えていない庭');
  });

  testWidgets('G3 来た鳥は庭の外から飛んできて、着いたら止まる。前からいる鳥は動かない', (tester) async {
    const y = PerchedBird(id: 'y', english: 'y', depth: 'b3', dots: _small);
    await _pump(tester, s, const [y]);
    final y0 = _at(tester, 'y');
    expect(y0.dx, greaterThan(0), reason: '庭を開いた時にもういる鳥は、その場に居る');
    await _pump(tester, s, const [y, x]);
    await tester.pump(const Duration(milliseconds: 40));
    expect(_at(tester, 'x').dx, lessThan(0), reason: '左の外から');
    final xs = <double>[];
    for (var i = 0; i < 60 * 3; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      xs.add(_at(tester, 'x').dx);
      expect(_at(tester, 'y'), y0, reason: 'y が動いた');
    }
    expect(xs.toSet().length, greaterThan(10), reason: '飛んでくる途中が見える');
    // 着いた所はカキの場所(y は奥の段のまま)。
    final there = _at(tester, 'x');
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '着いたあとも描き直している');
    // 組み直しても動かない。
    await _pump(tester, s, const [y, x]);
    expect(_at(tester, 'x'), there);
  });

  testWidgets('G3 「動きを減らす」・entrances なしなら、その場に出る', (tester) async {
    for (final o in [(reduce: true, entrances: true), (reduce: false, entrances: false)]) {
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, s, const [], reduce: o.reduce, entrances: o.entrances);
      await _pump(tester, s, const [x], reduce: o.reduce, entrances: o.entrances);
      final there = _at(tester, 'x');
      expect(there.dx, greaterThan(0));
      await _settle(tester, 2);
      expect(_at(tester, 'x'), there, reason: '$o');
    }
  });

  testWidgets('G4 植えたばかりの物はふわっと現れる。最初からある物はすぐ全部見える', (tester) async {
    final one = plantedScene(base, tinyCatalog(), const {'kaki': 1});
    await _pump(tester, one, const []);
    expect(_opacity(tester, 'kaki'), 1);
    await _pump(tester, s, const []);
    expect(_opacity(tester, 'kaki'), 1, reason: '前からある物');
    expect(_opacity(tester, 'nanten'), lessThan(0.2));
    final seen = <double>[];
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      seen.add(_opacity(tester, 'nanten'));
    }
    expect(seen.any((v) => v > 0.2 && v < 0.8), isTrue);
    expect(seen.last, 1);
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThanOrEqualTo(seen[i - 1]), reason: '戻らない');
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('G4 「動きを減らす」なら、植えた物はすぐ出る', (tester) async {
    await _pump(tester, base, const [], reduce: true);
    await _pump(tester, s, const [], reduce: true);
    expect(_opacity(tester, 'kaki'), 1);
    expect(_opacity(tester, 'nanten'), 1);
  });

  testWidgets('G5 季節の姿まで描いてある植物は絵を替えるだけ。影まで描いてあれば楕円を足さない', (tester) async {
    ScenePlant drawn(ScenePlant p) => ScenePlant(
        kind: p.kind,
        spot: p.spot,
        asset: p.asset,
        x0: p.x0,
        y0: p.y0,
        w: p.w,
        h: p.h,
        d: p.d,
        states: const {'fruitBare': 'assets/x_bare.webp'},
        grounded: true);
    final d = _with(s, plants: [for (final p in s.plants) p.kind == 'kaki' ? drawn(p) : p]);
    String shown() => (tester
            .widget<Image>(find.byKey(const ValueKey('scene_plant_img_kaki')))
            .image as AssetImage)
        .assetName;
    await _pump(tester, d, const [], reduce: true, seasons: const {'kaki': SeasonState.fruitBare});
    expect(shown(), 'assets/x_bare.webp');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('scene_plant_kaki')), matching: find.byType(ColorFiltered)),
        findsNothing);
    expect(find.byKey(const ValueKey('scene_plant_shadow_kaki')), findsNothing);
    // 描いていない姿は、ふだんの姿のまま(やはり何も重ねない)。
    await _pump(tester, d, const [], reduce: true, seasons: const {'kaki': SeasonState.dormant});
    expect(shown(), d.plants.firstWhere((p) => p.kind == 'kaki').asset);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('scene_plant_kaki')), matching: find.byType(ColorFiltered)),
        findsNothing);
  });

  testWidgets('G6 淡く描いた土地の絵には、案Bの色の行列を掛けない', (tester) async {
    expect(base.pale, isFalse);
    final pale = _with(base, query: '${base.query}&pale=1');
    expect(pale.pale, isTrue);
    await _pump(tester, base, const [], reduce: true);
    expect(find.byKey(const ValueKey('scene_watercolor')), findsOneWidget);
    await _pump(tester, pale, const [], reduce: true);
    expect(find.byKey(const ValueKey('scene_watercolor')), findsNothing);
    expect(find.byKey(const ValueKey('scene_leaves')), findsNothing);
  });

  test('G7 「なぜ来たか」の文が言う植物は、必ず寄る植物に入っている(京都の全部の鳥 × 本物寄りの4種)', () {
    final data = realData();
    final g = Garden(data)..biomeId = 'kyoto';
    g.planted.addAll(['kaki', 'momiji', 'nanten', 'pine']);
    var direct = 0, viaInsect = 0;
    for (final id in data.birds.keys) {
      final why = whyLink(g, id), visits = insectPlantsOf(g, id);
      final likes = eatsPlantsOf(data.birds[id] as Map<String, dynamic>?);
      expect(visits.difference(g.planted.toSet()), isEmpty, reason: '$id: 植えていない植物');
      if (why == null) {
        expect(visits, isEmpty, reason: '$id: 文は何も言わないのに寄る');
        continue;
      }
      if (why.viaInsect) {
        viaInsect++;
        expect(visits, contains(why.plantId), reason: id);
      } else {
        direct++;
        expect(likes, contains(why.plantId), reason: id);
      }
    }
    expect(direct, greaterThan(0));
    expect(viaInsect, greaterThan(0));
  });
}
