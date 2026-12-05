/// 試作(案B)の見え方を **PNG に描き出す**(端末なしで見るための道具。`scene_preview_test.dart` と同じ流儀)。
///
///     flutter test test/approach_preview_test.dart
///
/// 出る場所は `build/preview/`(環境変数 `TORIS_PREVIEW_DIR` があればそこ)。判定はしない
/// (光が写実の絵から浮かないか・羽がかわいいか、は人が見る。案 §4 の B-5・A-4)。描けずに落ちたらそれは不具合。
///  - approach_glow_kyoto.png      寄ってきたメジロ(中)が、こちらを向いて光っている途中
///  - approach_glow_charlotte.png  なじみのショウジョウコウカンチョウ(手前・餌台)が光っている途中
///  - approach_feathers_kyoto.png  つつきすぎて下がったスズメの羽が落ちている途中
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/approach_proto.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

const _dpr = 2.625; // Pixel 6a
const _width = 411.43; // 1080 物理px

String get _outDir => Platform.environment['TORIS_PREVIEW_DIR'] ?? 'build/preview';

Future<void> _preload(WidgetTester tester, Iterable<String> paths) async {
  imageCache.maximumSizeBytes = 1 << 30;
  await tester.runAsync(() async {
    for (final p in paths) {
      final done = Completer<void>();
      final stream = AssetImage(p).resolve(ImageConfiguration(bundle: rootBundle));
      late final ImageStreamListener l;
      l = ImageStreamListener((_, _) {
        if (!done.isCompleted) done.complete();
        stream.removeListener(l);
      }, onError: (e, _) {
        if (!done.isCompleted) done.complete();
      });
      stream.addListener(l);
      await done.future;
    }
  });
}

Future<void> _save(WidgetTester tester, GlobalKey key, String name) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _dpr);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(_outDir)..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  final sizes = chibiSizes();

  PerchedBird perch(String id, String depth) => PerchedBird(
        id: id,
        english: id,
        depth: depth,
        chibi: 'assets/sprites/chibi/$id.png',
        dots: sizes[id],
        data: (birdsJson[id] as Map).cast<String, dynamic>(),
      );

  testWidgets('試作の見え方を描き出す(光る・羽)', (tester) async {
    tester.view.devicePixelRatio = _dpr;
    tester.view.physicalSize = const Size(1080, 1800);
    addTearDown(tester.view.reset);
    final kyoto = sceneOf('kyoto'), charlotte = sceneOf('charlotte');
    await _preload(tester, [
      kyoto.imageAsset,
      charlotte.imageAsset,
      for (final id in sizes.keys) 'assets/sprites/chibi/$id.png',
      for (final a in kAnimalDots.keys) 'assets/sprites/animals/$a.png',
    ]);
    double clock() => tester.binding.clock.now().microsecondsSinceEpoch / 1e6;

    Future<void> shoot(String name, GardenSceneData scene, Map<String, String> usual,
        Map<String, double> w, Future<bool> Function(ApproachController ap) until,
        {bool hasSquirrel = false}) async {
      for (var seed = 0; seed < 60; seed++) {
        final ap = ApproachController(random: Random(seed), clock: clock, settings: ApproachSettings());
        ap.sync(usual: usual, wPrime: w);
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: _width,
                  child: TreeScene(
                    scene: scene,
                    approach: ap,
                    hasSquirrel: hasSquirrel,
                    bound: landBound(landIds(scene.name == 'satoyama' ? 'kyoto' : 'charlotte'), sizes),
                    birds: [for (final e in usual.entries) perch(e.key, e.value)],
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pump();
        if (await until(ap)) {
          await _save(tester, key, name);
          await tester.pumpWidget(const SizedBox());
          return;
        }
        await tester.pumpWidget(const SizedBox());
      }
      fail('$name: 見せたい瞬間が来なかった');
    }

    /// 光が半分くらい点いているところまで進める。
    Future<bool> untilGlow(ApproachController ap, String id) async {
      for (var i = 0; i < 4000; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byKey(ValueKey('glow_$id')).evaluate().isNotEmpty) {
          // 光が出た直後から 0.5秒(1.2秒の真ん中あたり)。
          for (var k = 0; k < 30; k++) {
            await tester.pump(const Duration(microseconds: 16667));
          }
          return true;
        }
      }
      return false;
    }

    await shoot('approach_glow_kyoto', kyoto, {'mejiro': 'b3', 'suzume': 'b1', 'enaga': 'b3'},
        {'mejiro': 0.0, 'suzume': 0.9, 'enaga': 0.95}, (ap) async {
      final ok = await untilGlow(ap, 'mejiro');
      return ok && ap.tierOf('mejiro') == 'b2';
    });
    await shoot('approach_glow_charlotte', charlotte,
        {'northern_cardinal': 'b1', 'blue_jay': 'b2', 'carolina_wren': 'b3'},
        {'northern_cardinal': 0.0, 'blue_jay': 0.95, 'carolina_wren': 0.95},
        (ap) => untilGlow(ap, 'northern_cardinal'),
        hasSquirrel: true);
    await shoot('approach_feathers_kyoto', kyoto, {'suzume': 'b1', 'mejiro': 'b3'},
        {'suzume': 1.0, 'mejiro': 0.9}, (ap) async {
      for (var i = 0; i < 40; i++) {
        await tester.tap(find.byKey(const ValueKey('perch_suzume')), warnIfMissed: false);
        await tester.pump();
        if (ap.tierOf('suzume') != 'b1') {
          // 羽が出ていれば、落ち始めて 0.8秒のところ。
          for (var k = 0; k < 48; k++) {
            await tester.pump(const Duration(microseconds: 16667));
          }
          return find.byWidgetPredicate((w) => '${w.key}'.contains('scene_feather:'))
              .evaluate()
              .isNotEmpty;
        }
        await tester.pump(const Duration(milliseconds: 400));
      }
      return false;
    });
    for (final n in ['approach_glow_kyoto', 'approach_glow_charlotte', 'approach_feathers_kyoto']) {
      expect(File('$_outDir/$n.png').existsSync(), isTrue, reason: '$n が描けていない');
    }
  });
}
