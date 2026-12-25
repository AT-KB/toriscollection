/// 庭の鳥は**隣の場所へだけ**移る(設計 `2026-12-02_庭の絵をアプリに入れる_設計.md` §4)。
///
/// ## なぜ要るか
/// CEO 2026-12-06(実機の試作を見て)「木の中にとまるポイントが少なすぎてもっと増やしてほしい。
/// あと大きな移動は極力控えたいな、リアリティ観点で。隣の点とかだけにするといいね」。
/// 止まれる場所は絵の側で増やした(どの場所にも庭の中の位置 `g`、メートル)。
/// アプリの側は、見える形で移るときの**1回の跳びを必ず隣(`g` で 2.2m 以内)へ**にした([PerchHops])。
/// 段が変わると、記録上の段はすぐ変わり、絵の上の鳥が隣から隣へ何回か跳んで追いつく。
///
/// 行き先の決め方と跳び方は純粋([PerchHops] は時計を持たない)なので、画面と同じものを
/// 固定の乱数で何千回も回して確かめる。時計(1回の跳び 700ms、刻みは毎秒30回)はここで刻む。
///
/// 見ること:
///  H1 両方の土地で、隣の一覧(2.2m)がつながっている。つながらない場所があれば**素材(絵の一覧)の誤り**。
///     リス・タカがいま居る所を除いても(ふだん・驚かせている間)、その土地のどの鳥の大きさでもつながっている。
///  H2 見える移動の**どの1回の跳びも** `g` の距離が 2.2m 以内(つつく・段が変わる・耳を澄ます)。
///  H3 段が変わった鳥は、決まった回数([_maxHopsPerLeg])の跳びのうちに行き先の段の場所に着く。
///     途中も、ほかの鳥の絵と重ならない(1ドットのすき間込み)。ほかの鳥は動かない。
///     ただし設計 §4「塞がれていたら、別の道を探すか、待つ」。止まっている鳥の絵で本当に道が無いときは
///     待つ(ほかの鳥は動かさない)。待つのは、本当に道が無いとき([_World.settle] が数え直す)だけで、
///     段の変わり目の1%未満(手前の段に何羽も止まって混んだときだけ)。
///  H4 池の浅瀬に降りるのはアオサギだけ(途中も)。
///  H5 つつくと、同じ段の空いた隣へ1回だけ跳ぶ。隣が空いていなければ動かない(絵は向きだけ変える)。
///  H6 画面の上(TreeScene)でも、跳びは隣から隣へつながり、行き先の段に着き、ほかの鳥は動かない。
///  H7 途中で止まった2羽が互いに道をふさいだら、1羽が隣の空いた場所へよけて、2羽とも着く。
///  H8 来た鳥は、ほかの鳥の出口をふさぐ場所に止まらない(閉じ込めない)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/ritual.dart' show HopStyle, Ritual;
import 'package:toris_app/garden/tree_scene.dart';

import 'garden_scene_fixture.dart';

const _widths = [320.0, 371.0, 411.0, 480.0];
const _dprs = [2.625, 3.0];
const _tiers = ['b1', 'b2', 'b3'];
const _lands = ['kyoto', 'charlotte'];

/// 段が変わってから行き先に着くまでの跳びの回数の上限(H3・H6)。
/// 隣の一覧で、どの場所からどの段へもいちばん少なくて 京都 9回・シャーロット 7回。
/// ほかの鳥やリス・タカの居場所をよける回り道のぶんを足す(2026-12-06、7倍の回数で回して最大 11回)。
const _maxHopsPerLeg = 12;

/// 耳を澄ます間の上限(H2)。段が 2.0〜3.25秒ごとに変わり、驚きで全員がいっせいに下がるので、
/// 互いをよける回り道が増える(7倍の回数で回して最大 16回)。
const _maxHopsPerLegRitual = 20;

/// 1回の跳びの時間(秒)。[SceneMotion] の 700ms と同じ。
const _hopSeconds = 0.7;

/// 刻み(秒)。[SceneMotion] と同じ毎秒30回。
const _dt = 1 / 30;

/// 回す回数の倍率。ふだんは1。環境変数 `TORIS_HOP_STRESS` で増やすと、乱数の種も変えて多く回す
/// (取りこぼしを探すとき)。
final int _stress = int.tryParse(Platform.environment['TORIS_HOP_STRESS'] ?? '') ?? 1;

void _must(bool ok, String Function() why) {
  if (!ok) fail(why());
}

/// 画面と同じ [PerchHops] を、時計を刻んで回す。
class _World {
  _World(this.scene, this.scale, this.sizes, this.bound, {bool raptor = true})
      : hops = PerchHops(scene),
        anchors = anchorBoxesByName(scene, scale) {
    for (final k in ['squirrel', if (raptor) 'hawk']) {
      if (scene.anchors.containsKey(k)) animalAt[k] = k;
    }
    hops.animalsAt = animalPlaces;
  }

