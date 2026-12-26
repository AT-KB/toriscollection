/// 庭の情景 — **先に描いた1枚の絵**と、その上の**ちびドットの鳥**
/// (設計 `2026-12-02_庭の絵をアプリに入れる_設計.md` §3・§4、受け入れ §6)。
///
/// ## なぜ要るか
/// 2026-08-15 に、鳥の位置を乱数で決めていて2羽が重なり、どちらも読めなくなった(実機で
/// Blue Jay と Song Sparrow)。2026-11-03 には、1羽が枝を移るとほかの鳥まで横にずれていた
/// (CEO「全部同じタイミングで動いている」)。絵が1枚の絵に替わっても、この2つは同じように起きうる。
/// 置き方は純粋な関数 [placeBirds] なので、ゆらぎと来る鳥の組み合わせを何千通りも回して確かめる。
///
/// 見ること(受け入れ §6):
///  1. 京都とシャーロットで、それぞれの絵が幅いっぱい(最大 560 論理px・真ん中)に出る。時刻で絵を変えない
///  2. 1ドットが整数の物理px。位置も物理pxにそろう
///  3. 4羽まで、どの段でも重ならない(幅 320・371・411・480、倍率 2.625・3.0)。1羽が移ってもほかは動かない
///  4. 鳥は不透明。奥10%・中5%・手前0%の空気の色(絵の霞の色へ)
///  5. 影は平らな面の上だけ。枝の上の鳥には影が無い
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/planted_scene.dart' show plantedScene;
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';
import 'planted_fixture.dart' show loadCatalog;

const _widths = [320.0, 371.0, 411.0, 480.0];
const _dprs = [2.625, 3.0];
const _tiers = ['b1', 'b2', 'b3'];
const _lands = ['kyoto', 'charlotte'];

/// 置いた鳥どうしが、1ドットのすき間込みで重なっていないか。
void _expectNoOverlap(GardenSceneData scene, double scale,
    Map<String, int> placed, Map<String, ChibiSize> sizes, String why) {
  final ids = placed.keys.toList()..sort();
  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      final a = birdBox(scene.perches[placed[ids[i]]!], sizes[ids[i]]!, scale);
      final b = birdBox(scene.perches[placed[ids[j]]!], sizes[ids[j]]!, scale);
      expect(a.hits(b), isFalse,
          reason: '$why: ${ids[i]} $a と ${ids[j]} $b が重なる');
    }
  }
}

/// 置いた鳥が、リス・タカの居場所(anchors 4か所)と1ドットのすき間込みで重なっていないか。
void _expectClearOfAnimals(GardenSceneData scene, double scale,
    Map<String, int> placed, Map<String, ChibiSize> sizes, String why) {
  final animals = anchorBoxes(scene, scale);
  for (final e in placed.entries) {
    final b = birdBox(scene.perches[e.value], sizes[e.key]!, scale);
    for (final a in animals) {
      expect(b.hits(a), isFalse, reason: '$why: ${e.key} $b がリス・タカの居場所 $a に重なる');
    }
  }
}

