/// シャーロットの裏庭には**最初から開放型の餌台**がある(CEO 2026-12-01「シャーロットに最初から
/// 開放型の餌台」「バードフィーダーとカリスもいたよね」)。
/// **京都の庭にも同じ開放型の餌台がある**(CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)。
///
/// 受け入れ基準 P4:
///  - シャーロットは最初から開放型の餌台がある。セーブ済みの庭も、シャーロットで餌台が空なら
///    開放型にする。**かご型を置いている庭はそのまま。**
///  - リスとタカは **`feeder_chain` の結果どおりにだけ**出る(作らない)。
///
/// 受け入れ基準(京都、2026-12-13):
///  - 京都も最初から開放型の餌台がある。前の版の、餌台の無い京都のセーブも、開くと開放型になる。
///    かご型を置いている庭はそのまま。餌台は1つだけ。
///  - **京都の開放型の餌台には、リスもタカも来ない**(どちらも北アメリカの生き物。
///    `core.kChainLands`)。庭の絵にも出ず、耳を澄ます儀式でも驚かせない。
///  - 京都では、リス返しは選べない・出ない。シードの継ぎ足しは選べる。
///  - 土地を切り替えて戻っても(`feedersByLand`)、起動・引っ越しコードで戻しても
///    (`settleFeeders`)、餌台はその土地の決まりどおり。
///
/// 計算は今までの `feeder_chain` のまま(ここでは「何が置いてあるか」と、
/// 庭の絵がそれに従うことだけを見る)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/ads/ads.dart' as ads;
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/ritual.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_core/toris_core.dart' as core;