  final GardenSceneData scene;
  final double scale;
  final Map<String, ChibiSize> sizes;
  final ChibiSize bound;
  final PerchHops hops;
  final Map<String, BirdBox> anchors;

  /// 段が変わってから着くまでの跳びの上限。
  int maxLeg = _maxHopsPerLeg;

  /// 記録上の段とゆらぎ。
  final Map<String, String> tier = {};
  final Map<String, double> jitter = {};

  /// 跳んでいる鳥が降りる時刻(秒)。
  final Map<String, double> landsAt = {};

  /// リス・タカ: いまの居場所・移る前・降りる時刻。
  final Map<String, String> animalAt = {};
  final Map<String, String> animalFrom = {};
  final Map<String, double> animalLands = {};
  double t = 0;

  /// 跳びの距離(m)と回数。
  final List<double> gaps = [];

  /// 跳び(鳥・前・後)。
  final List<({String id, int from, int to})> hopLog = [];

  /// 段が変わってからの跳びの回数(行き先に着く前に段がまた変わったら数え直す)。
  final Map<String, int> _leg = {};

  /// 着いた区間ごとの跳びの回数(H3)。
  final List<int> legs = [];
  String why = '';

  Set<String> get animalPlaces => {
        ...animalAt.values,
        for (final e in animalFrom.entries)
          if (animalLands.containsKey(e.key)) e.value,
      };

  BirdBox box(String id, int i) => birdBox(scene.perches[i], sizes[id]!, scale);

  List<SceneBird> get birds => [
        for (final e in tier.entries)
          SceneBird(e.key, e.value, sizes[e.key]!, jitter[e.key]!),
      ];

  bool get moving => hops.at.keys.any((id) => !hops.settled(id));

  /// 段を変える(記録上の段はすぐ変わる)。
  void setTier(String id, String to) {
    if (tier[id] == to) return;
    tier[id] = to;
    if (hops.at.containsKey(id)) _leg[id] = 0;
  }

  /// 画面を作り直す(段・顔ぶれ・つつく・リスとタカが変わった)。
  void rebuild({Set<String> reroll = const {}}) {
    hops.update(
        scale: scale,
        birds: birds,
        reroll: reroll,
        animalsAt: animalPlaces,
        bound: bound);
    check();
    hopAll();
    _closeLegs();
  }

  /// リス・タカが居場所を移る(驚かせている間は near へ)。移る間は前と後の両方にいる。
  void moveAnimals(String? scare) {
    for (final k in [...animalAt.keys]) {
      final want = (scare == k && scene.anchors.containsKey('${k}_near')) ? '${k}_near' : k;
      if (animalAt[k] == want) continue;
      animalFrom[k] = animalAt[k]!;
      animalAt[k] = want;
      animalLands[k] = t + _hopSeconds;
    }
    rebuild();
  }

  void hopAll() {
    final started = hops.hopAll();
    for (final h in started) {
      final g = perchGap(scene.perches[h.from], scene.perches[h.to]);
      gaps.add(g);
      _must(g <= kNeighborRadius, () => '$why: ${h.id} が $g m 跳んだ(${h.from} → ${h.to})');
      _must(scene.neighbors[h.from].contains(h.to), () => '$why: ${h.id} が隣でない場所へ');
      _must(canPerch(h.id, scene.perches[h.to]),
          () => '$why: ${h.id} が池の浅瀬に降りた(アオサギだけ)');
      for (final a in hops.animalsAt) {
        _must(!box(h.id, h.to).hits(anchors[a]!),
            () => '$why: ${h.id} が、いま $a のいる所へ跳んだ');
      }
      landsAt[h.id] = t + _hopSeconds;
      hopLog.add(h);
      if (_leg.containsKey(h.id)) _leg[h.id] = _leg[h.id]! + 1;
    }
    if (started.isNotEmpty) check();
  }

  /// 1刻みすすめる。降りた鳥は、行き先でなければ次の隣へ(画面の `_arrived` と同じ)。
  void tick() {
    t += _dt;
    var landed = false;
    for (final id in [...landsAt.keys]..sort()) {
      if (landsAt[id]! <= t + 1e-9) {
        landsAt.remove(id);
        hops.land(id);
        landed = true;
      }
    }
    for (final k in [...animalLands.keys]) {
      if (animalLands[k]! <= t + 1e-9) {
        animalLands.remove(k);
        animalFrom.remove(k);
        hops.animalsAt = animalPlaces;
        landed = true;
      }
    }
    if (landed) hopAll();
    _closeLegs();
  }

  void _closeLegs() {
    for (final id in [..._leg.keys]) {
      if (hops.settled(id)) {
        final n = _leg.remove(id)!;
        legs.add(n);
        _must(n <= maxLeg, () => '$why: $id が着くまでに $n 回跳んだ(上限 $maxLeg)');
      }
    }
  }

