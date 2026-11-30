/// 木の情景。**鳥が重ならないこと**と、**ちびドットが物理pxの整数倍で描かれること**を見る。
///
/// ## なぜ要るか(2026-08-15)
/// 枝の上の位置を鳥ごとの乱数で決めていたため、近い値を引くと2羽が重なり、
/// どちらも読めなくなっていた(実機で Blue Jay と Song Sparrow が重なった)。
/// 直しただけでは同じことが起きるので、機械で見る。
///
/// ## ちびドット(2026-11-29 ドット絵の戦略 C・仕様 §1-2・§3-7)
///  - C2 1ドット = round(2 × 端末の倍率) 物理px(Pixel 6a は5px)。絵の大きさも位置も
///    物理pxの整数で、庭の原点が半端(左の余白 20論理px = 52.5物理px)でもそろう
///  - B10 鳥は半透明にしない / B14 奥行きは空気の色(奥10%・中5%・手前0%)で、大きさは変えない
///  - B15(C3) 各土地でいちばん絵の幅が広い4種が1本の枝に並んでも、庭の幅 320・371・400 で重ならない
///    (席は鳥ごとの絵の幅で割る。並べ方は純粋な関数 [layoutPerches] なので、ゆらぎを
///    何千通りも引いて確かめる — 画面で何度置き直しても、状態が残ってゆらぎは引き直されない)
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/tree_scene.dart';
import 'package:toris_core/toris_core.dart' show landBirds;

/// 同梱のちびドット(種 → ドット数)。PNG の見出しから読む(アプリと同じ読み方)。
Map<String, ChibiSize> _chibi() => {
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''):
              pngSize(File(f.path).readAsBytesSync())!,
    };

