/// **植えた物を庭の絵に出す**(CEO 2026-12-13「植える植物わどこだ」→ 見本 →「いいね続けて」)。
///
/// ## 受け入れ基準(PJ管理部長の依頼 2026-12-13 と CEO の言葉から)
///  P1 植えた物ごとに、植える場所①〜④の1つ。新しく植えた物は、その形(木 / 低い)の `spot_order` で
///     空いている最初の場所。**一度決まった場所は動かさない**(ほかの植物が嵐で消えても)。最大4つ。
///     覚えていなければ(引っ越しのあと)植えた順に決め直す。割り当ては端末ローカル(セーブコードは変えない)。
///  P2 庭の絵の上に、植えた物の切り抜きを**奥から**(`d` の大きい順)重ねる。鳥・リス・タカより下。
///     庭の絵と同じ拡大縮小・位置合わせ(絵の画素の座標)。
///  P3 止まれる場所 = 庭の絵の場所 − 植物の後ろに隠れる場所(`hides`)+ 植物の上の場所(`perches`)。
///     隣の計算(`kNeighborRadius`)にも入る。
///  P4 その植物を食べる鳥(`eats_plants`)は、その植物の場所を先に選ぶ(見た目だけ。`kPerchPrefs` と同じ扱い)。
///     イネ・ススキのそばの地面も、その植物の場所。
///  P5 植えた物が消えたら(嵐・取り除く)、切り抜きと止まれる場所も消える。そこにいた鳥は、
///     今の「隣へ跳ぶ」決まり(庭の中で 2.2m 以内)で移る。ほかの鳥は動かない。
///
/// ここは小さな作り物の絵と目録で決まりそのものを見る。本物の素材での約束(どの植物をどこに植えても
/// 手前の段に大きい鳥4羽・隣から隣へ全部つながる)は `planted_assets_test.dart`。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_page.dart' show gardenSceneFor;
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/planted_scene.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'planted_fixture.dart';