  /// 決まりがどれも守られているか(重ならない・行き先は記録上の段・池・リス・タカ)。
  void check() {
    final ids = hops.at.keys.toList()..sort();
    for (final id in ids) {
      final g = hops.goal[id]!;
      _must(scene.perches[g].tier == tier[id], () => '$why: $id の行き先が別の段');
      _must(canPerch(id, scene.perches[g]), () => '$why: $id の行き先が池の浅瀬');
      _must(canPerch(id, scene.perches[hops.at[id]!]), () => '$why: $id が池の浅瀬に');
      for (final a in anchors.entries) {
        _must(!box(id, g).hits(a.value), () => '$why: $id の行き先がリス・タカの居場所 ${a.key} にかかる');
      }
    }
    for (var i = 0; i < ids.length; i++) {
      for (var j = i + 1; j < ids.length; j++) {
        final a = ids[i], b = ids[j];
        _must(!box(a, hops.goal[a]!).hits(box(b, hops.goal[b]!)),
            () => '$why: $a と $b の行き先が重なる');
        for (final p in hops.busyOf(a)) {
          for (final q in hops.busyOf(b)) {
            _must(!box(a, p).hits(box(b, q)),
                () => '$why: $a($p) と $b($q) の絵が重なる');
          }
        }
      }
    }
  }

  /// [id] が [j] に止まると、だれか(この鳥も)を閉じ込めるか(止まっている鳥の絵を壁にして)。
  /// 鳥の行ける段が減る、または、その土地のいちばん大きい鳥でどこかの段へ行けない場所が増える。
  /// (実装とは別に、ここで数え直す。)
  bool trapsIfParkedAt(String id, int j) {
    Set<String> tiersFrom(String who, int start, List<BirdBox> walls) {
      final t = hopTree(scene, start,
          ok: (i) => canPerch(who, scene.perches[i]) && !walls.any(box(who, i).hits));
      return {
        for (var i = 0; i < scene.perches.length; i++)
          if (t.reaches(i)) scene.perches[i].tier
      };
    }

    final hard = [for (final a in hops.animalsAt) anchors[a]!];
    final others = [for (final o in hops.at.keys) if (o != id) o];
    final own = [...hard, for (final o in others) box(o, hops.goal[o]!)];
    if (tiersFrom(id, j, own).length < _tiers.length) return true;
    for (final o in others) {
      final walls = [...hard, for (final q in others) if (q != o) box(q, hops.goal[q]!)];
      for (final st in {hops.at[o]!, hops.goal[o]!}) {
        final before = tiersFrom(o, st, walls);
        final after = tiersFrom(o, st, [...walls, box(id, j)]);
        if (!after.containsAll(before)) return true;
      }
    }
    // まだ鳥がいない所: いちばん大きい鳥で、どこかの段へ行けない場所が増えるか。
    int stranded(List<BirdBox> walls) {
      final free = [
        for (var i = 0; i < scene.perches.length; i++)
          scene.perches[i].kind != 'water' &&
              !walls.any(birdBox(scene.perches[i], bound, scale).hits)
      ];
      final seen = <int>{};
      var n = 0;
      for (var s0 = 0; s0 < free.length; s0++) {
        if (!free[s0] || seen.contains(s0)) continue;
        final group = <int>{s0};
        final queue = [s0];
        while (queue.isNotEmpty) {
          final u = queue.removeLast();
          for (final v in scene.neighbors[u]) {
            if (free[v] && group.add(v)) queue.add(v);
          }
        }
        seen.addAll(group);
        if ({for (final i in group) scene.perches[i].tier}.length < _tiers.length) {
          n += group.length;
        }
      }
      return n;
    }

    return stranded([...own, box(id, j)]) > stranded(own);
  }

  /// 待ったまま動けない鳥の数(H3・H2 で数える。ほかの鳥が動くまで待つ、は仕様どおり)。
  int stuck = 0;

  String dump() {
    final b = StringBuffer();
    for (final id in hops.at.keys.toList()..sort()) {
      final a = hops.at[id]!, g = hops.goal[id]!;
      b.writeln('  $id ${sizes[id]} tier=${tier[id]} at=$a(${scene.perches[a].tier} ${scene.perches[a].kind} ${scene.perches[a].x},${scene.perches[a].y}) '
          'goal=$g(${scene.perches[g].tier} ${scene.perches[g].kind} ${scene.perches[g].x},${scene.perches[g].y}) busy=${hops.busyOf(id)} box=${box(id, a)}');
    }
    b.writeln('  animals=${hops.animalsAt}');
    for (final id in hops.at.keys.toList()..sort()) {
      if (hops.settled(id)) continue;
      final walls = [
        for (final o in hops.at.keys)
          if (o != id) ...[box(o, hops.goal[o]!), for (final q in hops.busyOf(o)) box(o, q)],
        for (final a in hops.animalsAt) anchors[a]!,
      ];
      final tree = hopTree(scene, hops.at[id]!,
          ok: (i) => canPerch(id, scene.perches[i]) && !walls.any(box(id, i).hits));
      final reach = <String>{
        for (var i = 0; i < scene.perches.length; i++)
          if (tree.reaches(i)) scene.perches[i].tier
      };
      final n = [for (var i = 0; i < scene.perches.length; i++) if (tree.reaches(i)) i].length;
      b.writeln('  $id reaches $n places, tiers $reach, goal reachable=${tree.reaches(hops.goal[id]!)}');
    }
    return b.toString();
  }

