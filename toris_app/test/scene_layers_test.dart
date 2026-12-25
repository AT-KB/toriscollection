/// 庭の層の試作(接地・時間帯・視差)。issue #45。
///
/// 守ること:
///  1. **既定は全部オフ**。何も指定しなければ、影・色・ゆれは今までと同じ(= 庭は1画素も変わらない)
///  2. 時間帯は純粋な関数(境目・色)。昼は絵に何も掛けない
///  3. 視差のゆれは物理pxの整数で、奥(b3)は動かない。止めれば0に戻り、止まっている間は描き直しを頼まない
///  4. 接地のフラグを入れたときだけ、枝の上の鳥に薄い影が付く(平らな面の影はどちらでも付く)
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/scene_layers.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'package:toris_app/garden/planted_scene.dart' show plantedScene;

import 'garden_scene_fixture.dart';
import 'planted_fixture.dart' show loadCatalog;

Future<void> _pump(WidgetTester tester, GardenSceneData scene,
    List<PerchedBird> birds, SceneLayerFlags? flags,
    {int? hour}) async {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(900 * 2.625, 1400 * 2.625);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 411.43,
              child: TreeScene(
                scene: scene,
                birds: birds,
                layers: flags,
                hour: hour,
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sizes = chibiSizes();
  PerchedBird bird(String id, String depth) => PerchedBird(
        id: id,
        english: id,
        depth: depth,
        chibi: 'assets/sprites/chibi/$id.png',
        dots: sizes[id],
      );

  group('フラグ', () {
    test('既定(指定なし)は全部オフ', () {
      expect(sceneLayerFlags, SceneLayerFlags.off);
      expect(SceneLayerFlags.off.any, isFalse);
    });
    test('読み方: 個別・all・知らない語は無視', () {
      expect(SceneLayerFlags.parse(''), SceneLayerFlags.off);
      expect(SceneLayerFlags.parse('grounding, daypart'),
          const SceneLayerFlags(grounding: true, daypart: true));
      expect(SceneLayerFlags.parse('ALL'), SceneLayerFlags.all);
      expect(SceneLayerFlags.parse('foo'), SceneLayerFlags.off);
    });
  });

  group('時間帯', () {
    test('境目: 朝5〜8・昼9〜15・夕16〜18・夜19〜4', () {
      expect(dayPartOf(4), DayPart.night);
      expect(dayPartOf(5), DayPart.dawn);
      expect(dayPartOf(8), DayPart.dawn);
      expect(dayPartOf(9), DayPart.day);
      expect(dayPartOf(15), DayPart.day);
      expect(dayPartOf(16), DayPart.dusk);
      expect(dayPartOf(18), DayPart.dusk);
      expect(dayPartOf(19), DayPart.night);
      expect(dayPartOf(0), DayPart.night);
    });
    test('昼は絵に何も掛けない・鳥にも重ねない。夜でも暗くしすぎない', () {
      expect(sceneModulate(DayPart.day), isNull);
      expect(birdDaypartTint(DayPart.day), isNull);
      expect(birdDaypartTint(DayPart.dawn), isNull);
      final n = sceneModulate(DayPart.night)!;
      // 掛ける色の各成分が 0.45 以上(真っ暗にしない)
      expect(n.r, greaterThan(0.45));
      expect(n.g, greaterThan(0.45));
      expect(n.b, greaterThan(0.45));
      // 鳥に重ねる色は薄い(斑紋を潰さない)。
      expect(birdDaypartTint(DayPart.night)!.a, lessThanOrEqualTo(0.15));
      expect(birdDaypartTint(DayPart.dusk)!.a, lessThanOrEqualTo(0.15));
    });
  });

  group('視差のゆれ', () {
    test('物理pxの整数・奥は0・手前ほど大きい・幅を超えない', () {
      for (var t = 0.0; t < 40; t += 0.1) {
        expect(swayPhysicalPx(t, 'b3', 2.625), 0);
        final b1 = swayPhysicalPx(t, 'b1', 2.625);
        final b2 = swayPhysicalPx(t, 'b2', 2.625);
        expect(b1.abs(), lessThanOrEqualTo((2 * 2.625).ceil()));
        expect(b2.abs(), lessThanOrEqualTo((1 * 2.625).ceil()));
      }
    });
    testWidgets('止めている間は時計が無く、描き直しも頼まない', (tester) async {
      final s = SceneSway(dpr: 2.625);
      addTearDown(s.dispose);
      SceneSway.debugRedraws = 0;
      expect(s.running, isFalse);
      await tester.pump(const Duration(seconds: 5));
      expect(SceneSway.debugRedraws, 0);
      s.setRunning(true);
      await tester.pump(const Duration(seconds: 5));
      expect(SceneSway.debugRedraws, greaterThan(0));
      // 毎秒10回まで(5秒で50回以内)。
      expect(SceneSway.debugRedraws, lessThanOrEqualTo(50));
      s.setRunning(false);
      expect(s.running, isFalse);
      expect(s.offsetPx('b1'), 0);
      final n = SceneSway.debugRedraws;
      await tester.pump(const Duration(seconds: 5));
      expect(SceneSway.debugRedraws, n);
    });
  });

  group('情景の上で', () {
    final kyoto = loadScene('satoyama');
    final b1 = [
      for (final id in ['suzume', 'hakusekirei']) bird(id, 'b1')
    ];

    testWidgets('指定なし = 今までどおり(接地の影も色も無い)', (tester) async {
      await _pump(tester, kyoto, b1, null,
          hour: 22);
      expect(find.byKey(const ValueKey('contact_suzume')), findsNothing);
      final img = tester.widget<Image>(find.byKey(const ValueKey('scene_image')));
      expect(img.color, isNull);
      expect(img.colorBlendMode, isNull);
    });

    testWidgets('時間帯: 夜は絵に色が掛かり、昼は掛からない', (tester) async {
      const f = SceneLayerFlags(daypart: true);
      await _pump(tester, kyoto, b1, f, hour: 22);
      var img = tester.widget<Image>(find.byKey(const ValueKey('scene_image')));
      expect(img.color, sceneModulate(DayPart.night));
      expect(img.colorBlendMode, BlendMode.modulate);
      await _pump(tester, kyoto, b1, f, hour: 12);
      img = tester.widget<Image>(find.byKey(const ValueKey('scene_image')));
      expect(img.color, isNull);
    });

    testWidgets('接地: 枝の上の鳥にだけ、フラグを入れたとき薄い影が付く(植えた木の枝)', (tester) async {
      final s = plantedScene(kyoto, loadCatalog('kyoto'), const {'kaki': 2});
      final birds = [bird('mejiro', 'b2')];
      await _pump(tester, s, birds, null);
      expect(find.byKey(const ValueKey('contact_mejiro')), findsNothing);
      expect(find.byKey(const ValueKey('shadow_mejiro')), findsNothing);
      await _pump(tester, s, birds, const SceneLayerFlags(grounding: true));
      expect(find.byKey(const ValueKey('contact_mejiro')), findsOneWidget);
      // 鳥の絵の足元(下端)の近くにある。
      final bird0 = tester.getRect(find.byKey(const ValueKey('perch_img_mejiro')));
      final sh = tester.getRect(find.byKey(const ValueKey('contact_mejiro')));
      expect((sh.center.dy - bird0.bottom).abs(), lessThan(1.0));
      expect(sh.width, lessThan(bird0.width));
    });

    testWidgets('接地: 手前の平らな面の影は今までどおり(重ねない)', (tester) async {
      // 手前(b1)は平らな面 → 今の影(shadow_)。接地のフラグを入れても、そこに薄い影は重ねない。
      const f = SceneLayerFlags(grounding: true);
      await _pump(tester, kyoto, b1, f);
      expect(find.byKey(const ValueKey('shadow_suzume')), findsOneWidget);
      expect(find.byKey(const ValueKey('contact_suzume')), findsNothing);
    });
  });
}
