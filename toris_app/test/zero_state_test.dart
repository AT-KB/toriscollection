/// **ゼロ状態(まだ何もしていない人)に、何が見えてはいけないか。**
///
/// ## なぜこのファイルがあるか(2026-08-21)
/// ラジオが**会っていない鳥まで鳴らしていた**。移植で絞り込みが落ちたのが原因だが、
/// 監査も fixtures もそれを捕まえられなかった。理由は構造的:
///
///   ・台帳は Python の**公開関数**しか数えない。あの絞り込みは
///     `render_radio` の**中に直接書かれた式**だったので、載りようがなかった。
///   ・fixtures は「誰かが足したもの」しか比べない。
///
/// 個別に grep を足しても同じ形の穴はまた開く。そこで**別の角度**から張る:
/// この種の抜けは、**ほぼ必ずゼロ状態で表に出る**。
/// 何も持っていない人に「持っている人向けのもの」が見えていたら、それは抜けである。
///
/// **画面を足したら、ここに「ゼロ状態で何が無いか」を1つ足すこと。**
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/credits.dart';
import 'package:toris_app/garden/garden_page.dart' show GardenInsects, insectIconsFor;
import 'package:toris_app/garden/garden_scene.dart' show GardenSceneData;
import 'package:toris_app/garden/garden_state.dart' show Garden;
import 'package:toris_app/garden/planted_scene.dart'
    show PlantCatalog, assignPlantSpots, plantedScene;
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/radio/radio_engine.dart';
import 'package:toris_core/toris_core.dart' as core;