  /// 全部の鳥が行き先に着くまで回す。着けば true。
  ///
  /// 着かずに止まったときは、待っている鳥が**本当に動けない**ことを確かめて false
  /// (設計 §4「塞がれていたら、別の道を探すか、待つ」。ほかの鳥は動かさない)。本当に動けないとは:
  /// [PerchHops] が跳べる隣を出さず、かつ、ここで数え直しても、ほかの鳥の絵(いる場所・行き先)と
  /// いまリス・タカがいる所を壁にして、その鳥の段の空いた場所へ1つも行けないこと。
  /// 行ける場所があるのに止まっていたら不具合として落ちる。
  bool settle({double limit = 40}) {
    final end = t + limit;
    while (moving || landsAt.isNotEmpty) {
      if (t >= end) {
        final waiting = [for (final id in hops.at.keys) if (!hops.settled(id)) id];
        _must(landsAt.isEmpty && waiting.isNotEmpty, () => '$why: 跳び続けて終わらない ${dump()}');
        expect(hops.hopAll(), isEmpty, reason: '$why: 跳べるのに跳んでいない');
        for (final id in waiting) {
          final walls = [
            for (final o in hops.at.keys)
              if (o != id) ...[box(o, hops.goal[o]!), for (final q in hops.busyOf(o)) box(o, q)],
            for (final a in hops.animalsAt) anchors[a]!,
          ];
          bool ok(int i) =>
              canPerch(id, scene.perches[i]) && !walls.any(box(id, i).hits);
          final tree = hopTree(scene, hops.at[id]!, ok: ok);
          for (var i = 0; i < scene.perches.length; i++) {
            if (scene.perches[i].tier != tier[id] || i == hops.at[id]) continue;
            _must(!tree.reaches(i),
                () => '$why: $id は ${tier[id]} の空いた場所 $i へ行けるのに止まっている ${dump()}');
          }
        }
        stuck += waiting.length;
        return false;
      }
      tick();
    }
    return true;
  }
}

/// 耳を澄ます([Ritual] と同じ歩き方・同じ間隔・驚き)を [seconds] 秒。
/// 驚きの起きやすさ [scareChance] は、試験では本物(0.020 / 0.012)より大きくして多く起こす。
void _ritual(_World w, Random rng, List<String> ids,
    {double scareChance = 0, bool raptor = false, double seconds = 120}) {
  const tick = 0.25; // Ritual.tickInterval
  final branch = {for (final id in ids) id: 0};
  for (final id in ids) {
    w.setTier(id, 'b3'); // みんな奥から始まる
  }
  w.rebuild();
  final deck = [...HopStyle.all]..shuffle(rng);
  final style = {for (var i = 0; i < ids.length; i++) ids[i]: deck[i % deck.length]};
  final next = {for (final id in ids) id: style[id]!.firstHop(rng)};
  var ticks = 0;
  String? scare;
  var frames = 0;
  while (ticks * tick < seconds) {
    ticks++;
    final until = (ticks * tick / _dt).round();
    while (frames < until) {
      frames++;
      w.tick();
    }
    if (ticks % 10 == 0) {
      final was = scare;
      scare = null;
      if (rng.nextDouble() < scareChance) {
        // 驚き: 鷹は全部いちばん奥まで、リスは1つ下がるだけ(Ritual._scare)。
        scare = raptor ? 'hawk' : 'squirrel';
        for (final id in ids) {
          branch[id] = raptor ? 0 : max(0, branch[id]! - 1);
          next[id] = style[id]!.nextHop(rng, ticks);
          w.setTier(id, Ritual.depthName(branch[id]!));
        }
      }
      if (scare != was) {
        w.moveAnimals(scare);
      } else if (scare != null) {
        w.rebuild();
      }
      if (scare != null) continue; // 逃げる歩。近づかない
    }
    var changed = false;
    for (final id in ids) {
      if (ticks < next[id]!) continue;
      final cur = branch[id]!;
      final fwd = rng.nextDouble() < (cur == 2 ? 0.45 : 0.55);
      branch[id] = (cur + (fwd ? 1 : -1)).clamp(0, 2);
      next[id] = style[id]!.nextHop(rng, ticks);
      w.setTier(id, Ritual.depthName(branch[id]!));
      changed = true;
    }
    if (changed) w.rebuild();
  }
}

/// 統計(報告用)。環境変数 `TORIS_HOP_STATS` があれば、そのパスに JSON で書く。
final Map<String, Object> _stats = {};