/// 情景を置く。[left] / [top] で原点をわざと半端にずらせる。動きは止める(D9 の入口)。
Future<void> _pump(
  WidgetTester tester,
  GardenSceneData? scene,
  List<PerchedBird> birds, {
  double width = 411.43,
  double? dpr,
  double left = 0,
  double top = 0,
  bool reduce = true,
  bool hasSquirrel = false,
  bool hasRaptor = false,
  String? scare,
  ChibiSize bound = kChibiFallback,
  // 置き場所を見る試験は、鳥のそぶり(1ドットのずれ)を止めて測る。そぶりは scene_life_test.dart で見る。
  bool life = false,
  Set<String> singing = const {},
}) async {
  if (dpr != null) {
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = Size(900 * dpr, 1400 * dpr);
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.only(left: left, top: top),
              child: SizedBox(
                width: width,
                child: TreeScene(
                  scene: scene,
                  birds: birds,
                  bound: bound,
                  hasSquirrel: hasSquirrel,
                  hasRaptor: hasRaptor,
                  scare: scare,
                  life: life,
                  singing: singing,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

PerchedBird _real(String id, String depth, Map<String, ChibiSize> sizes) =>
    PerchedBird(
      id: id,
      english: id,
      depth: depth,
      chibi: 'assets/sprites/chibi/$id.png',
      dots: sizes[id],
    );

Rect _rect(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey('perch_img_$id')));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sizes = chibiSizes();

  // ── 絵と一覧(アセット)──
  test('土地ごとに絵と一覧がある(京都 = 里山、シャーロット = 裏庭)。形式は設計 §2 のとおり', () {
    expect(kSceneOfBiome, {'kyoto': 'satoyama', 'charlotte': 'backyard'});
    for (final land in _lands) {
      final s = sceneOf(land);
      expect(File('assets/garden/${s.image}').existsSync(), isTrue, reason: s.image);
      expect((s.w, s.h), (1080, 1350), reason: land);
      expect(s.perches, isNotEmpty);
      for (final p in s.perches) {
        expect(_tiers, contains(p.tier));
        expect(['branch', 'shrub', 'flat', 'ground', 'water', 'feeder'], contains(p.kind));
        // 1ドット: b1=6・b2=5・b3=4(絵の幅 1080 のとき)。
        expect(p.dot, {'b1': 6, 'b2': 5, 'b3': 4}[p.tier], reason: '$land ${p.what}');
        expect(p.x, inInclusiveRange(0, s.w));
        expect(p.y, inInclusiveRange(0, s.h));
        // 枝の上は平らな面ではない(影を描かない)。
        if (p.kind == 'branch') expect(p.surface, isFalse);
      }
    }
    // リスとタカの居場所はシャーロットの裏庭だけ。
    expect(sceneOf('charlotte').anchors.keys.toSet(),
        {'squirrel', 'squirrel_near', 'hawk', 'hawk_near'});
    expect(sceneOf('kyoto').anchors, isEmpty);
  });

  test('§6-1: 絵は土地だけで決まり、時刻・季節を見ない(朝昼夜・季節の絵は作らない)', () {
    for (final f in ['lib/garden/tree_scene.dart', 'lib/garden/garden_scene.dart']) {
      final src = File(f).readAsStringSync();
      expect(src.contains('DateTime'), isFalse, reason: '$f が時刻を見ている');
      expect(src.contains('.month'), isFalse, reason: '$f が月を見ている');
    }
  });

  test('読み込み中に埋める色は json の bg(絵の平均色。render.py が書く)。#rrggbb の形', () {
    final hex = RegExp(r'^#[0-9a-fA-F]{6}$');
    for (final land in _lands) {
      final s = sceneOf(land);
      final raw = (jsonDecode(File('assets/garden/${s.name}.json').readAsStringSync()) as Map);
      expect(raw['bg'], isA<String>(), reason: '${s.name}.json に bg が無い');
      expect(hex.hasMatch('${raw['bg']}'), isTrue, reason: '${s.name}.json の bg = ${raw['bg']}');
      final v = int.parse('${raw['bg']}'.substring(1), radix: 16);
      expect(s.bg, Color(0xFF000000 | v), reason: 'アプリは bg をそのまま使う');
    }
  });

  test('一覧のどの場所でも、その土地のいちばん大きい絵が絵の中に収まる(全部の幅・倍率で)', () {
    for (final land in _lands) {
      final s = sceneOf(land);
      final bound = landBound(landIds(land), sizes);
      for (final (width, dpr) in [
        (s.w / 2.625, 2.625), // 絵の画素そのまま(Pixel 6a)
        for (final w in _widths) for (final d in _dprs) (w, d),
      ]) {
        final scale = sceneScale(s, width, dpr);
        final wp = width * dpr, hp = wp * s.h / s.w;
        for (final p in s.perches) {
          final b = birdBox(p, bound, scale);
          final why = '$land ${p.what}(${p.x}, ${p.y}) 幅$width 倍率$dpr: $b';
          expect(b.left, greaterThanOrEqualTo(0), reason: '左にはみ出す $why');
          expect(b.top, greaterThanOrEqualTo(0), reason: '上にはみ出す $why');
          expect(b.right, lessThanOrEqualTo(wp + 1e-9), reason: '右にはみ出す $why');
          expect(b.bottom, lessThanOrEqualTo(hp + 1e-9), reason: '下にはみ出す $why');
        }
      }
    }
  });

  test('§6-2: 1ドット = max(1, round(dot × 情景の物理px幅 / 1080))。Pixel 6a は b1=6・b2=5・b3=4', () {
    final s = sceneOf('kyoto');
    final px6a = sceneScale(s, 1080 / 2.625, 2.625);
    expect(px6a, closeTo(1.0, 1e-9));
    expect([6, 5, 4].map((d) => perchDotPhysical(d, px6a)), [6, 5, 4]);
    // 幅320・倍率2.625(840物理px): 4.67→5、3.89→4、3.11→3。
    final small = sceneScale(s, 320, 2.625);
    expect([6, 5, 4].map((d) => perchDotPhysical(d, small)), [5, 4, 3]);
    expect(perchDotPhysical(4, 0.01), 1, reason: 'いちばん小さくても1');
  });

  // ── §6-3: 重ならない(純粋な関数を何千通りも回す)──
  for (final land in _lands) {
    test('§6-3: $land のいちばん大きい4羽が、どの段でも重ならずに置ける(幅320・371・411・480、倍率2.625・3.0)',
        () {
      final scene = sceneOf(land);
      final four = biggestFour(land, sizes);
      final bound = landBound(landIds(land), sizes);
      final rng = Random(29);
      for (final width in _widths) {
        for (final dpr in _dprs) {
          final scale = sceneScale(scene, width, dpr);
          for (final tier in _tiers) {
            for (var trial = 0; trial < 12; trial++) {
              final placed = placeBirds(
                scene: scene,
                scale: scale,
                bound: bound,
                birds: [
                  for (final id in four)
                    SceneBird(id, tier, sizes[id]!, rng.nextDouble()),
                ],
              );
              final why = '$land 幅$width 倍率$dpr $tier';
              expect(placed.length, 4, reason: '$why: 置けなかった鳥がいる');
              for (final e in placed.entries) {
                final p = scene.perches[e.value];
                expect(p.tier, tier, reason: '$why: ${e.key} が別の段');
                expect(canPerch(e.key, p), isTrue,
                    reason: '$why: ${e.key} が ${p.kind} に(池はアオサギだけ)');
              }
              _expectNoOverlap(scene, scale, placed, sizes, why);
              _expectClearOfAnimals(scene, scale, placed, sizes, why);
            }
          }
        }
      }
    });

    test('§6-3: $land で来る・帰る・段を移る・つつく を固定の乱数で多数回しても、重ならず、動いた鳥のほかは動かない',
        () {
      final scene = sceneOf(land);
      final ids = landIds(land);
      // 大きい鳥を多めに混ぜる(重なりやすい組み合わせを多く試す)。
      final pool = [...biggestFour(land, sizes), ...biggestFour(land, sizes), ...ids];
      final bound = landBound(ids, sizes);
      final rng = Random(1202);
      var steps = 0, taps = 0, stayed = 0;
      for (final width in _widths) {
        for (final dpr in _dprs) {
          final scale = sceneScale(scene, width, dpr);
          for (var seq = 0; seq < 6; seq++) {
            final tier = <String, String>{};
            final jitter = <String, double>{};
            var placed = <String, int>{};
            for (var step = 0; step < 30; step++) {
              steps++;
              final op = rng.nextDouble();
              String? moved;
              var reroll = <String>{};
              if (tier.length < 4 && (op < 0.35 || tier.isEmpty)) {
                final cands = pool.where((i) => !tier.containsKey(i)).toList();
                moved = cands[rng.nextInt(cands.length)];
                tier[moved] = _tiers[rng.nextInt(3)];
                jitter[moved] = rng.nextDouble();
              } else if (op < 0.5) {
                final gone = tier.keys.toList()[rng.nextInt(tier.length)];
                tier.remove(gone);
              } else if (op < 0.85) {
                moved = tier.keys.toList()[rng.nextInt(tier.length)];
                tier[moved] = _tiers[rng.nextInt(3)];
              } else {
                moved = tier.keys.toList()[rng.nextInt(tier.length)];
                jitter[moved] = rng.nextDouble();
                reroll = {moved};
              }
              final before = placed;
              placed = placeBirds(
                scene: scene,
                scale: scale,
                bound: bound,
                previous: before,
                reroll: reroll,
                birds: [
                  for (final e in tier.entries)
                    SceneBird(e.key, e.value, sizes[e.key]!, jitter[e.key]!),
                ],
              );
              final why = '$land 幅$width 倍率$dpr 手順$steps';
              expect(placed.keys.toSet(), tier.keys.toSet(), reason: '$why: 置けなかった鳥がいる');
              expect(placed.length, lessThanOrEqualTo(4));
              for (final e in placed.entries) {
                expect(scene.perches[e.value].tier, tier[e.key], reason: why);
              }
              _expectNoOverlap(scene, scale, placed, sizes, why);
              _expectClearOfAnimals(scene, scale, placed, sizes, why);
              // 動かしていない鳥は、1つも場所が変わらない。
              for (final id in tier.keys) {
                if (id == moved) continue;
                if (before.containsKey(id)) {
                  expect(placed[id], before[id], reason: '$why: $id が動いた');
                }
              }
              // つつかれた鳥は、同じ段の**隣の**場所へ(庭の中で 2.2m 以内。設計 §4)。
              // 空いた隣が無ければ動かない(絵は向きだけ変える)。
              if (reroll.isNotEmpty && before.containsKey(moved)) {
                taps++;
                final a = before[moved]!, b = placed[moved]!;
                if (a == b) {
                  stayed++;
                } else {
                  expect(scene.neighbors[a], contains(b), reason: '$why: つついて隣でない場所へ');
                  expect(perchGap(scene.perches[a], scene.perches[b]),
                      lessThanOrEqualTo(kNeighborRadius));
                }
              }
            }
          }
        }
      }
      expect(steps, 4 * 2 * 6 * 30);
      expect(taps, greaterThan(0));
      expect(stayed / taps, lessThan(0.25), reason: 'つついても動かないことが多すぎる($stayed / $taps)');
    });
  }

  test('鳥はリス・タカの居場所(4か所)をいつも避ける。コマツグミがリスの後ろ・タカがセジロコゲラに重なる、が起きない',
      () {
    final s = sceneOf('charlotte');
    expect(anchorBoxes(s, 1).length, 4);
    for (final width in _widths) {
      for (final dpr in _dprs) {
        final scale = sceneScale(s, width, dpr);
        final animals = anchorBoxes(s, scale);
        // リス・タカの居場所にかかる場所には、どの鳥も、どのゆらぎでも降りない。
        for (final id in landIds('charlotte')) {
          for (final tier in _tiers) {
            for (var k = 0; k < 24; k++) {
              final m = placeBirds(
                  scene: s,
                  scale: scale,
                  birds: [SceneBird(id, tier, sizes[id]!, k / 24)]);
              final b = birdBox(s.perches[m[id]!], sizes[id]!, scale);
              for (final a in animals) {
                expect(b.hits(a), isFalse,
                    reason: '$id $tier 幅$width 倍率$dpr: $b が $a に重なる');
              }
            }
          }
        }
        // 見本で起きた2つ: コマツグミ(中)とリス、セジロコゲラ(奥)と驚かせたタカ。
        final squirrel = anchorBoxes(s, scale)[s.anchors.keys.toList().indexOf('squirrel')];
        final hawkNear = anchorBoxes(s, scale)[s.anchors.keys.toList().indexOf('hawk_near')];
        for (var k = 0; k < 40; k++) {
          final m = placeBirds(scene: s, scale: scale, birds: [
            SceneBird('american_robin', 'b2', sizes['american_robin']!, k / 40),
            SceneBird('downy_woodpecker', 'b3', sizes['downy_woodpecker']!, (k * 7 % 40) / 40),
          ]);
          final robin = birdBox(s.perches[m['american_robin']!], sizes['american_robin']!, scale);
          final downy = birdBox(s.perches[m['downy_woodpecker']!], sizes['downy_woodpecker']!, scale);
          expect(robin.hits(squirrel), isFalse, reason: 'コマツグミがリスに重なる');
          expect(downy.hits(hawkNear), isFalse, reason: 'セジロコゲラが驚かせたタカに重なる');
        }
      }
    }
  });

  test('鳥ごとの好み(設計 §4)が先。無ければその段のどこでも。池の浅瀬はアオサギだけ', () {
    final kyoto = sceneOf('kyoto'), charlotte = sceneOf('charlotte');
    String kindOf(GardenSceneData s, String id, String tier, double j) {
      final scale = sceneScale(s, 411.43, 2.625);
      final m = placeBirds(
          scene: s, scale: scale, birds: [SceneBird(id, tier, sizes[id]!, j)]);
      return s.perches[m[id]!].kind;
    }

    // 2026-12-13 から庭の絵に大きな木が無い(案B。CEO「植えた木が際立つように、元からの植生は木はなくってもいい」)。
    // 枝は植えた木だけ。中の段(②)にカキを植えた庭で、メジロが枝を選ぶことを見る。
    final kyotoTree = plantedScene(kyoto, loadCatalog('kyoto'), const {'kaki': 2});
    expect(kyotoTree.perches.where((p) => p.tier == 'b2' && p.kind == 'branch'), isNotEmpty);
    for (final j in [0.0, 0.3, 0.7, 0.99]) {
      expect(kindOf(kyotoTree, 'mejiro', 'b2', j), 'branch', reason: 'メジロは枝(植えた木)');
      // 奥の段に枝も茂みも無ければ、平ら(池の向こうの石。3番目の好み)。
      expect(kindOf(kyoto, 'mejiro', 'b3', j), 'flat', reason: 'メジロ: 奥の段に枝が無ければ平ら');
      // 2026-12-26(issue #63): スズメは地上性ではないので、枝も茂みも無い奥の段では地面でなく平ら(石)。地面は最後。
      expect(kindOf(kyoto, 'suzume', 'b3', j), 'flat', reason: 'スズメは地面でなく平ら(地面は最後)');
      expect(kindOf(kyoto, 'hibari', 'b3', j), 'ground', reason: 'ヒバリ(地上性)は地面');
      expect(kindOf(kyoto, 'aosagi', 'b2', j), 'water', reason: 'アオサギは池');
      expect(kindOf(kyoto, 'kawasemi', 'b3', j), 'flat', reason: 'カワセミは池の石(平ら)');
      expect(kindOf(kyoto, 'isohiyodori', 'b1', j), 'flat');
      // 手前の段に枝も茂みも無ければ、平らへ(3番目の好み)。
      expect(kindOf(kyoto, 'mejiro', 'b1', j), 'flat');
      expect(kindOf(charlotte, 'northern_cardinal', 'b1', j), 'feeder', reason: '餌台');
      expect(kindOf(charlotte, 'american_robin', 'b2', j), 'ground');
      expect(kindOf(charlotte, 'carolina_wren', 'b3', j), 'shrub');
    }
    // 池の浅瀬に降りるのはアオサギだけ(ほかの鳥は、どのゆらぎでも)。
    for (final id in landIds('kyoto')) {
      if (id == 'aosagi') continue;
      for (var k = 0; k < 20; k++) {
        expect(kindOf(kyoto, id, 'b2', k / 20), isNot('water'), reason: id);
      }
    }
    // 好みの表は43種すべてにある。
    expect(kPerchPrefs.keys.toSet(), birdsJson.keys.toSet());
  });

  test('京都の種を食べる6種は餌台を最初に選ぶ。里山に餌台の場所が無い段では、今までどおり'
      '(CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)', () {
    // 見た目の置き場所だけ(食物網の主張ではない)。
    const six = ['shijukara', 'yamagara', 'kawarahiwa', 'ikaru', 'shime', 'kakesu'];
    const before = ['branch', 'shrub', 'flat']; // 今までの好み(_kTreeFirst)
    final kyoto = sceneOf('kyoto'), charlotte = sceneOf('charlotte');
    String kindOf(GardenSceneData s, String id, String tier, double j) {
      final scale = sceneScale(s, 411.43, 2.625);
      final m = placeBirds(
          scene: s, scale: scale, birds: [SceneBird(id, tier, sizes[id]!, j)]);
      return s.perches[m[id]!].kind;
    }

    /// その段にある大分けのうち、[prefs] の順で最初のもの(無ければ null = どこでも)。
    String? firstIn(GardenSceneData s, String tier, List<String> prefs) {
      final kinds = {for (final p in s.perches) if (p.tier == tier) p.kind};
      for (final k in prefs) {
        if (kinds.contains(k)) return k;
      }
      return null;
    }

    for (final id in six) {
      expect(perchPrefsOf(id).first, 'feeder', reason: id);
      // 餌台のあとは今までの好みがそのまま(手前の段の「平ら」を落とさない)。
      expect(perchPrefsOf(id).sublist(1), before, reason: id);
      for (final tier in ['b1', 'b2', 'b3']) {
        final hasFeeder =
            kyoto.perches.any((p) => p.tier == tier && p.kind == 'feeder');
        // 餌台の場所がある段は餌台、無い段は今までの好みどおり(里山の手前の段は平ら)。
        final want = hasFeeder ? 'feeder' : firstIn(kyoto, tier, before);
        if (want == null) continue;
        for (final j in [0.0, 0.3, 0.7, 0.99]) {
          expect(kindOf(kyoto, id, tier, j), want, reason: '$id $tier ゆらぎ$j');
        }
      }
      // 餌台の場所がある段では餌台を選ぶ(シャーロットの裏庭の手前の段で確かめる)。
      for (final j in [0.0, 0.3, 0.7, 0.99]) {
        expect(kindOf(charlotte, id, 'b1', j), 'feeder', reason: '$id 餌台 ゆらぎ$j');
      }
    }
  });

  // ── 画面の上で ──
  for (final (width, wantW) in [(411.43, 411.43), (320.0, 320.0), (800.0, 560.0)]) {
    testWidgets('§6-1: 情景は幅いっぱい・高さ = 幅 × 1350/1080(幅 $width → $wantW、最大560で真ん中)',
        (tester) async {
      final s = sceneOf('kyoto');
      // 試験の画面は 900×1400 論理px(既定の 800×600 では縦が足りない)。
      await _pump(tester, s, const [], width: width, dpr: 3.0);
      final r = tester.getRect(find.byKey(const ValueKey('scene_image')));
      expect(r.width, closeTo(wantW, 0.01));
      expect(r.height, closeTo(wantW * 1350 / 1080, 0.01));
      expect(r.left + r.width / 2, closeTo(width / 2, 0.6), reason: '真ん中');
      final img = tester.widget<Image>(find.byKey(const ValueKey('scene_image')));
      expect(img.filterQuality, FilterQuality.medium);
      // 読み込み中は平均色。角丸なし。
      final back = tester.widget<ColoredBox>(find.byKey(const ValueKey('scene_backdrop')));
      expect(back.color, s.bg);
      expect(find.descendant(of: find.byType(TreeScene), matching: find.byType(ClipRRect)),
          findsNothing);
    });
  }

  testWidgets('誰も居なければ、絵だけ', (tester) async {
    await _pump(tester, sceneOf('kyoto'), const []);
    expect(find.byKey(const ValueKey('scene_image')), findsOneWidget);
    expect(find.byWidgetPredicate((w) => '${w.key}'.contains('perch_')), findsNothing);
  });

  testWidgets('§6-2: 1ドットが整数の物理px。庭の原点が半端でも、位置も物理pxにそろう', (tester) async {
    const dpr = 2.625;
    const width = 371.43;
    final s = sceneOf('kyoto');
    final birds = [
      _real('mejiro', 'b3', sizes), // 小さい鳥 18×16
      _real('hiyodori', 'b2', sizes), // 中くらい 22×19
      _real('aosagi', 'b1', sizes), // 大きい・縦長 25×28
      _real('hashibuto', 'b3', sizes), // 大きい 25×22
    ];
    // 左の余白 20論理px = 52.5物理px、上 7.3論理px(どちらも物理pxの半端)。
    await _pump(tester, s, birds,
        width: width, dpr: dpr, left: 20, top: 7.3,
        bound: landBound(landIds('kyoto'), sizes));
    final scale = sceneScale(s, width, dpr);
    double phys(double v) => v * dpr;
    void isInt(double v, String why) =>
        expect((v - v.roundToDouble()).abs(), lessThan(1e-6), reason: '$why = $v');
    for (final b in birds) {
      final r = _rect(tester, b.id);
      final dot = perchDotPhysical({'b1': 6, 'b2': 5, 'b3': 4}[b.depth]!, scale);
      expect(phys(r.width), closeTo(b.dots!.w * dot, 1e-6), reason: '${b.id} の幅');
      expect(phys(r.height), closeTo(b.dots!.h * dot, 1e-6), reason: '${b.id} の高さ');
      isInt(phys(r.left), '${b.id} の左(物理px)');
      isInt(phys(r.top), '${b.id} の上(物理px)');
      final img = tester.widget<Image>(find.descendant(
          of: find.byKey(ValueKey('perch_img_${b.id}')),
          matching: find.byType(Image),
          matchRoot: true));
      expect(img.filterQuality, FilterQuality.none);
      expect(img.fit, BoxFit.fill);
    }
  });

  testWidgets('§6-4: 鳥は不透明。奥は絵の霞の色に10%・中5%・手前0%', (tester) async {
    final s = sceneOf('kyoto');
    final birds = [
      _real('mejiro', 'b3', sizes),
      _real('suzume', 'b2', sizes),
      _real('enaga', 'b1', sizes),
    ];
    await _pump(tester, s, birds, dpr: 2.625);
    for (final type in [Opacity, FadeTransition, AnimatedOpacity]) {
      expect(find.descendant(of: find.byType(TreeScene), matching: find.byType(type)),
          findsNothing, reason: '情景の中に $type がある(鳥が半透明になる)');
    }
    Color? tintOf(String id) => tester
        .widget<Image>(find.descendant(
            of: find.byKey(ValueKey('perch_img_$id')),
            matching: find.byType(Image),
            matchRoot: true))
        .color;
    expect(tintOf('mejiro'), s.air.withValues(alpha: 0.10));
    expect(tintOf('suzume'), s.air.withValues(alpha: 0.05));
    expect(tintOf('enaga'), isNull);
  });

  // 2026-12-13 から庭の絵に大きな木が無い(案B)。枝は植えた木だけ。植えた木の枝に止まった鳥で見る
  // (1本の木の枝の場所は2つで、小さい鳥でも絵が重なるので、1本に1羽)。
  testWidgets('§6-5: 枝の上の鳥には影が無い(京都の植えた木の枝)', (tester) async {
    final s = plantedScene(sceneOf('kyoto'), loadCatalog('kyoto'), const {'kaki': 2});
    final birds = [_real('mejiro', 'b2', sizes)];
    await _pump(tester, s, birds, dpr: 2.625, bound: landBound(landIds('kyoto'), sizes));
    final scale = sceneScale(s, 411.43, 2.625);
    final r = _rect(tester, 'mejiro');
    final onBranch = s.perches.where((p) =>
        p.kind == 'branch' &&
        (footPhysical(p.x, p.y, scale).y - r.bottom * 2.625).abs() < 1.5);
    expect(onBranch, isNotEmpty, reason: 'メジロが植えた木の枝に止まっていない');
    expect(find.byKey(const ValueKey('shadow_mejiro')), findsNothing);
  });

  testWidgets('§6-5: 平らな面の上の鳥には影がある(京都の手前の段は全部平らな面)', (tester) async {
    final s = sceneOf('kyoto');
    expect(s.perches.where((p) => p.tier == 'b1').every((p) => p.surface), isTrue);
    final birds = [
      for (final id in ['suzume', 'hakusekirei', 'jou_bitaki', 'uguisu']) _real(id, 'b1', sizes)
    ];
    await _pump(tester, s, birds, dpr: 2.625, bound: landBound(landIds('kyoto'), sizes));
    for (final b in birds) {
      final shadow = tester.getRect(find.byKey(ValueKey('shadow_${b.id}')));
      final bird = _rect(tester, b.id);
      // 足元に、幅 = 鳥の絵の幅の0.68倍・高さ = 0.18倍の楕円(設計 §4)。
      expect(shadow.width, closeTo(bird.width * 0.68, 0.01), reason: '${b.id} の影の幅');
      expect(shadow.height, closeTo(bird.width * 0.18, 0.01), reason: '${b.id} の影の高さ');
      expect((shadow.center.dy - bird.bottom).abs(), lessThan(bird.height * 0.25),
          reason: '${b.id} の影が足元から離れている');
    }
  });

  testWidgets('遠い鳥から描く(奥 → 中 → 手前の順に重なる)', (tester) async {
    final s = sceneOf('kyoto');
    final birds = [
      _real('suzume', 'b1', sizes),
      _real('mejiro', 'b3', sizes),
      _real('hakusekirei', 'b2', sizes),
      _real('enaga', 'b3', sizes),
    ];
    await _pump(tester, s, birds, dpr: 2.625);
    final order = [
      for (final g in tester.widgetList<GestureDetector>(find.byWidgetPredicate(
          (w) => w is GestureDetector && '${w.key}'.contains('perch_'))))
        '${(g.key as ValueKey).value}'.replaceFirst('perch_', ''),
    ];
    final tierOf = {for (final b in birds) b.id: b.depth};
    final rank = {'b3': 0, 'b2': 1, 'b1': 2};
    for (var i = 1; i < order.length; i++) {
      expect(rank[tierOf[order[i]]]!, greaterThanOrEqualTo(rank[tierOf[order[i - 1]]]!),
          reason: '描く順 $order');
    }
  });

  testWidgets('§6-3: 1羽が段を移っても、ほかの鳥は1ピクセルも動かない(画面の上で)', (tester) async {
    final s = sceneOf('kyoto');
    Future<Map<String, Offset>> place(List<PerchedBird> birds) async {
      await _pump(tester, s, birds, reduce: false);
      await tester.pump(const Duration(seconds: 1)); // 跳び終わるまで
      return {
        for (final b in birds) b.id: tester.getTopLeft(find.byKey(ValueKey('perch_${b.id}')))
      };
    }

    final before = await place([
      _real('mejiro', 'b3', sizes),
      _real('enaga', 'b3', sizes),
      _real('suzume', 'b2', sizes),
    ]);
    // 段が変わると、隣から隣へ何回か跳んで追いつく(設計 §4)。着くまで十分に待つ。
    Future<Map<String, Offset>> placeAndWait(List<PerchedBird> birds) async {
      final m = await place(birds);
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      return {
        for (final b in birds) b.id: tester.getTopLeft(find.byKey(ValueKey('perch_${b.id}')))
      }..addAll({for (final e in m.entries) '${e.key}@1s': e.value});
    }
    // メジロだけが奥から手前へ。
    final after = await placeAndWait([
      _real('mejiro', 'b1', sizes),
      _real('enaga', 'b3', sizes),
      _real('suzume', 'b2', sizes),
    ]);
    for (final when in ['@1s', '']) {
      expect(after['enaga$when'], before['enaga'], reason: '元の段に残った鳥がずれた($when)');
      expect(after['suzume$when'], before['suzume'], reason: 'ほかの段の鳥がずれた($when)');
    }
    expect(after['mejiro'], isNot(before['mejiro']), reason: '移った鳥が動いていない');
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '着いたあとも描き直している');
  });

  // ── リスとタカ(シャーロット)──
  test('リスとタカのちびドットの大きさ(PNG の見出しと同じ)', () {
    for (final e in kAnimalDots.entries) {
      final s = pngSize(File('assets/sprites/animals/${e.key}.png').readAsBytesSync());
      expect(s, e.value, reason: e.key);
    }
  });

  testWidgets('リスとタカは anchors の足の点に、鳥と同じドットの大きさで出る。驚かせると near へ',
      (tester) async {
    final s = sceneOf('charlotte');
    const dpr = 2.625, width = 411.43;
    final scale = sceneScale(s, width, dpr);
    void expectAt(String name, String anchor) {
      final a = s.anchors[anchor]!;
      final r = tester.getRect(find.byKey(ValueKey('scene_img_$name')));
      final dot = perchDotPhysical(a.dot, scale);
      final size = kAnimalDots[name]!;
      expect(r.width * dpr, closeTo(size.w * dot, 1e-6), reason: '$name の幅');
      final foot = footPhysical(a.x, a.y, scale);
      final origin = tester.getTopLeft(find.byKey(const ValueKey('scene_image')));
      expect((r.bottom - origin.dy) * dpr, closeTo(foot.y.toDouble(), 1.0), reason: '$name の足($anchor)');
      expect(((r.left + r.right) / 2 - origin.dx) * dpr, closeTo(foot.x.toDouble(), 1.0),
          reason: '$name の横($anchor)');
    }

    await _pump(tester, s, const [], width: width, dpr: dpr, hasSquirrel: true, hasRaptor: true);
    expectAt('squirrel', 'squirrel');
    expectAt('hawk', 'hawk');
    await _pump(tester, s, const [],
        width: width, dpr: dpr, hasSquirrel: true, hasRaptor: true, scare: 'hawk');
    expectAt('hawk', 'hawk_near');
    expectAt('squirrel', 'squirrel');
    // 京都の里山には居場所が無い(feeder_chain が「いる」と言っても描かない)。
    await _pump(tester, sceneOf('kyoto'), const [],
        width: width, dpr: dpr, hasSquirrel: true, hasRaptor: true);
    expect(find.byKey(const ValueKey('scene_squirrel')), findsNothing);
    expect(find.byKey(const ValueKey('scene_hawk')), findsNothing);
    // 絵文字はもう使わない。
    expect(find.descendant(of: find.byType(TreeScene), matching: find.byType(Text)), findsNothing);
  });
}