void main() {
  group('ゼロ状態: 何もしていない人に見えてはいけないもの', () {
    test('ラジオ: 会った鳥が0なら、鳴る鳥は0', () {
      // 掲載文 "A radio made only of birds you've met" を支えている規則。
      const pool = ['american_goldfinch', 'northern_cardinal', 'blue_jay'];
      expect(core.observedInBiome(pool, const {}), isEmpty);
      // 記録はあるが0回、も「会っていない」。
      expect(core.observedInBiome(pool, const {'blue_jay': 0}), isEmpty);
      // 1回でも会えば鳴く。
      expect(core.observedInBiome(pool, const {'blue_jay': 1}), ['blue_jay']);
    });

    test('ラジオ: 会った鳥が0なら、鳥の音量つまみは出ない', () {
      // 2026-09-22 に Birds のつまみを足したので1行足す
      // (「画面を足したらゼロ状態テストに1行」= 06_監査.md の開発部の作業規約)。
      // 鳴る鳥が0なら(上の規則)、鳴りようのないものの音量つまみを出すことになる。
      final e = RadioEngine();
      expect(e.birds, isEmpty, reason: '起動直後は顔ぶれが空');
      expect(showBirdVolume(e.birds), isFalse);
      // ⚠️ ここで見ているのは**画面が呼ぶ条件そのもの**
      // (`radio_page.dart` の `if (showBirdVolume(e.birds))`)。
      // 実際に描かれないことの確認は、SoLoud を要するので実機の手作業のまま。
    });

    test('今日の道具: 餌台が無ければ、餌台に依る道具は出ない', () {
      // 継ぎ足しは継ぎ足す先が、リス返しは守る対象(開放型)が要る。
      const birds = <String, dynamic>{};
      expect(
          core.itemIsAvailable('feeder', 'charlotte', birds,
              placedFeeders: const []),
          isFalse);
      expect(
          core.itemIsAvailable('squirrel_baffle', 'charlotte', birds,
              placedFeeders: const []),
          isFalse);
      // かご型だけでは、リス返しは意味を持たない(元からリスが来ない)。
      expect(
          core.itemIsAvailable('squirrel_baffle', 'charlotte', birds,
              placedFeeders: const ['feeder_cage']),
          isFalse);
    });

    test('今日の道具: 置いていなければ、到来にも退去にも一切効かない', () {
      // 「見なくても通常の到来確率は変わらない」(原則1)の機械的な保証。
      final fn = core.makeArrivalBonusFn(null, 'charlotte', const {});
      expect(fn('american_goldfinch'), 0.0);
      expect(core.itemDepartureBonus(null), 0.0);
      expect(core.isBaffleActive(null), isFalse);
    });

    test('餌台: 置いていなければ、リスも猛禽も来ない', () {
      final chain = core.resolveFeeders(const [], const []);
      expect(chain.animals, isEmpty);
      expect(chain.raptors, isEmpty);
    });

    // 2026-12-02 シャーロットに最初から開放型の餌台を置いた(CEO 2026-12-01)ので1行足す。
    // 2026-12-13 京都にも同じ開放型の餌台を置いた(CEO「京都にも同じフィーダー置いていいよ」)。
    // 餌台は「持っている人向け」ではなく、その土地の庭の作り。はじめての人の土地(京都)にも
    // 最初からあるが、**リスとタカは出ない**(どちらも北アメリカの生き物。`core.kChainLands`)。
    test('餌台: はじめての人の庭(京都)には、餌台はあってもリスもタカも出ない', () {
      final kyoto = Garden.feedersForLand('kyoto', const []);
      expect(kyoto, ['feeder_open']);
      final chain = core.resolveFeeders(kyoto, const [], biomeId: 'kyoto');
      expect(chain.animals, isEmpty);
      expect(chain.raptors, isEmpty);
      expect(Garden.feedersForLand('charlotte', const []), ['feeder_open']);
    });

    // 2026-11-29 本物の写真(「庭の見た目」F)を足したので2行足す。
    test('図鑑: 近くで会っていない鳥には、本物の写真を出さない', () {
      final raw = File('assets/data/photo_credits.json').readAsStringSync();
      setPhotoCreditsForTest(parsePhotoCredits(raw));
      final ids = (jsonDecode(raw) as Map).keys.map((e) => '$e').toList();
      expect(ids, isNotEmpty);
      for (final id in ids) {
        // 画面(guide_page.dart の _Entry)が呼ぶ条件そのもの。
        expect(showGuidePhoto(id, observed: false), isFalse, reason: id);
        expect(showGuidePhoto(id, observed: true), isTrue, reason: id);
      }
    });

    testWidgets('写真のクレジット: 誰にも会っていなければ、鳥の名前も写真も伏せる',
        (tester) async {
      final raw = File('assets/data/photo_credits.json').readAsStringSync();
      setPhotoCreditsForTest(parsePhotoCredits(raw));
      final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync())
              as Map)
          .cast<String, dynamic>();
      tester.view.physicalSize = const Size(1080, 60000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: PhotoCreditsPage(birds: birds, known: const {})));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Image), findsNothing,
          reason: '会っていない鳥の写真が見えている');
      for (final b in birds.values) {
        expect(find.text('${(b as Map)['english']}'), findsNothing,
            reason: '会っていない鳥の名前が見えている');
      }
    });

    // 2026-11-29 庭の虫を種名のチップからアイコンに替えた(CEO「虫は区別いらない」)。
    testWidgets('庭: 何も植えていなければ(虫が0匹なら)、虫のアイコンは出ない', (tester) async {
      expect(insectIconsFor(0), isEmpty);
      await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: GardenInsects(0))));
      expect(find.byType(Text), findsNothing);
    });

    // 2026-12-13 植えた物を庭の絵に出した(CEO「植える植物わどこだ」→「いいね続けて」)。
    test('庭: 何も植えていなければ、庭の絵に植物の切り抜きは出ない(土地の絵そのもの)', () {
      for (final (land, name) in [('kyoto', 'satoyama'), ('charlotte', 'backyard')]) {
        final base = GardenSceneData.fromJson(
            name,
            (jsonDecode(File('assets/garden/$name.json').readAsStringSync()) as Map)
                .cast<String, dynamic>());
        final cat = PlantCatalog.fromJson(
            land,
            (jsonDecode(File('assets/garden/plants/$land/plants_$land.json')
                    .readAsStringSync()) as Map)
                .cast<String, dynamic>());
        // 植えた物が無い → 割り当ても無い → 土地の絵そのもの(切り抜きも植物の場所も無い)。
        final spots = assignPlantSpots(
            planted: const [], form: cat.form, spotOrder: cat.spotOrder);
        expect(spots, isEmpty, reason: land);
        final s = plantedScene(base, cat, spots);
        expect(s, same(base), reason: land);
        expect(s.plants, isEmpty, reason: land);
        expect(s.perches.where((p) => p.plant != null), isEmpty, reason: land);
      }
    });
  });
}