const _small = (w: 18, h: 16);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── P1: 植える場所の割り当て ──
  group('P1 植える場所の割り当て(assignPlantSpots)', () {
    const form = {
      'kaki': 'tree', 'ume': 'tree', 'sakura': 'tree', 'momiji': 'tree', 'pine': 'tree',
      'nanten': 'low', 'rice': 'low', 'susuki': 'low', 'camellia': 'low',
    };
    // 京都の目録と同じ順(木は奥から、低い木と草は手前から)。
    const order = {'tree': [3, 1, 2, 4], 'low': [4, 2, 3, 1]};
    Map<String, int> assign(List<String> planted, [Map<String, int> prev = const {}]) =>
        assignPlantSpots(planted: planted, previous: prev, form: form, spotOrder: order);

    test('新しく植えた物は、その形の順で空いている最初の場所', () {
      expect(assign(['kaki']), {'kaki': 3});
      expect(assign(['nanten']), {'nanten': 4});
      expect(assign(['kaki', 'ume']), {'kaki': 3, 'ume': 1});
      expect(assign(['nanten', 'rice']), {'nanten': 4, 'rice': 2});
      // 木と低い物が混ざっても、それぞれの順で空いている最初。
      expect(assign(['kaki', 'nanten', 'ume', 'rice']),
          {'kaki': 3, 'nanten': 4, 'ume': 1, 'rice': 2});
      // 木ばかり4本なら、最後の木は手前(④)にしか空きが無い。
      expect(assign(['kaki', 'ume', 'sakura', 'momiji']),
          {'kaki': 3, 'ume': 1, 'sakura': 2, 'momiji': 4});
      // 低い物ばかりなら、最後は奥(①)。
      expect(assign(['nanten', 'rice', 'susuki', 'camellia']),
          {'nanten': 4, 'rice': 2, 'susuki': 3, 'camellia': 1});
    });

    test('一度決まった場所は動かさない(ほかの植物が消えても)。空いた場所は次に植えた物が使う', () {
      var m = assign(['kaki', 'nanten', 'ume']); // kaki 3, nanten 4, ume 1
      expect(m, {'kaki': 3, 'nanten': 4, 'ume': 1});
      // kaki が嵐で倒れた: nanten と ume はそのまま。
      m = assign(['nanten', 'ume'], m);
      expect(m, {'nanten': 4, 'ume': 1});
      // 次に植えた木は、空いた③(木の順の最初)へ。
      m = assign(['nanten', 'ume', 'sakura'], m);
      expect(m, {'nanten': 4, 'ume': 1, 'sakura': 3});
      // 低い物を植えると、低い物の順で空いている最初(②)。
      m = assign(['nanten', 'ume', 'sakura', 'rice'], m);
      expect(m, {'nanten': 4, 'ume': 1, 'sakura': 3, 'rice': 2});
      // 覚えている場所は、植えた順が変わっても動かない。
      expect(assign(['rice', 'sakura', 'ume', 'nanten'], m), m);
      // 木が、低い物の順の場所(④)に覚えられていても動かさない。
      expect(assign(['kaki'], {'kaki': 4}), {'kaki': 4});
    });

    test('最大4つ。5つ目は場所なし。植えていない物の場所は忘れる', () {
      final m = assign(['kaki', 'nanten', 'ume', 'rice', 'sakura']);
      expect(m.length, 4);
      expect(m.containsKey('sakura'), isFalse);
      expect(m.values.toSet(), {1, 2, 3, 4});
      expect(assign(const [], m), isEmpty);
    });

    test('覚えていなければ(引っ越しのあと)、植えた順に決め直す', () {
      // 同じ植物でも、植えた順が違えば場所が違う(覚えていないときは植えた順だけで決まる)。
      expect(assign(['ume', 'kaki']), {'ume': 3, 'kaki': 1});
      expect(assign(['kaki', 'ume']), {'kaki': 3, 'ume': 1});
    });

    test('壊れた記録(同じ場所に2つ・範囲の外)でも落ちない。先に植えた物が残る', () {
      expect(assign(['kaki', 'ume'], {'kaki': 3, 'ume': 3}), {'kaki': 3, 'ume': 1});
      expect(assign(['kaki'], {'kaki': 9}), {'kaki': 3});
      expect(assign(['kaki'], {'kaki': 0}), {'kaki': 3});
      // 目録に形の無い物(絵の無い植物)は場所なし。ほかの物の邪魔もしない。
      expect(assign(['mystery', 'kaki']), {'kaki': 3});
    });
  });

  group('P1 庭の状態(端末ローカルに覚える)', () {
    setUp(() => putTinyCatalog('kyoto'));
    tearDown(() => PlantCatalog.putForTest('kyoto', null));

    test('植える・取り除く・嵐で、残った物の場所は動かない。閉じて開き直しても同じ', () async {
      SharedPreferences.setMockInitialValues({});
      final g = Garden(realData())..pocket.gift(10); // 場所の試験。たねは足りる前提(たねの試験は seeds_test)
      expect(g.plant('kaki'), isTrue);
      expect(g.plantSpotsByLand['kyoto'], {'kaki': 3});
      g.plant('nanten');
      g.plant('ume');
      expect(g.plantSpotsByLand['kyoto'], {'kaki': 3, 'nanten': 4, 'ume': 1});
      g.remove('kaki');
      expect(g.plantSpotsByLand['kyoto'], {'nanten': 4, 'ume': 1});
      g.plant('sakura');
      expect(g.plantSpotsByLand['kyoto'], {'nanten': 4, 'ume': 1, 'sakura': 3});
      await g.save();
      final back = Garden(realData());
      await back.restore();
      expect(back.planted, ['nanten', 'ume', 'sakura']);
      expect(back.plantSpotsByLand['kyoto'], {'nanten': 4, 'ume': 1, 'sakura': 3});
      // セーブコードには入れない(Python 側の SAVE_KEYS を変えない)。
      expect(back.toState().keys, isNot(contains('plant_spots')));
      expect('${back.toState()}', isNot(contains('sakura: 3')));
    });

    test('嵐で倒れた物は場所を返す。残った物はそのまま(catchUp)', () {
      final g = Garden(realData());
      // 残るのは植えた順の先頭(core の applyDisturbance は、全部倒れそうなら1本残す。乱数 0 なら先頭)。
      // その先頭(ume)を、木の順の最初(③)ではない①に置いておく(決め直すと③に動くので、動かないことが見える)。
      g.plant('kaki'); // ③
      g.plant('ume'); // ①
      g.remove('kaki');
      for (final p in ['nanten', 'rice', 'sakura']) {
        g.plant(p);
      }
      expect(g.planted.first, 'ume');
      expect(g.plantSpotsByLand['kyoto']!['ume'], 1);
      final before = Map.of(g.plantSpotsByLand['kyoto']!);
      g.lastSeenAt = DateTime(2026, 12, 1, 9);
      // 乱数が 0 ばかりなら、毎コマ嵐が起き、1本を残して倒れる(core の applyDisturbance)。
      g.catchUp(_ZeroRandom(), at: DateTime(2026, 12, 1, 22));
      expect(g.lastLostPlants, isNotEmpty, reason: '嵐が起きていない(試験の前提)');
      expect(g.planted.length, lessThan(4));
      final after = g.plantSpotsByLand['kyoto']!;
      expect(after.keys.toSet(), g.planted.toSet(), reason: '倒れた物の場所が残っている');
      for (final p in g.planted) {
        expect(after[p], before[p], reason: '$p の場所が動いた');
      }
    });

    test('土地を切り替えて戻ると、同じ場所に同じ物(土地ごとに覚える)', () {
      final g = Garden(realData());
      g.plant('kaki');
      g.plant('nanten');
      g.setBiome('charlotte');
      g.setBiome('kyoto');
      expect(g.planted, ['kaki', 'nanten']);
      expect(g.plantSpotsByLand['kyoto'], {'kaki': 3, 'nanten': 4});
    });

    test('引っ越しで戻した庭は、覚えていなければ植えた順に決め直す', () async {
      SharedPreferences.setMockInitialValues({});
      final from = Garden(realData());
      from.plant('ume');
      from.plant('kaki');
      // 別の端末(覚えていない)で、セーブコードの中身だけを戻す。
      final to = Garden(realData())..applyState(from.toState());
      await to.save(); // 引っ越しの画面と同じ(applyState → save)
      expect(to.plantSpotsByLand['kyoto'], {'ume': 3, 'kaki': 1});
    });

    test('目録がまだ無ければ、覚えている場所を忘れない', () {
      PlantCatalog.putForTest('kyoto', null);
      final g = Garden(realData());
      g.plantSpotsByLand['kyoto'] = {'kaki': 1};
      g.planted.add('kaki');
      expect(g.syncPlantSpots(), {'kaki': 1});
      g.remove('kaki');
      expect(g.plantSpotsByLand['kyoto'], {'kaki': 1});
    });
  });

  // ── P2・P3: 植えた物を重ねた絵 ──
  group('P2・P3 植えた物を重ねた絵(plantedScene)', () {
    final base = tinyBase();
    final cat = tinyCatalog();

    test('何も植えていない・目録が無い・別の絵から作った目録なら、土地の絵そのもの', () {
      expect(plantedScene(base, cat, const {}), same(base));
      expect(plantedScene(base, null, const {'kaki': 1}), same(base));
      final other = tinyCatalog(query: 'mode=app&cam=[9,9,9]');
      expect(catalogMatchesScene(base, other), isFalse);
      expect(plantedScene(base, other, const {'kaki': 1}), same(base));
      // 問い合わせの並びと plants= は問わない。
      expect(catalogMatchesScene(base, tinyCatalog(query: 'b=2&a=1&plants=kaki,-,-,-')), isTrue);
    });

    test('切り抜きは奥から(d の大きい順)。止まれる場所は 隠れる場所を引いて植物の場所を足す', () {
      final s = plantedScene(base, cat, const {'kaki': 1, 'nanten': 2});
      expect(s.base, base.name);
      expect(s.image, base.image);
      expect([for (final p in s.plants) p.kind], ['nanten', 'kaki'],
          reason: 'nanten(d 14)が奥、kaki(d 9)が手前');
      expect(s.plants.first.asset, 'assets/garden/plants/kyoto/nanten_2.webp');
      // kaki は庭の場所 1 を隠す。nanten は何も隠さない。
      final keys = [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)];
      expect(keys, ['g0', 'g2', 'g3', 'g4', 'pkaki@1#0', 'pkaki@1#1', 'pnanten@2#0']);
      expect(s.perches.where((p) => p.plant == 'kaki').length, 2);
      expect(s.perches.firstWhere((p) => p.plant == 'nanten').spot, 2);
      // 同じ組み合わせは同じ物(隣の一覧を作り直さない)。
      expect(plantedScene(base, cat, const {'nanten': 2, 'kaki': 1}), same(s));
    });

    test('ほかの場所の植物の後ろに隠れる植物の場所(covers)は、手前の植物があるあいだ使わない', () {
      // カキ④が立つと、ナンテン①の場所 0 が隠れる(鳥がカキの前に描かれてしまうため)。
      final alone = plantedScene(base, cat, const {'nanten': 1});
      final both = plantedScene(base, cat, const {'nanten': 1, 'kaki': 4});
      List<String> keys(GardenSceneData s) =>
          [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)];
      expect(keys(alone), contains('pnanten@1#0'));
      expect(keys(both), isNot(contains('pnanten@1#0')));
      expect(keys(both), contains('pkaki@4#0'));
      // 隠すのは手前の植物があるときだけ(①のナンテンが②の場所に植わっていれば関係ない)。
      expect(keys(plantedScene(base, cat, const {'nanten': 2, 'kaki': 4})), contains('pnanten@2#0'));
      // 読み方: 形が違えば空。
      expect(PlantCatalog.coversFromJson(null), isEmpty);
      expect(PlantCatalog.coversFromJson({'covers': 3}), isEmpty);
      expect(
          PlantCatalog.coversFromJson({
            'covers': {
              'sakura@4': {'nanten@1': [0, 2]}
            }
          }),
          {
            'sakura@4': {
              'nanten@1': {0, 2}
            }
          });
    });

    test('隣の一覧(2.2m)は植物の場所も入れて作り直す', () {
      final s = plantedScene(base, cat, const {'kaki': 1});
      expect(s.neighbors, perchNeighbors(s.perches));
      final k0 = [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)].indexOf('pkaki@1#0');
      expect(s.neighbors[k0], isNotEmpty, reason: '植物の上の場所が、庭の場所の隣になっていない');
      for (final j in s.neighbors[k0]) {
        expect(perchGap(s.perches[k0], s.perches[j]), lessThanOrEqualTo(kNeighborRadius));
      }
    });
  });

  // ── P4: その植物を食べる鳥は、その植物の場所を先に ──
  group('P4 食べる鳥の好み(見た目だけ)', () {
    final base = tinyBase();
    final s = plantedScene(base, tinyCatalog(), const {'kaki': 1});

    test('来たばかりの鳥: 食べる植物の上をいちばん先に。食べない鳥は今までの好み', () {
      for (var k = 0; k < 20; k++) {
        final j = k / 20;
        int pick(String id, Set<String> likes) => placeBirds(
            scene: s,
            scale: 1,
            bound: _small,
            birds: [SceneBird(id, 'b2', _small, j, likes: likes)])[id]!;
        // シジュウカラの好みは 餌台 → 枝 …。カキを食べるなら、カキの上が先。
        expect(s.perches[pick('shijukara', const {'kaki'})].plant, 'kaki', reason: 'ゆらぎ $j');
        expect(s.perches[pick('shijukara', const {})].kind, 'feeder', reason: 'ゆらぎ $j');
        // ヒバリ(地上性: 地面 → 平ら)でも、食べるなら植物の上が先(好みの表より前)。
        expect(s.perches[pick('hibari', const {'kaki'})].plant, 'kaki');
        expect(s.perches[pick('hibari', const {})].kind, 'ground');
        // 植えていない植物を食べても何も変わらない。
        expect(s.perches[pick('hibari', const {'ume'})].kind, 'ground');
        // 2026-12-26(issue #63): スズメ(茂み → 枝 → 平ら)は地面でなく、植えた木の枝が先。
        expect(s.perches[pick('suzume', const {})].kind, 'branch', reason: 'ゆらぎ $j');
      }
    });

    test('段が変わった鳥: 食べる植物の上へ(近い地面より先に)', () {
      final from = [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)].indexOf('g4');
      expect(s.perches[from].tier, 'b3');
      final m = placeBirds(
        scene: s,
        scale: 1,
        bound: _small,
        previous: {'suzume': from},
        birds: const [SceneBird('suzume', 'b2', _small, 0.5, likes: {'kaki'})],
      );
      expect(s.perches[m['suzume']!].plant, 'kaki');
    });

    test('種データの eats_plants から読む(イネ・ススキのそばの地面もその植物の場所)', () {
      expect(eatsPlantsOf({'eats_plants': ['rice', 'susuki']}), {'rice', 'susuki'});
      expect(eatsPlantsOf(null), isEmpty);
      expect(eatsPlantsOf({'eats_plants': null}), isEmpty);
      const ground = ScenePerch(x: 0, y: 0, tier: 'b1', dot: 6, kind: 'ground', plant: 'rice', spot: 4);
      const plain = ScenePerch(x: 0, y: 0, tier: 'b1', dot: 6, kind: 'ground');
      expect(isLikedPerch(const {'rice'}, ground), isTrue);
      expect(isLikedPerch(const {'rice'}, plain), isFalse);
      expect(isLikedPerch(const {'kaki'}, ground), isFalse);
    });
  });

  // ── P5: 植えた物が消えたら ──
  group('P5 植えた物が消えたとき(PerchHops.rebase)', () {
    final base = tinyBase();
    final cat = tinyCatalog();
    final planted = plantedScene(base, cat, const {'kaki': 1});
    int idx(GardenSceneData s, String key) =>
        [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)].indexOf(key);

    test('植物の上にいた鳥は隣(2.2m 以内)の空いた場所へ跳ぶ。ほかの鳥は動かない', () {
      final hops = PerchHops(planted);
      hops.update(scale: 1, bound: _small, birds: const [
        SceneBird('x', 'b2', _small, 0.0, likes: {'kaki'}),
        SceneBird('y', 'b2', _small, 0.99),
      ]);
      expect(planted.perches[hops.at['x']!].plant, 'kaki', reason: '前提: x はカキの上');
      final yKey = planted.perchKey(hops.at['y']!);
      final xWas = planted.perches[hops.at['x']!];
      // カキが嵐で倒れた → 土地の絵そのもの。
      final next = hops.rebase(base);
      expect(next.scene, same(base));
      final xNow = next.at['x']!;
      expect(perchGap(xWas, base.perches[xNow]), lessThanOrEqualTo(kNeighborRadius),
          reason: '隣でない場所へ跳んだ');
      expect(next.flying('x'), isTrue, reason: '跳んで降りるまでは跳んでいる途中');
      expect(next.lastRebaseHops['x']!.to, xNow);
      expect(base.perchKey(next.at['y']!), yKey, reason: 'y が動いた');
      expect(next.flying('y'), isFalse);
      // 重ならない。
      expect(birdBox(base.perches[xNow], _small, 1).hits(birdBox(base.perches[next.at['y']!], _small, 1)),
          isFalse);
      // 降りたら、同じ段の行き先を決め直して止まる。
      next.land('x');
      next.update(scale: 1, bound: _small, birds: const [
        SceneBird('x', 'b2', _small, 0.0, likes: {'kaki'}),
        SceneBird('y', 'b2', _small, 0.99),
      ]);
      expect(base.perches[next.goal['x']!].tier, 'b2');
      expect(next.goal['y'], next.at['y']);
    });

    test('新しく植えた物の後ろに隠れた場所の鳥も、隣へ跳ぶ。植えても、ほかの鳥は動かない', () {
      final hops = PerchHops(base);
      // g1 は kaki が隠す場所。
      hops.goal = {'x': idx(base, 'g1'), 'y': idx(base, 'g3')};
      hops.at.addAll({'x': idx(base, 'g1'), 'y': idx(base, 'g3')});
      hops.update(scale: 1, bound: _small, birds: const [
        SceneBird('x', 'b2', _small, 0.5),
        SceneBird('y', 'b2', _small, 0.5),
      ]);
      final next = hops.rebase(planted);
      expect(planted.perchKey(next.at['y']!), 'g3');
      expect(next.at['x'], isNot(idx(planted, 'g1')));
      expect(idx(planted, 'g1'), -1, reason: '隠れた場所は一覧に無い');
      expect(perchGap(base.perches[idx(base, 'g1')], planted.perches[next.at['x']!]),
          lessThanOrEqualTo(kNeighborRadius));
    });

    test('隣が空いていなければ、その場から消えて行き先に現れる(新しく来た鳥と同じ)', () {
      // 植物の場所から 2.2m 以内に何も無い絵(試験だけの形)。
      final far = GardenSceneData(
        name: 'far',
        image: 'far.jpg',
        w: 1080,
        h: 1350,
        air: const Color(0xFFC4D2DC),
        perches: const [
          ScenePerch(x: 900, y: 600, tier: 'b2', dot: 4, kind: 'ground', g: (x: 20, y: 0, z: 0)),
        ],
      );
      final withPlant = GardenSceneData(
        name: 'far+kaki@1',
        base: 'far',
        image: 'far.jpg',
        w: 1080,
        h: 1350,
        air: const Color(0xFFC4D2DC),
        keys: const ['g0', 'pkaki@1#0'],
        perches: const [
          ScenePerch(x: 900, y: 600, tier: 'b2', dot: 4, kind: 'ground', g: (x: 20, y: 0, z: 0)),
          ScenePerch(
              x: 100, y: 600, tier: 'b2', dot: 4, kind: 'branch', g: (x: 0, y: 1, z: 0),
              plant: 'kaki', spot: 1),
        ],
      );
      final hops = PerchHops(withPlant);
      hops.goal = {'x': 1};
      hops.at['x'] = 1;
      hops.update(scale: 1, bound: _small, birds: const [SceneBird('x', 'b2', _small, 0.5)]);
      final next = hops.rebase(far);
      expect(next.at.containsKey('x'), isFalse);
      final appeared = next.update(
          scale: 1, bound: _small, birds: const [SceneBird('x', 'b2', _small, 0.5)]);
      expect(appeared, {'x'});
      expect(next.at['x'], 0);
    });
  });

  // ── P6: 安全網(跳んで行けない場所は、そのあいだ使わない。2026-12-14 PJ管理部長)──
  group('P6 安全網(隣から隣へつながる、いちばん大きい組だけ)', () {
    final base = netBase();
    final cat = netCatalog();
    List<String> keys(GardenSceneData s) =>
        [for (var i = 0; i < s.perches.length; i++) s.perchKey(i)];

    test('largestPerchGroup: いちばん大きい組だけ。浅瀬は組の隣にあるものだけ。同じ大きさなら番号の小さい場所の組', () {
      // n2 を抜くと {n0,n1} と {n3,n4,n5} に分かれる(浅瀬 w6 は n1・n3 の隣、w7 は n5 の隣、w8 は誰の隣でもない)。
      final cut = [for (var i = 0; i < base.perches.length; i++) if (i != 2) base.perches[i]];
      // cut の番号: n0 0, n1 1, n3 2, n4 3, n5 4, w6 5, w7 6, w8 7
      expect(largestPerchGroup(cut), [2, 3, 4, 5, 6]);
      // 全部つながっていれば、だれの隣でもない浅瀬(w8)だけ落ちる。
      expect(largestPerchGroup(base.perches), [0, 1, 2, 3, 4, 5, 6, 7]);
      // 同じ大きさの組が2つ({n0,n1} と {n4,n5}): 番号の小さい場所を含む組。
      final two = [base.perches[0], base.perches[1], base.perches[4], base.perches[5]];
      expect(largestPerchGroup(two), [0, 1]);
      expect(largestPerchGroup(const []), isEmpty);
    });

    test('plantedScene: 島になった場所(植物の上・庭の場所)は落ちる。残った場所の鍵は変わらない。何も植えていなければ同じ物', () {
      expect(plantedScene(base, cat, const {}), same(base), reason: '何も植えていなければ土地の絵そのもの');
      // カキ①: n2 を隠し、カキの枝は遠くの島。いちばん大きい組は {n3,n4,n5}(+ 隣の浅瀬 w6・w7)。
      final s = plantedScene(base, cat, const {'kaki': 1});
      expect(keys(s), ['g3', 'g4', 'g5', 'g6', 'g7']);
      expect([for (final p in s.plants) p.kind], ['kaki'], reason: '切り抜きは描く(場所が使えないだけ)');
      // 安全網なしの一覧の、順を保った部分(鍵は同じ)。
      final raw = plantedScene(base, cat, const {'kaki': 1}, keepIslands: true);
      expect(keys(raw), ['g0', 'g1', 'g3', 'g4', 'g5', 'g6', 'g7', 'g8', 'pkaki@1#0']);
      expect(keys(s).every(keys(raw).contains), isTrue);
      for (final k in keys(s)) {
        expect(s.perches[keys(s).indexOf(k)], same(raw.perches[keys(raw).indexOf(k)]), reason: k);
      }
      // 残った場所は、隣から隣へ全部つながる(浅瀬を除いても)。
      final seen = <int>{0};
      final queue = [0];
      while (queue.isNotEmpty) {
        final u = queue.removeLast();
        for (final v in s.neighbors[u]) {
          if (s.perches[v].kind != 'water' && seen.add(v)) queue.add(v);
        }
      }
      expect(seen.length, s.perches.where((p) => p.kind != 'water').length);
      // ウメ③も植えると、{n0,n1,ウメ} と {n3,n4,n5} が同じ大きさ → 番号の小さい場所の組(n0 の側)。
      final both = plantedScene(base, cat, const {'kaki': 1, 'ume': 3});
      expect(keys(both), ['g0', 'g1', 'g6', 'pume@3#0']);
    });

    test('落ちた場所にいた鳥: 2.2m 以内に残った場所は無い(島だから)ので、消えて同じ段に現れる。ほかの鳥は動かない', () {
      final hops = PerchHops(base);
      hops.goal = {'x': 0, 'y': 4};
      hops.at.addAll({'x': 0, 'y': 4});
      const birds = [SceneBird('x', 'b2', _small, 0.3), SceneBird('y', 'b2', _small, 0.6)];
      hops.update(scale: 1, bound: _small, birds: birds);
      expect(hops.at, {'x': 0, 'y': 4});
      final s = plantedScene(base, cat, const {'kaki': 1}); // n0 は島になって落ちる
      final next = hops.rebase(s);
      // 島の場所から 2.2m 以内に、残った場所は1つも無い(あればつながって残っている)。
      for (final p in s.perches) {
        expect(perchGap(base.perches[0], p), greaterThan(kNeighborRadius));
      }
      expect(next.at.containsKey('x'), isFalse, reason: '隣へ跳べないので、その場から消える');
      expect(s.perchKey(next.at['y']!), 'g4', reason: 'y が動いた');
      expect(next.flying('y'), isFalse);
      final appeared = next.update(scale: 1, bound: _small, birds: birds);
      expect(appeared, {'x'}, reason: '新しく来た鳥と同じく、その場に現れる');
      expect(s.perches[next.at['x']!].tier, 'b2');
      expect(s.perches[next.at['x']!].kind, isNot('water'));
      expect(s.perchKey(next.at['y']!), 'g4');
    });
  });

  // ── P2・P5: 画面の上で ──
  group('P2・P5 画面の上で(TreeScene)', () {
    final base = tinyBase();
    final cat = tinyCatalog();

    Future<void> pump(WidgetTester tester, GardenSceneData scene, List<PerchedBird> birds,
        {bool reduce = true}) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                    width: 411.43,
                    child: TreeScene(scene: scene, birds: birds, bound: _small, life: false)),
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('切り抜きは絵と同じ位置合わせで、奥から。鳥より下に描く', (tester) async {
      final s = plantedScene(base, cat, const {'kaki': 1, 'nanten': 2});
      await pump(tester, s, const [
        PerchedBird(id: 'x', english: 'x', depth: 'b2', dots: _small, likes: {'kaki'}),
      ]);
      final img = tester.getRect(find.byKey(const ValueKey('scene_image')));
      final k = img.width / s.w; // 絵の1画素あたりの論理px
      for (final p in s.plants) {
        final r = tester.getRect(find.byKey(ValueKey('scene_plant_${p.kind}')));
        expect(r.left - img.left, closeTo(p.x0 * k, 1e-6), reason: '${p.kind} の左');
        expect(r.top - img.top, closeTo(p.y0 * k, 1e-6), reason: '${p.kind} の上');
        expect(r.width, closeTo(p.w * k, 1e-6));
        expect(r.height, closeTo(p.h * k, 1e-6));
        final im = tester.widget<Image>(find.byKey(ValueKey('scene_plant_img_${p.kind}')));
        expect(im.filterQuality, FilterQuality.medium);
        expect((im.image as AssetImage).assetName, p.asset);
      }
      // 重ねる順: 絵 → 奥の植物 → 手前の植物 → 鳥。
      final order = tester
          .widgetList(find.byWidgetPredicate((w) =>
              w.key is ValueKey &&
              ['scene_image', 'scene_plant_kaki', 'scene_plant_nanten', 'perch_x']
                  .contains((w.key as ValueKey).value)))
          .map((w) => (w.key as ValueKey).value)
          .toList();
      expect(order, ['scene_image', 'scene_plant_nanten', 'scene_plant_kaki', 'perch_x']);
      // 切り抜きは押しても何も起きない(鳥をつつく邪魔をしない)。
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('scene_plant_kaki')),
              matching: find.byType(IgnorePointer)),
          findsWidgets);
    });

    testWidgets('植えた物が消えたら切り抜きも消え、その上の鳥は隣へ跳ぶ。ほかの鳥は動かない', (tester) async {
      final log = <({String id, int from, int to})>[];
      TreeScene.debugHops = log;
      addTearDown(() => TreeScene.debugHops = null);
      final s = plantedScene(base, cat, const {'kaki': 1});
      const birds = [
        PerchedBird(id: 'x', english: 'x', depth: 'b2', dots: _small, likes: {'kaki'}),
        PerchedBird(id: 'y', english: 'y', depth: 'b3', dots: _small),
      ];
      await pump(tester, s, birds, reduce: false);
      await tester.pump(const Duration(seconds: 1));
      Offset at(String id) => tester.getTopLeft(find.byKey(ValueKey('perch_$id')));
      final x0 = at('x'), y0 = at('y');
      expect(find.byKey(const ValueKey('scene_plant_kaki')), findsOneWidget);
      // カキが消えた(嵐・取り除く)。
      await pump(tester, base, birds, reduce: false);
      expect(find.byKey(const ValueKey('scene_plant_kaki')), findsNothing);
      final seen = <Offset>{};
      for (var i = 0; i < 60 * 5; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        seen.add(at('x'));
        expect(at('y'), y0, reason: 'y が動いた');
      }
      expect(at('x'), isNot(x0), reason: 'カキの上の鳥が動いていない');
      expect(seen.length, greaterThan(3), reason: '跳んで移る(瞬間移動しない)');
      // 消えた場所からの最初の跳びは、隣(2.2m 以内)。そのあとも隣から隣へ。
      for (final h in log) {
        expect(perchGap(base.perches[h.from], base.perches[h.to]),
            lessThanOrEqualTo(kNeighborRadius));
      }
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '着いたあとも描き直している');
    });
  });

  test('gardenSceneFor: 土地の絵に、植えた物を植える場所どおりに重ねる', () {
    putTinyCatalog('kyoto');
    addTearDown(() => PlantCatalog.putForTest('kyoto', null));
    final realBase = GardenSceneData(
      name: 'satoyama',
      image: 'satoyama.jpg',
      w: 1080,
      h: 1350,
      air: const Color(0xFFC4D2DC),
      perches: tinyBase().perches,
      query: tinyBase().query,
    );
    GardenSceneData.putForTest(realBase);
    final g = Garden(realData());
    expect(gardenSceneFor(g), same(realBase), reason: '何も植えていなければ土地の絵そのもの');
    g.plant('kaki');
    final s = gardenSceneFor(g)!;
    expect(s.base, 'satoyama');
    expect([for (final p in s.plants) '${p.kind}@${p.spot}'], ['kaki@3']);
  });
}

/// 乱数が 0 ばかり(毎コマ嵐が起きる)。
class _ZeroRandom implements Random {
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0.0;
  @override
  int nextInt(int max) => 0;
}