void _writeStats() {
  final path = Platform.environment['TORIS_HOP_STATS'];
  if (path == null) return;
  File(path).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(_stats));
}

/// 来ている4羽(大きい鳥を多めに)を、ばらばらの段に置いて止まらせる。
_World _fourBirds(String land, double width, double dpr, Random rng,
    Map<String, ChibiSize> sizes) {
  final scene = sceneOf(land);
  final w = _World(scene, sceneScale(scene, width, dpr), sizes,
      landBound(landIds(land), sizes));
  final pool = [...biggestFour(land, sizes), ...landIds(land)];
  while (w.tier.length < 4) {
    final id = pool[rng.nextInt(pool.length)];
    if (w.tier.containsKey(id)) continue;
    w.tier[id] = _tiers[rng.nextInt(3)];
    w.jitter[id] = rng.nextDouble();
  }
  w.rebuild();
  w.settle();
  return w;
}

/// 試験用の小さな絵(場所の一覧だけ)。どの場所も 1ドット = 4画素・枝。
/// [spots] は (横, 縦, 段, 庭の中の位置 x, z)。
GardenSceneData _tinyScene(String name,
        List<(double, double, String, double, double)> spots) =>
    GardenSceneData(
      name: name,
      image: '$name.jpg',
      w: 1080,
      h: 1350,
      air: const Color(0xFFC4D2DC),
      perches: [
        for (final (x, y, tier, gx, gz) in spots)
          ScenePerch(
              x: x, y: y, tier: tier, dot: 4, kind: 'branch', g: (x: gx, y: 0, z: gz)),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sizes = chibiSizes();
  tearDownAll(_writeStats);

  // ── H1: 隣の一覧 ──
  test('H1: どの場所にも庭の中の位置 g がある。隣の一覧は 2.2m 以内・向きを問わない・漏れが無い', () {
    expect(kNeighborRadius, 2.2);
    for (final land in _lands) {
      final s = sceneOf(land);
      final nb = s.neighbors;
      expect(nb.length, s.perches.length);
      for (var i = 0; i < s.perches.length; i++) {
        expect(s.perches[i].g, isNotNull, reason: '$land の場所 $i に g が無い');
        for (var j = 0; j < s.perches.length; j++) {
          if (i == j) continue;
          final near = perchGap(s.perches[i], s.perches[j]) <= kNeighborRadius;
          _must(nb[i].contains(j) == near, () => '$land: $i と $j の隣の判定が距離と合わない');
        }
      }
    }
    // 素材の json の g と、アプリの読み方が同じ(メートルのまま)。
    final raw = jsonDecode(File('assets/garden/satoyama.json').readAsStringSync()) as Map;
    final g0 = (raw['perches'] as List).first['g'] as List;
    final p0 = sceneOf('kyoto').perches.first.g!;
    expect([p0.x, p0.y, p0.z], [for (final v in g0) (v as num).toDouble()]);
  });

  for (final land in _lands) {
    test('H1: $land の隣の一覧(2.2m)は、どの場所からどの場所へもつながっている(池の浅瀬を除いても)', () {
      final s = sceneOf(land);
      for (final noWater in [false, true]) {
        final nodes = [
          for (var i = 0; i < s.perches.length; i++)
            if (!noWater || s.perches[i].kind != 'water') i
        ];
        final seen = <int>{nodes.first};
        final queue = [nodes.first];
        while (queue.isNotEmpty) {
          final i = queue.removeLast();
          for (final j in s.neighbors[i]) {
            if (noWater && s.perches[j].kind == 'water') continue;
            if (seen.add(j)) queue.add(j);
          }
        }
        final missing = [for (final i in nodes) if (!seen.contains(i)) i];
        expect(missing, isEmpty,
            reason: '$land(池${noWater ? 'を除く' : 'を含む'}): 2.2m の跳びでつながらない場所 '
                '${[for (final i in missing.take(8)) '$i ${s.perches[i].what}(${s.perches[i].tier})']}'
                ' — 素材(絵の一覧)の誤り。tools/garden_render の場所を足す');
      }
    });
  }

  test('H1: リス・タカがいま居る所を除いても、どの鳥の大きさ・どの幅でも、隣の一覧はつながっている(シャーロット)', () {
    final s = sceneOf('charlotte');
    final shapes = {for (final id in landIds('charlotte')) sizes[id]!};
    // ふだん(リス・タカ)/ 鷹が寄る途中・寄ったあと / リスだけの庭で、リスが寄る途中・寄ったあと。
    const states = [
      {'squirrel', 'hawk'},
      {'squirrel', 'hawk', 'hawk_near'},
      {'squirrel', 'hawk_near'},
      {'squirrel', 'squirrel_near'},
      {'squirrel_near'},
    ];
    for (final width in _widths) {
      for (final dpr in _dprs) {
        final scale = sceneScale(s, width, dpr);
        final named = anchorBoxesByName(s, scale);
        for (final shape in shapes) {
          for (final state in states) {
            bool ok(int i) =>
                s.perches[i].kind != 'water' &&
                !state.any((a) => birdBox(s.perches[i], shape, scale).hits(named[a]!));
            final nodes = [for (var i = 0; i < s.perches.length; i++) if (ok(i)) i];
            final seen = <int>{nodes.first};
            final queue = [nodes.first];
            while (queue.isNotEmpty) {
              final i = queue.removeLast();
              for (final j in s.neighbors[i]) {
                if (ok(j) && seen.add(j)) queue.add(j);
              }
            }
            expect(seen.length, nodes.length,
                reason: '幅$width 倍率$dpr 大きさ$shape $state: つながらない場所がある');
          }
        }
      }
    }
  });

  // ── H3・H2・H4: 段が変わる(顔ぶれが変わる・リスとタカで下がる と同じ形)──
  for (final land in _lands) {
    test('H3: $land で段が変わった鳥は、隣から隣へ跳んで $_maxHopsPerLeg 回までに行き先に着く。途中も重ならず、ほかは動かない',
        () {
      final rng = Random(1206 * _stress);
      final legs = <int>[];
      final gaps = <double>[];
      var trials = 0;
      var stuck = 0;
      for (final width in _widths) {
        for (final dpr in _dprs) {
          for (var k = 0; k < 10 * _stress; k++) {
            final w = _fourBirds(land, width, dpr, rng, sizes)
              ..why = '$land 幅$width 倍率$dpr 試行$k';
            for (var step = 0; step < 6; step++) {
              trials++;
              final ids = w.tier.keys.toList()..sort();
              final id = ids[rng.nextInt(ids.length)];
              final to = (_tiers.toList()..remove(w.tier[id]))[rng.nextInt(2)];
              final others = {
                for (final o in ids)
                  if (o != id) o: (w.hops.at[o], w.hops.goal[o])
              };
              final n0 = w.legs.length;
              w.setTier(id, to);
              w.rebuild();
              if (!w.settle()) break; // 本当に動けずに待っている(数えて、次の試行へ)
              expect(w.legs.length, n0 + 1, reason: '${w.why}: $id の区間が閉じない');
              expect(w.scene.perches[w.hops.at[id]!].tier, to, reason: '${w.why}: $id が $to に着いていない');
              for (final e in others.entries) {
                expect((w.hops.at[e.key], w.hops.goal[e.key]), e.value,
                    reason: '${w.why}: $id が移ったら ${e.key} まで動いた');
              }
            }
            legs.addAll(w.legs);
            gaps.addAll(w.gaps);
            stuck += w.stuck;
          }
        }
      }
      expect(trials, greaterThan(4 * 2 * 10 * _stress * 5));
      // 待ったまま動けないのは、手前の段が混んだときのごくまれな場合だけ。
      expect(stuck / trials, lessThan(0.01), reason: '待ったまま動けない鳥が多い($stuck / $trials)');
      expect(gaps, isNotEmpty);
      expect(gaps.reduce(max), lessThanOrEqualTo(kNeighborRadius));
      _stats['tier_change_$land'] = {
        'tier_changes': trials,
        'stuck': stuck,
        'legs': legs.length,
        'mean_hops': legs.reduce((a, b) => a + b) / legs.length,
        'max_hops': legs.reduce(max),
        'hops': gaps.length,
        'max_gap_m': gaps.reduce(max),
        'mean_gap_m': gaps.reduce((a, b) => a + b) / gaps.length,
      };
    });
  }

  // ── H2・H3・H4: 耳を澄ます(段が 2.0〜3.25秒ごとに変わる。追いつく前に次の変わり目が来る)──
  for (final land in _lands) {
    test('H2: $land で耳を澄ます(驚きも多めに)を固定の乱数で回しても、どの跳びも隣へ。重ならず、最後は着く',
        () {
      final rng = Random(2026 * _stress);
      final gaps = <double>[];
      final legs = <int>[];
      var rituals = 0, stuck = 0;
      for (final (width, dpr) in [(320.0, 2.625), (411.43, 2.625), (480.0, 3.0)]) {
        for (var k = 0; k < 4 * _stress; k++) {
          // 鷹のいる庭 / リスだけの庭(シャーロット)。京都に驚きは無い。
          final raptor = k.isEven;
          final scene = sceneOf(land);
          final w = _World(scene, sceneScale(scene, width, dpr), sizes,
              landBound(landIds(land), sizes),
              raptor: raptor)
            ..why = '$land 幅$width 倍率$dpr 儀式$k'
            ..maxLeg = _maxHopsPerLegRitual;
          final pool = [...biggestFour(land, sizes), ...landIds(land)];
          while (w.tier.length < 4) {
            final id = pool[rng.nextInt(pool.length)];
            if (w.tier.containsKey(id)) continue;
            w.tier[id] = _tiers[rng.nextInt(3)];
            w.jitter[id] = rng.nextDouble();
          }
          w.rebuild();
          w.settle();
          final ids = w.tier.keys.toList()..sort();
          final chance = scene.anchors.isEmpty ? 0.0 : 0.15;
          _ritual(w, rng, ids, scareChance: chance, raptor: raptor, seconds: 60);
          // 儀式が終わったら、記録上の段(会った回数の段)へ戻る。そこへも隣から隣へ着く。
          for (final id in ids) {
            w.setTier(id, _tiers[rng.nextInt(3)]);
          }
          w.moveAnimals(null);
          w.settle();
          gaps.addAll(w.gaps);
          legs.addAll(w.legs);
          rituals++;
          stuck += w.stuck;
        }
      }
      expect(gaps.length, greaterThan(100), reason: '跳びが少なすぎて試験になっていない');
      expect(gaps.reduce(max), lessThanOrEqualTo(kNeighborRadius));
      // 待ったまま動けない鳥(手前の段が混んだときだけ)は、ごくまれ。
      expect(stuck / rituals, lessThan(0.05), reason: '待ったまま動けない鳥が多い($stuck / $rituals 回)');
      _stats['ritual_$land'] = {
        'rituals': rituals,
        'stuck_birds_at_end': stuck,
        'hops': gaps.length,
        'max_gap_m': gaps.reduce(max),
        'legs_completed': legs.length,
        'mean_hops_per_completed_leg': legs.reduce((a, b) => a + b) / legs.length,
        'max_hops_per_completed_leg': legs.reduce(max),
      };
    });
  }

  // ── H5: つつく ──
  for (final land in _lands) {
    test('H5: $land でつつくと、同じ段の空いた隣へ1回だけ跳ぶ。隣が空いていなければ動かない', () {
      final rng = Random(56 * _stress);
      var hopped = 0, stayed = 0;
      for (final width in _widths) {
        for (final dpr in _dprs) {
          final w = _fourBirds(land, width, dpr, rng, sizes)..why = '$land 幅$width 倍率$dpr';
          for (var k = 0; k < 30 * _stress; k++) {
            final ids = w.tier.keys.toList()..sort();
            final id = ids[rng.nextInt(ids.length)];
            final from = w.hops.at[id]!;
            expect(w.hops.settled(id), isTrue);
            final n0 = w.gaps.length;
            w.jitter[id] = rng.nextDouble();
            w.rebuild(reroll: {id});
            final goal = w.hops.goal[id]!;
            if (goal == from) {
              stayed++;
              // 本当に空いた隣が無い(ほかの鳥の行き先・いる場所・リス・タカの居場所・池)。
              for (final j in w.scene.neighbors[from]) {
                final p = w.scene.perches[j];
                if (p.tier != w.tier[id] || !canPerch(id, p)) continue;
                final b = w.box(id, j);
                final blocked = w.anchors.values.any(b.hits) ||
                    [
                      for (final o in ids)
                        if (o != id) ...[
                          w.box(o, w.hops.goal[o]!),
                          for (final q in w.hops.busyOf(o)) w.box(o, q)
                        ]
                    ].any(b.hits);
                // 空いていても、そこに止まるとだれかを閉じ込める(行ける段が減る)なら跳ばない。
                expect(blocked || w.trapsIfParkedAt(id, j), isTrue,
                    reason: '${w.why}: $id の隣 $j が空いているのに動かない');
              }
              expect(w.gaps.length, n0, reason: '動かないのに跳んだ');
            } else {
              hopped++;
              expect(w.scene.perches[goal].tier, w.tier[id]);
              expect(w.scene.neighbors[from], contains(goal), reason: '${w.why}: つついて隣でない場所へ');
              expect(w.gaps.length, n0 + 1, reason: '${w.why}: つついて1回で着かない');
              w.settle();
            }
          }
        }
      }
      expect(hopped, greaterThan(stayed), reason: 'つついてもほとんど動かない($hopped / $stayed)');
      _stats['tap_$land'] = {'hopped': hopped, 'stayed': stayed};
    });
  }

  // ── H7: 互いにふさいだら、よける ──
  test('H7: 途中で止まった2羽が細い道で向き合ったら、1羽が横の空いた場所へよけて、2羽とも着く', () {
    // 一本道 A-B-C-D-E(となりの絵どうしは重なる)と、B と C の横の空き地 S(中の段)。
    // X は B にいて E へ、Y は D にいて A へ。どちらも次の場所(C)が相手の絵にかかって進めない。
    final s = _tinyScene('h7_corridor', [
      (100, 500, 'b3', 0, 0), // 0 A
      (160, 500, 'b3', 2, 0), // 1 B
      (220, 500, 'b3', 4, 0), // 2 C
      (280, 500, 'b3', 6, 0), // 3 D
      (340, 500, 'b3', 8, 0), // 4 E
      (190, 600, 'b2', 3, 1.5), // 5 S(B と C の隣)
    ]);
    const small = (w: 18, h: 16);
    final w = _World(s, 1.0, {'x': small, 'y': small}, small)..why = 'H7';
    w.tier.addAll({'x': 'b3', 'y': 'b3'});
    w.jitter.addAll({'x': 0.5, 'y': 0.5});
    w.hops.goal = {'x': 4, 'y': 0};
    w.hops.at.addAll({'x': 1, 'y': 3});
    w.rebuild();
    expect(w.settle(), isTrue, reason: '向き合ったまま動けない ${w.dump()}');
    expect(w.hops.at, {'x': 4, 'y': 0});
    expect(w.hopLog.first, (id: 'x', from: 1, to: 5), reason: 'X が横の空き地へよけていない');
  });

  // ── H8: 閉じ込めない ──
  test('H8: 来た鳥は、ほかの鳥のいる行き止まりの出口に止まらない(ゆらぎがそこを指しても)', () {
    // 一本道 F(中の段)-A-B-C-E(奥の段。となりの絵どうしは重なる)。B の上に行き止まりの D。
    // P は D にいる。Q が奥の段に来る。A・B・C に止まると P は D から出られない。E なら出られる。
    final s = _tinyScene('h8_deadend', [
      (100, 500, 'b3', 0, 0), // 0 A
      (160, 500, 'b3', 2, 0), // 1 B
      (160, 380, 'b3', 2, -2), // 2 D(B だけの隣)
      (40, 500, 'b2', -2, 0), // 3 F
      (220, 500, 'b3', 4, 0), // 4 C
      (280, 500, 'b3', 6, 0), // 5 E
    ]);
    const small = (w: 18, h: 16);
    for (var k = 0; k < 20; k++) {
      final m = placeBirds(
        scene: s,
        scale: 1.0,
        bound: small,
        previous: {'p': 2},
        birds: [
          const SceneBird('p', 'b3', small, 0.5),
          SceneBird('q', 'b3', small, k / 20),
        ],
      );
      expect(m['p'], 2);
      expect(m['q'], 5, reason: 'ゆらぎ ${k / 20}: Q が ${m['q']} に止まって P を閉じ込める');
    }
  });

  // ── H6: 画面の上で ──
  testWidgets('H6: 画面の上でも、奥の木の鳥は隣から隣へ跳んで手前に着く。ほかの鳥は1ピクセルも動かない',
      (tester) async {
    final s = sceneOf('kyoto');
    final log = <({String id, int from, int to})>[];
    TreeScene.debugHops = log;
    addTearDown(() => TreeScene.debugHops = null);
    PerchedBird bird(String id, String depth) => PerchedBird(
        id: id,
        english: id,
        depth: depth,
        chibi: 'assets/sprites/chibi/$id.png',
        dots: sizes[id]);
    Widget scene(List<PerchedBird> birds) => MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 411.43,
                child: TreeScene(
                    scene: s, birds: birds, bound: landBound(landIds('kyoto'), sizes), life: false),
              ),
            ),
          ),
        );
    Offset at(String id) => tester.getTopLeft(find.byKey(ValueKey('perch_$id')));
    await tester.pumpWidget(scene([bird('mejiro', 'b3'), bird('enaga', 'b3'), bird('suzume', 'b2')]));
    await tester.pump();
    expect(log, isEmpty, reason: '来たばかりの鳥は、その場に現れる(跳んでこない)');
    final enaga = at('enaga'), suzume = at('suzume');
    // メジロの記録上の段が、奥から手前へ(耳を澄まして近づいた)。
    await tester.pumpWidget(scene([bird('mejiro', 'b1'), bird('enaga', 'b3'), bird('suzume', 'b2')]));
    final seen = <Offset>{};
    for (var i = 0; i < 60 * 15; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      seen.add(at('mejiro'));
      expect(at('enaga'), enaga, reason: 'エナガが動いた');
      expect(at('suzume'), suzume, reason: 'スズメが動いた');
    }
    expect(log, isNotEmpty);
    expect(log.length, greaterThanOrEqualTo(2), reason: '奥の木から手前までは1回では跳べない');
    expect(log.length, lessThanOrEqualTo(_maxHopsPerLeg));
    for (var i = 0; i < log.length; i++) {
      final h = log[i];
      expect(h.id, 'mejiro');
      expect(perchGap(s.perches[h.from], s.perches[h.to]), lessThanOrEqualTo(kNeighborRadius));
      if (i > 0) expect(h.from, log[i - 1].to, reason: '跳びがつながっていない(飛ばした)');
    }
    expect(s.perches[log.first.from].tier, 'b3');
    expect(s.perches[log.last.to].tier, 'b1', reason: '手前の段に着いていない');
    expect(seen.length, greaterThan(log.length * 3), reason: '途中を通って跳ぶ(瞬間移動しない)');
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '着いたあとも描き直している');
  });
}
