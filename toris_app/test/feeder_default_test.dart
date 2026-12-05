/// シャーロットの裏庭には**最初から開放型の餌台**がある(CEO 2026-12-01「シャーロットに最初から
/// 開放型の餌台」「バードフィーダーとカリスもいたよね」)。京都には置かない。
///
/// 受け入れ基準 P4:
///  - シャーロットは最初から開放型の餌台がある。セーブ済みの庭も、シャーロットで餌台が空なら
///    開放型にする。**かご型を置いている庭はそのまま。**
///  - リスとタカは **`feeder_chain` の結果どおりにだけ**出る(作らない)。
///  - 京都に餌台は出ない。
///
/// 計算は今までの `feeder_chain` のまま(ここでは「何が置いてあるか」と、
/// 庭の絵がそれに従うことだけを見る)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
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

  test('土地の決まり: シャーロットは開放型(かご型はそのまま)、京都は置かない', () {
    expect(Garden.feedersForLand('charlotte', const []), ['feeder_open']);
    expect(Garden.feedersForLand('charlotte', const ['feeder_cage']), ['feeder_cage']);
    expect(Garden.feedersForLand('charlotte', const ['feeder_open']), ['feeder_open']);
    // 知らない名前は置いていないのと同じ。餌台は1つだけ。
    expect(Garden.feedersForLand('charlotte', const ['bird_bath']), ['feeder_open']);
    expect(Garden.feedersForLand('charlotte', const ['feeder_cage', 'feeder_open']),
        ['feeder_cage']);
    for (final f in [<String>[], ['feeder_open'], ['feeder_cage']]) {
      expect(Garden.feedersForLand('kyoto', f), isEmpty, reason: '京都 $f');
    }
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

  test('P4: 京都の庭には餌台もリスもタカも出ない(前の版のセーブに餌台があっても)', () async {
    final g = await _reopen((g) {
      g.setFeeder('feeder_open'); // 京都の庭に餌台を置いていた古いセーブ
    });
    expect(g.biomeId, 'kyoto');
    expect(g.feeders, isEmpty);
    expect(g.sceneAnimals, (squirrel: false, hawk: false));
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
    expect(g.feeders, isEmpty, reason: '京都には置かない');
    await g.save();
    final again = Garden(_data());
    await again.restore();
    expect(again.feeders, isEmpty);
    again.setBiome('charlotte');
    expect(again.feeders, ['feeder_cage'], reason: '前に置いていたかご型が戻る');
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

  // ── 庭の絵: リスとタカは feeder_chain が「いる」と言うときだけ描く ──
  for (final (label, land, feeder, plants, want) in [
    ('シャーロット・開放型', 'charlotte', <String>[], <String>[], true),
    ('シャーロット・かご型', 'charlotte', ['feeder_cage'], <String>[], false),
    ('京都', 'kyoto', <String>[], <String>[], false),
  ]) {
    testWidgets('P4: 庭の絵のリスとタカは feeder_chain どおり($label)', (tester) async {
      final g = Garden(_data(), biomeId: land);
      g.feeders.addAll(feeder);
      g.planted.addAll(plants);
      g.settleFeeders();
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
      if (land == 'kyoto') expect(g.feeders, isEmpty, reason: '京都に餌台は出ない');
    });
  }
}
