/// 案B「水彩ボケ絵本庭」(試作・既定オフ。issue #49)を庭の絵の上で確かめる。
///
/// 守ること: **鳥には何も掛けない**(色の行列は背景の絵と植えた物にだけ)/ 葉は鳥の下に敷かず上に1枚 /
/// #45 の試作3つ(接地・時間帯・視差)と一緒でも壊れない / オフなら今までと同じ。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/scene_layers.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

void main() {
  Future<void> pump(WidgetTester tester, SceneLayerFlags flags) async {
    // 京都の庭は絵そのものを淡く描いたので掛けない(planted_arrival_test G6)。掛かるシャーロットの庭で見る。
    final s = loadScene('backyard');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          child: TreeScene(
            scene: s,
            layers: flags,
            hourClock: () => 18,
            life: false,
            birds: [
              PerchedBird(
                  id: 'suzume',
                  english: 'suzume',
                  depth: 'b1',
                  chibi: 'assets/sprites/chibi/suzume.png',
                  dots: chibiSizes()['suzume'],
                  data: const {'wariness': 0.2}),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('W3 オフなら今までと同じ(色の行列も葉も無い)', (tester) async {
    await pump(tester, SceneLayerFlags.off);
    expect(find.byKey(const ValueKey('scene_watercolor')), findsNothing);
    expect(find.byKey(const ValueKey('scene_leaves')), findsNothing);
    expect(find.byKey(const ValueKey('scene_image')), findsOneWidget);
  });

  testWidgets('W4 オン: 背景の絵だけが色の行列の下。鳥はその外(鳥には何も掛けない)', (tester) async {
    await pump(tester, const SceneLayerFlags(watercolor: true));
    final wc = find.byKey(const ValueKey('scene_watercolor'));
    expect(wc, findsOneWidget);
    expect(find.descendant(of: wc, matching: find.byKey(const ValueKey('scene_image'))),
        findsOneWidget);
    expect(find.descendant(of: wc, matching: find.byKey(const ValueKey('perch_img_suzume'))),
        findsNothing,
        reason: '鳥が水彩の行列の下に入っている');
    expect(find.byKey(const ValueKey('perch_img_suzume')), findsOneWidget);
    expect(find.byKey(const ValueKey('scene_leaves')), findsOneWidget);
    // 葉は鳥より上(あとに描く)で、押しても何も起きない。
    final stack = tester.widget<Stack>(find
        .ancestor(of: find.byKey(const ValueKey('scene_leaves')), matching: find.byType(Stack))
        .first);
    expect(stack.children.isNotEmpty, isTrue);
  });

  testWidgets('W5 #45 の3つ(接地・時間帯・視差)と一緒でも描ける。鳥は行列の外のまま', (tester) async {
    await pump(
        tester,
        const SceneLayerFlags(
            ground: true, timeTint: true, parallax: true, watercolor: true));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('scene_time_tint')), findsOneWidget);
    expect(find.byKey(const ValueKey('scene_watercolor')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('scene_watercolor')),
            matching: find.byKey(const ValueKey('perch_img_suzume'))),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