final Map<String, dynamic> _birdsJson =
    (jsonDecode(File('assets/data/birds.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

/// その土地で、いちばん絵の幅が広い4種。
List<String> _widestFour(String land, Map<String, ChibiSize> sizes) {
  final ids = landBirds(land, _birdsJson)
    ..sort((a, b) {
      final d = sizes[b]!.w.compareTo(sizes[a]!.w);
      return d != 0 ? d : a.compareTo(b);
    });
  return ids.take(4).toList();
}

List<PerchedBird> _fake(int n, String depth) => [
      for (var i = 0; i < n; i++)
        PerchedBird(id: 'b$i', english: 'Bird $i', depth: depth),
    ];

PerchedBird _real(String id, String depth, Map<String, ChibiSize> sizes) =>
    PerchedBird(
      id: id,
      english: id,
      depth: depth,
      chibi: 'assets/sprites/chibi/$id.png',
      dots: sizes[id],
    );

/// 情景を置く。[left] / [top] で庭の原点をわざと半端にずらせる。
Future<void> _pump(
  WidgetTester tester,
  List<PerchedBird> birds, {
  double width = 400,
  double? dpr,
  double left = 0,
  double top = 0,
  int reserveDots = 0,
}) async {
  if (dpr != null) {
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = Size(480 * dpr, 900 * dpr);
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.only(left: left, top: top),
          child: SizedBox(
              width: width,
              child: TreeScene(birds: birds, reserveDots: reserveDots)),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Rect _rect(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey('perch_img_$id')));

/// 同じ枝の鳥の区間(ドット)が重なっていないか。
void _expectNoOverlap(PerchLayout l, List<PerchInput> birds, String why) {
  final byDepth = <String, List<PerchInput>>{};
  for (final b in birds) {
    byDepth.putIfAbsent(b.depth, () => []).add(b);
  }
  for (final group in byDepth.values) {
    final xs = [
      for (final b in group) (l.spots[b.id]!.x, l.spots[b.id]!.x + b.dots.w)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i].$1, greaterThanOrEqualTo(xs[i - 1].$2),
          reason: '$why: ${xs[i - 1]} と ${xs[i]} が重なっている');
    }
  }
}

void main() {
  final sizes = _chibi();

  test('ドットの大きさは round(2 × 端末の倍率) 物理px(仕様 §1-2 の表)', () {
    expect(gardenDotPhysical(2.0), 4);
    expect(gardenDotPhysical(2.625), 5); // Pixel 6a・9a
    expect(gardenDotPhysical(2.75), 6);
    expect(gardenDotPhysical(3.0), 6);
    expect(gardenDotPhysical(0.3), 1);
  });

  // ── B15 / C3: 重ならない(並べ方の関数を、ゆらぎを変えて何千通りも回す)──
  for (final land in ['kyoto', 'charlotte']) {
    test('$land のいちばん幅の広い4種が1本の枝に並んでも、幅 320・371・400 で重ならない', () {
      final four = _widestFour(land, sizes);
      final reserve = widestFourDots(landBirds(land, _birdsJson), sizes);
      expect(reserve, four.fold(0, (a, id) => a + sizes[id]!.w));
      final rng = Random(29);
      for (final width in [320.0, 371.0, 400.0]) {
        for (final dpr in [2.625, 2.0, 2.25, 2.75, 3.0, 3.5]) {
          for (final depth in ['b3', 'b2', 'b1']) {
            for (var trial = 0; trial < 200; trial++) {
              final birds = [
                for (final id in four)
                  PerchInput(id, depth, sizes[id]!, rng.nextDouble()),
              ];
              final l = layoutPerches(
                  width: width,
                  devicePixelRatio: dpr,
                  birds: birds,
                  reserveDots: reserve);
              _expectNoOverlap(l, birds, '$land 幅$width 倍率$dpr $depth');
              // 情景の中に収まり、枝の先からはみ出さない(宙に浮かない)。
              final spec = kTreeSpecs.firstWhere((t) => t.depth == depth);
              final segs = branchDotSegments(spec, width, l.dot);
              for (final b in birds) {
                final s = l.spots[b.id]!;
                expect(s.x, greaterThanOrEqualTo(segs[0].$1),
                    reason: '$land 幅$width 倍率$dpr: ${b.id} が左の枝先から出る');
                expect(s.x + b.dots.w, lessThanOrEqualTo(segs[1].$2),
                    reason: '$land 幅$width 倍率$dpr: ${b.id} が右の枝先から出る');
                expect((s.x + b.dots.w) * l.dot, lessThanOrEqualTo(width + 1e-9));
                expect(s.y, greaterThanOrEqualTo(0), reason: '${b.id} が空の上に出る');
              }
              if (dpr == 2.625) {
                // Pixel 6a は3つの幅とも、1ドット=5物理pxのまま収まる(小さくしない)。
                expect(l.dotPhysical, 5, reason: '$land 幅$width');
              }
              expect(l.dotPhysical, greaterThanOrEqualTo(1));
            }
          }
          // 枝がまざっていても(儀式の途中)重ならない。
          for (var trial = 0; trial < 200; trial++) {
            final birds = [
              for (final id in four)
                PerchInput(id, ['b3', 'b2', 'b1'][rng.nextInt(3)], sizes[id]!,
                    rng.nextDouble()),
            ];
            _expectNoOverlap(
                layoutPerches(
                    width: width,
                    devicePixelRatio: dpr,
                    birds: birds,
                    reserveDots: reserve),
                birds,
                '$land 幅$width 倍率$dpr まぜ');
          }
        }
      }
    });
  }

  test('ドットの大きさは来ている鳥では変わらない(土地で決める)', () {
    final reserve = widestFourDots(landBirds('kyoto', _birdsJson), sizes);
    for (final width in [320.0, 371.0, 400.0]) {
      for (final dpr in [2.0, 2.625, 3.0]) {
        final one = layoutPerches(
            width: width,
            devicePixelRatio: dpr,
            reserveDots: reserve,
            birds: [PerchInput('mejiro', 'b3', sizes['mejiro']!, 0.5)]);
        final four = layoutPerches(
            width: width,
            devicePixelRatio: dpr,
            reserveDots: reserve,
            birds: [
              for (final id in _widestFour('kyoto', sizes))
                PerchInput(id, 'b3', sizes[id]!, 0.5)
            ]);
        expect(four.dotPhysical, one.dotPhysical, reason: '幅$width 倍率$dpr');
      }
    }
  });

  // ── 画面の上で(配線)──
  for (final depth in ['b3', 'b2', 'b1']) {
    for (final n in [2, 3, 4]) {
      testWidgets('$depth の枝に$n羽、重ならない(絵の無い鳥の代役でも)', (tester) async {
        final birds = _fake(n, depth);
        await _pump(tester, birds);
        final rects = [for (final b in birds) _rect(tester, b.id)]
          ..sort((a, b) => a.left.compareTo(b.left));
        for (var i = 1; i < rects.length; i++) {
          expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right - 1e-6),
              reason: '$depth に$n羽: ${i - 1}番目と$i番目が重なっている');
        }
      });
    }
  }

  for (final width in [320.0, 371.0, 400.0]) {
    testWidgets('京都の大きい4種が奥の枝に並んでも重ならない(画面・幅$width・Pixel 6a)',
        (tester) async {
      final birds = [
        for (final id in _widestFour('kyoto', sizes)) _real(id, 'b3', sizes)
      ];
      await _pump(tester, birds,
          width: width,
          dpr: 2.625,
          left: 20,
          reserveDots: widestFourDots(landBirds('kyoto', _birdsJson), sizes));
      final rects = [for (final b in birds) _rect(tester, b.id)]
        ..sort((a, b) => a.left.compareTo(b.left));
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right - 1e-6),
            reason: '幅$width: ${rects[i - 1]} と ${rects[i]}');
      }
    });
  }

  testWidgets('C2: 1ドットが整数の物理px(Pixel 6a は5px)。庭の原点が半端でも、位置も物理pxにそろう',
      (tester) async {
    const dpr = 2.625;
    final birds = [
      _real('mejiro', 'b3', sizes), // 小さい鳥 18×16
      _real('hiyodori', 'b2', sizes), // 中くらい 22×19
      _real('aosagi', 'b1', sizes), // 大きい・縦長 25×28
      _real('hashibuto', 'b3', sizes), // 大きい 25×22
    ];
    // 左の余白 20論理px = 52.5物理px、上 7.3論理px(どちらも物理pxの半端)。
    await _pump(tester, birds, width: 371.43, dpr: dpr, left: 20, top: 7.3);
    final dotPx = gardenDotPhysical(dpr);
    expect(dotPx, 5);
    double phys(double v) => v * dpr;
    void isInt(double v, String why) =>
        expect((v - v.roundToDouble()).abs(), lessThan(1e-6), reason: '$why = $v');
    for (final b in birds) {
      final r = _rect(tester, b.id);
      expect(phys(r.width), closeTo(b.dots!.w * dotPx, 1e-6), reason: '${b.id} の幅');
      expect(phys(r.height), closeTo(b.dots!.h * dotPx, 1e-6), reason: '${b.id} の高さ');
      isInt(phys(r.left), '${b.id} の左(物理px)');
      isInt(phys(r.top), '${b.id} の上(物理px)');
      // 絵は最近傍で、半透明にしない。
      final img = tester.widget<Image>(find.descendant(
          of: find.byKey(ValueKey('perch_img_${b.id}')),
          matching: find.byType(Image),
          matchRoot: true));
      expect(img.filterQuality, FilterQuality.none);
      expect(img.fit, BoxFit.fill);
    }
    // ドットの格子もそろっている(鳥どうしのずれが、ドットの整数倍)。
    final a = _rect(tester, 'mejiro'), c = _rect(tester, 'aosagi');
    isInt(phys(c.left - a.left) / dotPx, '横のずれ(ドット)');
    isInt(phys(c.top - a.top) / dotPx, '縦のずれ(ドット)');
  });

  testWidgets('B10・B14: 半透明にしない。奥は空の地平の色に10%・中5%・手前0%。大きさは枝で変えない',
      (tester) async {
    final birds = [
      _real('mejiro', 'b3', sizes),
      _real('suzume', 'b2', sizes),
      _real('enaga', 'b1', sizes),
    ];
    await _pump(tester, birds, dpr: 2.625);
    // 情景の中に、鳥を薄くするもの(Opacity・FadeTransition)が無い。
    for (final type in [Opacity, FadeTransition, AnimatedOpacity]) {
      expect(
          find.descendant(of: find.byType(TreeScene), matching: find.byType(type)),
          findsNothing,
          reason: '情景の中に $type がある(鳥が半透明になる)');
    }
    Color? tintOf(String id) => tester
        .widget<Image>(find.descendant(
            of: find.byKey(ValueKey('perch_img_$id')),
            matching: find.byType(Image),
            matchRoot: true))
        .color;
    expect(tintOf('mejiro'), kSkyHorizon.withValues(alpha: 0.10));
    expect(tintOf('suzume'), kSkyHorizon.withValues(alpha: 0.05));
    expect(tintOf('enaga'), isNull);
    // 同じ大きさの枠の鳥は、どの枝でも同じ大きさ(奥でも小さくしない)。
    for (final other in ['enaga', 'suzume']) {
      final a = _rect(tester, 'mejiro'), b = _rect(tester, other);
      expect(a.width, closeTo(b.width, 1e-9), reason: other);
      expect(a.height, closeTo(b.height, 1e-9), reason: other);
    }
    expect(airTintStrength('b3', night: true), 0.05, reason: '夜は半分');
  });

  testWidgets('奥・中・手前に分かれていれば、高さが違う', (tester) async {
    final birds = [
      const PerchedBird(id: 'far', english: 'Far', depth: 'b3'),
      const PerchedBird(id: 'mid', english: 'Mid', depth: 'b2'),
      const PerchedBird(id: 'near', english: 'Near', depth: 'b1'),
    ];
    await _pump(tester, birds);
    final tops = {for (final b in birds) b.id: _rect(tester, b.id).top};
    expect(tops['far']! < tops['mid']!, isTrue, reason: '奥ほど上にいるはず');
    expect(tops['mid']! < tops['near']!, isTrue, reason: '手前ほど下にいるはず');
  });

  testWidgets('足(絵のいちばん下の行)は枝の厚みの中にある', (tester) async {
    final birds = [
      for (final (id, d) in [('mejiro', 'b3'), ('hiyodori', 'b2'), ('aosagi', 'b1')])
        _real(id, d, sizes),
    ];
    await _pump(tester, birds, dpr: 2.625);
    final scene = tester.getRect(find.byType(TreeScene));
    for (final b in birds) {
      final spec = kTreeSpecs.firstWhere((t) => t.depth == b.depth);
      final branchTop = scene.top + spec.branchTop / 100 * kSceneHeight;
      final feet = _rect(tester, b.id).bottom;
      expect(feet, greaterThan(branchTop), reason: '${b.id} が枝から浮いている');
      expect(feet, lessThanOrEqualTo(branchTop + spec.branchH + 1),
          reason: '${b.id} が枝にめり込んでいる');
    }
  });

  // 2026-11-03 CEO「全部同じタイミングで動いている気がする」。
  // 席を枝ごとに割っていたので、1羽が枝を移ると**ほかの鳥まで横にずれた**。
  testWidgets('1羽が枝を移っても、ほかの鳥は1ピクセルも動かない', (tester) async {
    Future<Map<String, Offset>> place(List<PerchedBird> birds) async {
      await _pump(tester, birds);
      return {
        for (final b in birds)
          b.id: tester.getTopLeft(find.byKey(ValueKey('perch_${b.id}')))
      };
    }

    final before = await place(const [
      PerchedBird(id: 'a', english: 'A', depth: 'b3'),
      PerchedBird(id: 'b', english: 'B', depth: 'b3'),
      PerchedBird(id: 'c', english: 'C', depth: 'b2'),
    ]);
    // a だけが奥(b3)から中(b2)へ跳ぶ。b は b3 に1羽残り、c の枝には1羽増える。
    final after = await place(const [
      PerchedBird(id: 'a', english: 'A', depth: 'b2'),
      PerchedBird(id: 'b', english: 'B', depth: 'b3'),
      PerchedBird(id: 'c', english: 'C', depth: 'b2'),
    ]);
    expect(after['b'], before['b'], reason: '元の枝に残った鳥がずれた');
    expect(after['c'], before['c'], reason: '移った先の枝の鳥がずれた');
    expect(after['a'], isNot(before['a']), reason: '跳んだ鳥が動いていない');
  });

  testWidgets('誰も居なければ、木だけが立っている', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SizedBox(width: 400, child: TreeScene(birds: []))),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(TreeScene), findsOneWidget);
  });
}
