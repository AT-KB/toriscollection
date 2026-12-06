/// 庭の情景を **PNG に描き出す**。見た目を、端末なしで見るための道具。
///
/// ## なぜ要るか(2026-08-16)
/// 見た目の間違い(Flutter のマスコットが木に止まる、鳥が重なる)は、
/// **絵を見ないと分からない**。実機は繋がっていないことも、ロックされている
/// ことも、画面が消えることもある。それで確認を飛ばして、何度も見逃した。
///
/// 2026-12-02 から庭は**先に描いた1枚の絵+ちびドットの鳥**(設計 `2026-12-02_庭の絵をアプリに入れる_設計.md`)。
/// Pixel 6a と同じ幅・倍率(411.43 論理px × 2.625 = 1080 物理px)で描く。
///
///     flutter test test/scene_preview_test.dart
///
/// 出る場所は `build/preview/`。環境変数 `TORIS_PREVIEW_DIR` があればそこ。
/// 判定はしない(絵の良し悪しは人が見る)。描けずに落ちたらそれは不具合。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

const _dpr = 2.625; // Pixel 6a
const _width = 411.43; // 1080 物理px

String get _outDir => Platform.environment['TORIS_PREVIEW_DIR'] ?? 'build/preview';

/// 使う画像を、画面を建てる前に本物の非同期で読み込んで置き場に入れる
/// (偽の時計の中で読ませると、読み終わらずに空白で写る)。
Future<void> _preload(WidgetTester tester, Iterable<String> paths) async {
  imageCache.maximumSizeBytes = 1 << 30;
  await tester.runAsync(() async {
    for (final p in paths) {
      final done = Completer<void>();
      final stream =
          AssetImage(p).resolve(ImageConfiguration(bundle: rootBundle));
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

Future<void> _shoot(WidgetTester tester, String name, Widget scene) async {
  final key = GlobalKey();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Builder(
      builder: (context) => MediaQuery(
        // 動きは止める(跳んでいる途中を写さない)。
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(width: _width, child: scene),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  // ⚠️ `toImage` は本物の非同期。テストの偽の時計の中で待つと止まったままになる。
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
      );

  testWidgets('庭の情景を描き出す(京都: 奥4羽・中4羽・手前4羽・混ぜて4羽 / シャーロット: リスとタカ)',
      (tester) async {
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
    final kb = landBound(landIds('kyoto'), sizes);
    final cb = landBound(landIds('charlotte'), sizes);
    final shots = <String, Widget>{
      'scene_kyoto_b3_4': TreeScene(scene: kyoto, bound: kb, birds: [
        for (final id in ['enaga', 'mejiro', 'hiyodori', 'kakesu']) perch(id, 'b3')
      ]),
      'scene_kyoto_b2_4': TreeScene(scene: kyoto, bound: kb, birds: [
        for (final id in ['suzume', 'hakusekirei', 'aosagi', 'kijibato']) perch(id, 'b2')
      ]),
      'scene_kyoto_b1_4': TreeScene(scene: kyoto, bound: kb, birds: [
        for (final id in ['jou_bitaki', 'uguisu', 'isohiyodori', 'hashibuto']) perch(id, 'b1')
      ]),
      'scene_kyoto_mixed_4': TreeScene(scene: kyoto, bound: kb, birds: [
        perch('mejiro', 'b3'),
        perch('aosagi', 'b2'),
        perch('suzume', 'b1'),
        perch('hiyodori', 'b3'),
      ]),
      'scene_kyoto_empty': TreeScene(scene: kyoto, bound: kb, birds: const []),
      'scene_charlotte_mixed_4': TreeScene(
          scene: charlotte,
          bound: cb,
          hasSquirrel: true,
          hasRaptor: true,
          birds: [
            perch('northern_cardinal', 'b1'),
            perch('blue_jay', 'b2'),
            perch('american_robin', 'b2'),
            perch('cedar_waxwing', 'b3'),
          ]),
      'scene_charlotte_scared_hawk': TreeScene(
          scene: charlotte,
          bound: cb,
          hasSquirrel: true,
          hasRaptor: true,
          scare: 'hawk',
          birds: [perch('carolina_wren', 'b3'), perch('downy_woodpecker', 'b3')]),
      'scene_charlotte_scared_squirrel': TreeScene(
          scene: charlotte,
          bound: cb,
          hasSquirrel: true,
          hasRaptor: true,
          scare: 'squirrel',
          birds: [
            perch('northern_cardinal', 'b1'),
            perch('song_sparrow', 'b2'),
            perch('tufted_titmouse', 'b3'),
          ]),
    };
    for (final e in shots.entries) {
      // 1枚ずつ別の情景として建てる(前の鳥の場所を引き継がない)。
      await tester.pumpWidget(const SizedBox());
      await _shoot(tester, e.key, e.value);
    }
    for (final n in shots.keys) {
      expect(File('$_outDir/$n.png').existsSync(), isTrue, reason: '$n が描けていない');
    }
  });

  // 設計 §4「隣の場所へだけ移る」(CEO 12/06)の見本。耳を澄ますで、奥の木の鳥(カワラヒワ)が
  // 中の段 → 手前の段へ、隣から隣へ跳んで切り株まで来る。倒木には先に2羽(動かない)。
  // 跳ぶ途中(半分)と降りたところを1コマずつ `hop_kyoto_NN.png` に、鳥の四角を `hop_kyoto.json` に書く
  // (並べた1枚は人が作る。絵の良し悪しは人が見る)。
  testWidgets('耳を澄ますで、奥の木の鳥が手前の切り株まで隣から隣へ跳んでくる(跳ぶ途中を数コマ)',
      (tester) async {
    tester.view.devicePixelRatio = _dpr;
    tester.view.physicalSize = const Size(1080, 1800);
    addTearDown(tester.view.reset);
    final kyoto = sceneOf('kyoto');
    final kb = landBound(landIds('kyoto'), sizes);
    const traveler = 'kawarahiwa';
    const resting = ['mejiro', 'shijukara'];
    await _preload(tester, [
      kyoto.imageAsset,
      for (final id in [traveler, ...resting]) 'assets/sprites/chibi/$id.png',
    ]);
    final log = <({String id, int from, int to})>[];
    TreeScene.debugHops = log;
    addTearDown(() {
      TreeScene.debugHops = null;
      TreeScene.debugRandom = null;
    });
    final key = GlobalKey();
    Widget app(int seed, String depth) => MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: _width,
                  child: TreeScene(
                    key: ValueKey('hop_$seed'),
                    scene: kyoto,
                    bound: kb,
                    birds: [
                      perch(traveler, depth),
                      for (final r in resting) perch(r, 'b1'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    // 儀式の1歩(2.75秒)ごとに 奥 → 中 → 手前。そのあと着くまで。
    Future<void> walk(int seed, Future<void> Function(double t) onFrame) async {
      TreeScene.debugRandom = Random(seed);
      log.clear();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(seed, 'b3'));
      await tester.pump();
      await onFrame(0);
      var t = 0.0;
      for (final (at, depth) in [(0.5, 'b2'), (3.25, 'b1')]) {
        while (t < at) {
          await tester.pump(const Duration(microseconds: 33334));
          t += 1 / 30;
          await onFrame(t);
        }
        await tester.pumpWidget(app(seed, depth));
      }
      for (var i = 0; i < 30 * 12; i++) {
        await tester.pump(const Duration(microseconds: 33334));
        t += 1 / 30;
        await onFrame(t);
      }
    }

    // 奥の木の枝から始まり、切り株で終わる乱数の種を探す(倒木の2羽は動かない)。
    // 絵を描き直して切り株で終わる種が無くなっても、奥の枝から手前の段まで来る種で描く。
    int? chosen, fallback;
    for (var seed = 1; seed <= 60 && chosen == null; seed++) {
      await walk(seed, (_) async {});
      if (log.isEmpty) continue;
      final first = kyoto.perches[log.first.from], last = kyoto.perches[log.last.to];
      final others = log.every((h) => h.id == traveler);
      if (first.tier != 'b3' || first.kind != 'branch' || last.tier != 'b1' || !others) continue;
      fallback ??= seed;
      if (last.what == 'stump' && log.length >= 4) chosen = seed;
    }
    chosen ??= fallback;
    expect(chosen, isNotNull, reason: '奥の木から手前まで来る見本が作れない');

    // 選んだ種で、跳ぶ途中(半分)と降りたところを撮る。
    final frames = <Map<String, Object>>[];
    var shot = 0;
    var started = false;
    var hopIndex = 0;
    double? hopStart;
    var midShot = false, landShot = false;
    Future<void> capture(String label) async {
      final r = tester.getRect(find.byKey(const ValueKey('perch_img_$traveler')));
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final name = 'hop_kyoto_${(shot++).toString().padLeft(2, '0')}';
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: _dpr);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory(_outDir)..createSync(recursive: true);
        File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      frames.add({
        'file': '$name.png',
        'label': label,
        'rect': [r.left * _dpr, r.top * _dpr, r.right * _dpr, r.bottom * _dpr],
      });
    }

    await walk(chosen!, (t) async {
      if (!started) {
        started = true;
        await capture('start');
        return;
      }
      if (log.length > hopIndex) {
        // 次の跳びが始まった = 1つ前の跳びが、この刻みで降りた(まだ降りた所にいる)。
        if (hopIndex > 0 && !landShot) await capture('land $hopIndex');
        hopIndex = log.length;
        hopStart = t;
        midShot = false;
        landShot = false;
        return;
      }
      if (hopStart == null) return;
      if (!midShot && t - hopStart! >= 0.33) {
        midShot = true;
        await capture('hop $hopIndex mid-air');
      } else if (!landShot && t - hopStart! >= 0.72) {
        landShot = true;
        await capture('land $hopIndex');
      }
    });
    final hops = [
      for (final h in log)
        {
          'from': h.from,
          'to': h.to,
          'from_tier': kyoto.perches[h.from].tier,
          'to_tier': kyoto.perches[h.to].tier,
          'what': kyoto.perches[h.to].what,
          'gap_m': perchGap(kyoto.perches[h.from], kyoto.perches[h.to]),
        }
    ];
    File('$_outDir/hop_kyoto.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({'seed': chosen, 'frames': frames, 'hops': hops}));
    for (final h in hops) {
      expect(h['gap_m']! as double, lessThanOrEqualTo(kNeighborRadius));
    }
    expect(frames.length, greaterThan(4));
  });
}