import 'garden_scene_fixture.dart' show loadScene;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _data() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// セーブ済みの庭を作って、閉じて開き直したときの庭を返す(アプリの起動と同じ `restore`)。
Future<Garden> _reopen(void Function(Garden g) setUp) async {
  SharedPreferences.setMockInitialValues({});
  final before = Garden(_data());
  setUp(before);
  await before.save();
  final after = Garden(_data());
  await after.restore();
  return after;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('土地の決まり: シャーロットも京都も開放型(かご型はそのまま)', () {
    // 京都は CEO 2026-12-13「京都にも同じフィーダー置いていいよ」から、シャーロットと同じ決まり。
    expect(Garden.kFeederLands, {'charlotte', 'kyoto'});
    for (final land in ['charlotte', 'kyoto']) {
      expect(Garden.feedersForLand(land, const []), ['feeder_open'], reason: land);
      expect(Garden.feedersForLand(land, const ['feeder_cage']), ['feeder_cage'],
          reason: land);
      expect(Garden.feedersForLand(land, const ['feeder_open']), ['feeder_open'],
          reason: land);
      // 知らない名前は置いていないのと同じ。餌台は1つだけ。
      expect(Garden.feedersForLand(land, const ['bird_bath']), ['feeder_open'],
          reason: land);
      expect(Garden.feedersForLand(land, const ['feeder_cage', 'feeder_open']),
          ['feeder_cage'], reason: land);
    }
    // 決まりの無い土地には置かない(土地を足すときに決める)。
    expect(Garden.feedersForLand('nowhere', const ['feeder_open']), isEmpty);
  });

  test('P4: シャーロットを選ぶと、最初から開放型の餌台があり、リスとタカが来ている(feeder_chain のとおり)', () {
    final g = Garden(_data()); // はじめは京都
    expect(g.feeders, isEmpty);
    g.setBiome('charlotte');
    expect(g.feeders, ['feeder_open']);
    final chain = core.resolveFeeders(g.feeders, g.planted);
    expect(chain.animals, ['gray_squirrel']);
    expect(chain.raptors, ['cooper_hawk']);
    expect(g.sceneAnimals, (squirrel: true, hawk: true));
    // 絵は計算そのものに従う(作らない)。
    expect(g.sceneAnimals.squirrel, g.chain.animals.isNotEmpty);
    expect(g.sceneAnimals.hawk, g.chain.raptors.isNotEmpty);
  });

  test('京都: はじめての庭にも開放型の餌台がある。リスもタカも来ない(CEO 2026-12-13)', () async {
    // アプリの初回起動と同じ(セーブが無い → restore の中で settleFeeders)。
    SharedPreferences.setMockInitialValues({});
    final g = Garden(_data());
    await g.restore();
    expect(g.biomeId, 'kyoto');
    expect(g.feeders, ['feeder_open']);
    // 餌台はあっても、京都にリスとタカはいない(core.kChainLands)。
    expect(g.chain.animals, isEmpty);
    expect(g.chain.raptors, isEmpty);
    expect(g.sceneAnimals, (squirrel: false, hawk: false));
    // 土地を渡さずに解けばリスが来る組み合わせ — 止めているのは土地だけ。
    expect(core.resolveFeeders(g.feeders, g.planted).animals, ['gray_squirrel']);
  });

  test('京都: 前の版のセーブ(餌台なし・開放型・かご型)を開くと、決まりどおりになる', () async {
    final none = await _reopen((g) => g.planted.add('kaki'));
    expect(none.feeders, ['feeder_open'], reason: '前の版の京都は餌台が無かった → 開放型');
    expect(none.planted, ['kaki']);
    final open = await _reopen((g) => g.setFeeder('feeder_open'));
    expect(open.feeders, ['feeder_open']);
    expect(open.sceneAnimals, (squirrel: false, hawk: false));
    final cage = await _reopen((g) => g.setFeeder('feeder_cage'));
    expect(cage.feeders, ['feeder_cage'], reason: 'かご型を置いている庭はそのまま');
    expect(cage.sceneAnimals, (squirrel: false, hawk: false));
  });

  test('京都: 耳を澄ます儀式でも、リスもタカも驚かせない(鎖が空)', () async {
    final g = await _reopen((g) => g.planted.add('kaki'));
    // garden_page.dart と同じ渡し方(`Ritual(..., chain: g.chain)`)。
    final r = Ritual(['shijukara', 'yamagara'], Random(1), chain: g.chain);
    expect(r.chain.animals, isEmpty);
    expect(r.chain.raptors, isEmpty);
    expect(r.scare, isNull);
  });

  test('京都: 今日の道具にリス返しは出ない(継ぎ足しと水浴び場だけ)。シャーロットは今までどおり', () async {
    final g = await _reopen((_) {});
    expect(ads.offeredItems(g.biomeId, g.data.birds, g.feeders),
        ['feeder', 'bird_bath']);
    for (var s = 0; s < 200; s++) {
      expect(ads.pickItem(g.biomeId, g.data.birds, g.feeders, rng: Random(s)),
          isNot('squirrel_baffle'), reason: 'seed $s');
    }
    g.setBiome('charlotte');
    expect(ads.offeredItems(g.biomeId, g.data.birds, g.feeders),
        ['feeder', 'squirrel_baffle', 'bird_bath']);
  });

  test('P4: セーブ済みのシャーロットの庭も、餌台が空なら開放型になる(前の版は起動時に片づけていた)', () async {
    final g = await _reopen((g) {
      g.biomeId = 'charlotte';
      g.planted.add('beautyberry');
    });
    expect(g.biomeId, 'charlotte');
    expect(g.planted, ['beautyberry']);
    expect(g.feeders, ['feeder_open']);
    expect(g.sceneAnimals, (squirrel: true, hawk: true));
  });

  test('P4: かご型を置いている庭はそのまま。リスは届かないので、リスもタカも来ない', () async {
    final g = await _reopen((g) {
      g.biomeId = 'charlotte';
      g.setFeeder('feeder_cage');
      g.planted.add('beautyberry');
    });
    expect(g.feeders, ['feeder_cage']);
    expect(g.chain.animals, isEmpty);
    expect(g.sceneAnimals, (squirrel: false, hawk: false));
    // ただし、地面に落ちた堅果(ホワイトオーク)にはリスが来る — feeder_chain のとおり。
    g.planted.add('white_oak');
    expect(g.chain.animals, ['gray_squirrel']);
    expect(g.sceneAnimals, (squirrel: true, hawk: true));
  });

  test('P4: 土地を切り替えて戻っても、かご型はかご型のまま(閉じて開き直しても)', () async {
    SharedPreferences.setMockInitialValues({});
    final g = Garden(_data());
    g.setBiome('charlotte');
    g.setFeeder('feeder_cage');
    g.setBiome('kyoto');
    expect(g.feeders, ['feeder_open'], reason: '京都も開放型(2026-12-13)');
    expect(g.sceneAnimals, (squirrel: false, hawk: false));
    await g.save();
    final again = Garden(_data());
    await again.restore();
    expect(again.feeders, ['feeder_open']);
    again.setBiome('charlotte');
    expect(again.feeders, ['feeder_cage'], reason: '前に置いていたかご型が戻る');
    again.setBiome('kyoto');
    expect(again.feeders, ['feeder_open'], reason: '京都の開放型も戻る');
  });

  test('京都: かご型にした庭は、シャーロットを見て戻ってもかご型のまま(feedersByLand)', () async {
    SharedPreferences.setMockInitialValues({});
    final g = Garden(_data())..settleFeeders();
    expect(g.feeders, ['feeder_open']);
    g.setFeeder('feeder_cage');
    g.setBiome('charlotte');
    expect(g.feeders, ['feeder_open'], reason: 'シャーロットは開放型から');
    expect(g.sceneAnimals, (squirrel: true, hawk: true), reason: 'シャーロットは今までどおり');
    g.setBiome('kyoto');
    expect(g.feeders, ['feeder_cage'], reason: '京都のかご型が戻る');
    // 閉じて開き直しても。
    await g.save();
    final again = Garden(_data());
    await again.restore();
    expect(again.biomeId, 'kyoto');
    expect(again.feeders, ['feeder_cage']);
    again.setBiome('charlotte');
    expect(again.feeders, ['feeder_open']);
  });

  test('京都: 前の版が覚えていた「京都は空」(feedersByLand)から戻っても、開放型になる', () async {
    // 2.1.0 までの版は、京都を見たときに feedersByLand['kyoto'] = [] を覚えていた。
    SharedPreferences.setMockInitialValues({});
    final before = Garden(_data(), biomeId: 'charlotte')..setFeeder('feeder_cage');
    before.feedersByLand['kyoto'] = [];
    await before.save();
    final g = Garden(_data());
    await g.restore();
    expect(g.biomeId, 'charlotte');
    expect(g.feeders, ['feeder_cage']);
    expect(g.feedersByLand['kyoto'], isEmpty);
    g.setBiome('kyoto');
    expect(g.feeders, ['feeder_open']);
    expect(g.chain.animals, isEmpty);
  });

  test('引っ越しコードで戻した庭にも、土地の決まりを当てはめる', () {
    final from = Garden(_data())..biomeId = 'charlotte';
    final state = from.toState(); // 餌台が空のシャーロット
    final g = Garden(_data())
      ..applyState(state)
      ..settleFeeders();
    expect(g.feeders, ['feeder_open']);
    // applyState だけでは変えない(書いたものがそのまま読み戻せる往復を崩さない)。
    final raw = Garden(_data())..applyState(state);
    expect(raw.feeders, isEmpty);
  });

  test('京都: 引っ越しコードで戻した庭(餌台が空)も、開放型になる。リスもタカも来ない', () {
    final from = Garden(_data())..planted.add('kaki'); // 餌台が空の京都(前の版)
    final state = from.toState();
    final g = Garden(_data())
      ..applyState(state)
      ..settleFeeders();
    expect(g.biomeId, 'kyoto');
    expect(g.feeders, ['feeder_open']);
    expect(g.sceneAnimals, (squirrel: false, hawk: false));
    // applyState だけでは変えない(往復を崩さない)。
    expect((Garden(_data())..applyState(state)).feeders, isEmpty);
    // かご型の京都はかご型のまま。
    final caged = Garden(_data())
      ..applyState((Garden(_data())..setFeeder('feeder_cage')).toState())
      ..settleFeeders();
    expect(caged.feeders, ['feeder_cage']);
  });

  // ── 庭の絵: リスとタカは feeder_chain が「いる」と言うときだけ描く ──
  for (final (label, land, feeder, plants, want) in [
    ('シャーロット・開放型', 'charlotte', <String>[], <String>[], true),
    ('シャーロット・かご型', 'charlotte', ['feeder_cage'], <String>[], false),
    ('京都・開放型', 'kyoto', <String>[], <String>[], false),
    // 京都に堅果の木は植えられないが、リスの食べ物が揃っても京都にはリスがいないことを見る。
    ('京都・開放型と堅果', 'kyoto', <String>[], ['white_oak'], false),
  ]) {
    testWidgets('P4: 庭の絵のリスとタカは feeder_chain どおり($label)', (tester) async {
      final g = Garden(_data(), biomeId: land);
      g.feeders.addAll(feeder);
      g.planted.addAll(plants);
      g.settleFeeders();
      // 里山の絵にはリス・タカの居場所が無いので、描かれないことだけでは京都を見たことにならない。
      // 渡す値そのもの(feeder_chain を土地を渡して解いた結果)も見る。
      expect(g.sceneAnimals, (squirrel: want, hawk: want), reason: '$label の連鎖');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            // 庭の絵は土地ごと(餌台は裏庭の絵に描き込んである。設計 2026-12-02 §5)。
            child: TreeScene(
              scene: loadScene(g.sceneName!),
              birds: const [],
              hasSquirrel: g.sceneAnimals.squirrel,
              hasRaptor: g.sceneAnimals.hawk,
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.byKey(const ValueKey('scene_squirrel')),
          want ? findsOneWidget : findsNothing, reason: 'リス');
      expect(find.byKey(const ValueKey('scene_hawk')),
          want ? findsOneWidget : findsNothing, reason: 'タカ');
      if (land == 'kyoto') {
        expect(g.feeders, ['feeder_open'], reason: '京都にも開放型の餌台(2026-12-13)');
      }
    });
  }
}
