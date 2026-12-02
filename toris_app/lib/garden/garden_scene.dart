/// 庭の情景の**絵と鳥の置き場所**(設計 `2026-12-02_庭の絵をアプリに入れる_設計.md` §2・§4)。
///
/// CEO 2026-12-02「理解した 続けて 実装ベースで」— 庭は**先に描いた1枚の絵**
/// (`tools/garden_render/` で実物スキャンの CC0 素材から描いたもの)と、その上の
/// **ちびドットの鳥**。アプリは絵を出し、鳥をくっきり置くだけ(3D の計算はしない)。
/// 朝昼夜・季節で絵は変えない(計算の季節・時刻はそのまま。`2026-12-02_庭の見た目_決定と作り方.md`)。
///
/// 絵と一覧は `assets/garden/{name}.jpg` と `{name}.json`(PJ管理部長が `render.py --app` で書く)。
/// 一覧の `perches` は鳥の**足の点**(ちびドットのいちばん下の行の、横の真ん中。絵の画素)と、
/// 近さ(`tier`: b1 手前・b2 中・b3 奥)・その場所の1ドット(`dot`、絵の幅 `w` のとき)・
/// 大分け(`kind`)・平らな面か(`surface`)・影の向き(`shadow`)・カメラからの距離(`d`)。
///
/// この画面の判定は全部ここの**純粋な関数**にして試験する(`06_監査.md` §4)。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show rootBundle;

import 'chibi.dart' show ChibiSize, kChibiFallback;

/// 土地 → 絵の名前。京都 = 里山、シャーロット = 裏庭(設計 §1)。
const Map<String, String> kSceneOfBiome = {
  'kyoto': 'satoyama',
  'charlotte': 'backyard',
};

/// リス・タカのちびドットの大きさ(`assets/sprites/animals/`。`tools/chibi_animals.py` が書く。
/// 試験が PNG の見出しと照らし合わせる)。
const Map<String, ChibiSize> kAnimalDots = {
  'squirrel': (w: 24, h: 22),
  'hawk': (w: 25, h: 22),
};

/// 情景の幅の上限(論理px)。タブレットでは真ん中に置く(設計 §3)。
const double kSceneMaxWidth = 560;

/// 鳥の止まれる場所1つ。座標は絵の画素。
class ScenePerch {
  /// 足の点。
  final double x;
  final double y;

  /// 近さ。b1 手前・b2 中・b3 奥。
  final String tier;

  /// 絵の幅 `w` のときの1ドットの画素数(b1=6・b2=5・b3=4)。
  final int dot;

  /// 大分け。branch / shrub / flat / ground / water / feeder。
  final String kind;

  /// 細かい中身(見る用)。
  final String what;

  /// 平らな面の上か。true のときだけ足元に影を描く(枝の上は描かない)。
  final bool surface;

  /// 高さ0.1mの物の影が伸びる向きと長さ(絵の画素)。
  final double shadowX;
  final double shadowY;

  /// カメラからの距離。大きいほど遠い(遠い鳥から描く)。
  final double d;

  const ScenePerch({
    required this.x,
    required this.y,
    required this.tier,
    required this.dot,
    required this.kind,
    this.what = '',
    this.surface = false,
    this.shadowX = 0,
    this.shadowY = 0,
    this.d = 0,
  });

  factory ScenePerch.fromJson(Map<String, dynamic> j) {
    final sh = (j['shadow'] as List?) ?? const [0, 0];
    return ScenePerch(
      x: (j['x'] as num).toDouble(),
      y: (j['y'] as num).toDouble(),
      tier: '${j['tier']}',
      dot: (j['dot'] as num).toInt(),
      kind: '${j['kind']}',
      what: '${j['what'] ?? ''}',
      surface: j['surface'] == true,
      shadowX: (sh.isNotEmpty ? sh[0] as num : 0).toDouble(),
      shadowY: (sh.length > 1 ? sh[1] as num : 0).toDouble(),
      d: ((j['d'] as num?) ?? 0).toDouble(),
    );
  }
}

/// リスとタカの居場所(シャーロット。設計 §5)。座標は絵の画素(足の点)。
class SceneAnchor {
  final double x;
  final double y;
  final int dot;

  /// カメラからの距離(遠いものから描く)。
  final double d;
  const SceneAnchor(this.x, this.y, this.dot, [this.d = 0]);
}

/// 1枚の絵と、その上の場所の一覧。
class GardenSceneData {
  final String name;
  final String image;
  final int w;
  final int h;

  /// 絵の霞の色。奥の鳥を寄せる色(b3 10%・b2 5%)。
  final Color air;

  /// 絵の平均色。読み込み中に埋める色(設計 §3。`render.py --app` が json の `bg` に書く)。
  final Color bg;
  final List<ScenePerch> perches;
  final Map<String, SceneAnchor> anchors;

  const GardenSceneData({
    required this.name,
    required this.image,
    required this.w,
    required this.h,
    required this.air,
    required this.perches,
    this.bg = const Color(0xFF7D836E),
    this.anchors = const {},
  });

  String get imageAsset => 'assets/garden/$image';

  factory GardenSceneData.fromJson(String name, Map<String, dynamic> j) {
    final anchors = <String, SceneAnchor>{};
    final a = j['anchors'];
    if (a is Map) {
      a.forEach((k, v) {
        if (v is Map && v['x'] is num && v['y'] is num) {
          anchors['$k'] = SceneAnchor(
              (v['x'] as num).toDouble(),
              (v['y'] as num).toDouble(),
              ((v['dot'] as num?) ?? 5).toInt(),
              ((v['d'] as num?) ?? 0).toDouble());
        }
      });
    }
    return GardenSceneData(
      name: name,
      image: '${j['image']}',
      w: (j['w'] as num).toInt(),
      h: (j['h'] as num).toInt(),
      air: _hex('${j['air'] ?? '#c4d2dc'}'),
      bg: j['bg'] is String ? _hex('${j['bg']}') : _hex('${j['air'] ?? '#c4d2dc'}'),
      perches: [
        for (final p in (j['perches'] as List? ?? const []))
          ScenePerch.fromJson((p as Map).cast<String, dynamic>()),
      ],
      anchors: anchors,
    );
  }

  static Color _hex(String s) {
    final h = s.startsWith('#') ? s.substring(1) : s;
    return Color(int.parse('FF$h', radix: 16));
  }

  static final Map<String, GardenSceneData?> _cache = {};

  /// 読み込む(1回だけ)。無い・読めないときは null(庭は絵の無い箱のまま。落ちない)。
  static Future<GardenSceneData?> load(String name) async {
    if (_cache.containsKey(name)) return _cache[name];
    GardenSceneData? out;
    try {
      final raw = await rootBundle.loadString('assets/garden/$name.json');
      out = GardenSceneData.fromJson(
          name, (jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      out = null;
    }
    _cache[name] = out;
    return out;
  }

  /// 読み込み済みのもの(まだなら null)。
  static GardenSceneData? cached(String name) => _cache[name];

  /// 試験用: 読み込み済みとして入れる。
  static void putForTest(GardenSceneData data) => _cache[data.name] = data;
}

// ── 鳥ごとの好み(設計 §4 の表)────────────────────────────────
// **見た目の置き場所だけで、食物網の主張ではない。**

const List<String> _kTreeFirst = ['branch', 'shrub', 'flat'];
const List<String> _kGroundFirst = ['ground', 'flat'];
const List<String> _kFeederFirst = ['feeder', 'branch', 'shrub'];

/// 鳥 → 好む場所の大分けの順。ここに無い鳥は、その段のどこでも。
const Map<String, List<String>> kPerchPrefs = {
  // 枝 → 茂み → 平ら
  'enaga': _kTreeFirst, 'hiyodori': _kTreeFirst, 'mejiro': _kTreeFirst,
  'kibitaki': _kTreeFirst, 'uso': _kTreeFirst, 'tsubame': _kTreeFirst,
  'kogera': _kTreeFirst, 'shijukara': _kTreeFirst, 'yamagara': _kTreeFirst,
  'mozu': _kTreeFirst, 'ikaru': _kTreeFirst, 'shime': _kTreeFirst,
  'kawarahiwa': _kTreeFirst, 'kakesu': _kTreeFirst, 'jou_bitaki': _kTreeFirst,
  'cedar_waxwing': _kTreeFirst, 'eastern_bluebird': _kTreeFirst,
  'pileated_woodpecker': _kTreeFirst, 'ruby_throated_hummingbird': _kTreeFirst,
  // 茂み → 枝 / 茂み → 地面
  'uguisu': ['shrub', 'branch'],
  'carolina_wren': ['shrub', 'ground'],
  // 地面 → 平ら
  'suzume': _kGroundFirst, 'hakusekirei': _kGroundFirst, 'kijibato': _kGroundFirst,
  'hashibuto': _kGroundFirst, 'hibari': _kGroundFirst, 'aoji': _kGroundFirst,
  'shirohara': _kGroundFirst, 'american_robin': _kGroundFirst,
  'brown_thrasher': _kGroundFirst, 'song_sparrow': _kGroundFirst,
  'mourning_dove': _kGroundFirst,
  // 平ら → 地面 / 平ら → 枝(池の石)
  'isohiyodori': ['flat', 'ground'],
  'kawasemi': ['flat', 'branch'],
  // 水 → 地面(池の浅瀬はアオサギだけ)
  'aosagi': ['water', 'ground'],
  // 餌台 → 枝 → 茂み
  'northern_cardinal': _kFeederFirst, 'blue_jay': _kFeederFirst,
  'carolina_chickadee': _kFeederFirst, 'tufted_titmouse': _kFeederFirst,
  'house_finch': _kFeederFirst, 'american_goldfinch': _kFeederFirst,
  'downy_woodpecker': _kFeederFirst, 'red_bellied_woodpecker': _kFeederFirst,
};

/// その鳥が好む場所の順。
List<String> perchPrefsOf(String birdId) => kPerchPrefs[birdId] ?? const [];

/// その鳥が [p] に降りられるか。池の浅瀬(`water`)はアオサギだけ(設計 §2)。
bool canPerch(String birdId, ScenePerch p) =>
    p.kind != 'water' || perchPrefsOf(birdId).contains('water');

// ── 大きさと位置(物理px)────────────────────────────────────

/// 絵の1画素 → 情景の物理px([sceneWidth] 論理px × 倍率 / 絵の幅)。
double sceneScale(GardenSceneData scene, double sceneWidth, double devicePixelRatio) =>
    sceneWidth * devicePixelRatio / scene.w;

/// 1ドットの物理px = max(1, round(`dot` × 情景の物理pxの幅 / `w`))(設計 §4)。
int perchDotPhysical(int dot, double scale) => max(1, (dot * scale).round());

/// 鳥の絵の四角(物理px。情景の左上から)。足の点が、いちばん下の行の横の真ん中。
class BirdBox {
  final int left;
  final int top;
  final int right;
  final int bottom;

  /// この四角での1ドットの物理px。
  final int dot;
  const BirdBox(this.left, this.top, this.right, this.bottom, this.dot);

  int get width => right - left;
  int get height => bottom - top;

  /// 1ドットのすき間込みで重なるか(すき間はどちらか大きいほうのドット)。
  bool hits(BirdBox o) {
    final g = max(dot, o.dot);
    return left - g < o.right &&
        o.left - g < right &&
        top - g < o.bottom &&
        o.top - g < bottom;
  }

  @override
  String toString() => 'BirdBox($left,$top,$right,$bottom @$dot)';
}

/// 足の点(物理px)。
({int x, int y}) footPhysical(double x, double y, double scale) =>
    (x: (x * scale).round(), y: (y * scale).round());

/// 足の点 [fx], [fy](物理px)に、[size] ドットの鳥を1ドット [dot] 物理pxで置いた四角。
BirdBox boxAt(int fx, int fy, ChibiSize size, int dot) {
  final bw = size.w * dot;
  final bh = size.h * dot;
  final left = fx - bw ~/ 2;
  return BirdBox(left, fy - bh, left + bw, fy, dot);
}

/// [p] に [size] の鳥を置いた四角。
BirdBox birdBox(ScenePerch p, ChibiSize size, double scale) {
  final f = footPhysical(p.x, p.y, scale);
  return boxAt(f.x, f.y, size, perchDotPhysical(p.dot, scale));
}

/// リス・タカの居場所(anchors **4か所すべて**)の四角。鳥はここを**いつも**避ける
/// (CEO 確認 2026-12-02。リス・タカが今いるかに関係なく外す — 後から現れて重なるのを防ぐ)。
/// `squirrel*` はリスの絵、`hawk*` はタカの絵の大きさで、その anchor の dot で。
List<BirdBox> anchorBoxes(GardenSceneData scene, double scale) => [
      for (final e in scene.anchors.entries)
        boxAt(
          footPhysical(e.value.x, e.value.y, scale).x,
          footPhysical(e.value.x, e.value.y, scale).y,
          kAnimalDots[e.key.startsWith('squirrel') ? 'squirrel' : 'hawk']!,
          perchDotPhysical(e.value.dot, scale),
        ),
    ];

// ── 置き方(設計 §4)─────────────────────────────────────────

/// 置く鳥1羽。
class SceneBird {
  final String id;

  /// 近さ(b1 手前・b2 中・b3 奥)。`depthOf` と儀式の `branch` のまま。
  final String tier;
  final ChibiSize size;

  /// 鳥ごとのゆらぎ(0〜1)。どの場所にするかを決める。
  final double jitter;
  const SceneBird(this.id, this.tier, this.size, this.jitter);
}

/// 段ごとの「その土地のいちばん大きい鳥」の四角(先読み用)。縮尺ごとに作り直す。
class _Generic {
  final Map<String, List<BirdBox>> byTier;
  _Generic(this.byTier);
}

final Map<String, _Generic> _genericCache = {};

_Generic _generic(GardenSceneData scene, double scale, ChibiSize bound,
    List<BirdBox> obstacles) {
  final key = '${scene.name}|$scale|${bound.w}x${bound.h}|'
      '${scene.perches.length}|${obstacles.length}';
  return _genericCache.putIfAbsent(key, () {
    final m = <String, List<BirdBox>>{};
    for (final p in scene.perches) {
      if (p.kind == 'water') continue; // 誰が来ても使えるところだけ
      final b = birdBox(p, bound, scale);
      if (obstacles.any(b.hits)) continue; // リス・タカの居場所にかかる場所は使えない
      (m[p.tier] ??= []).add(b);
    }
    for (final l in m.values) {
      l.sort((a, b) =>
          a.right != b.right ? a.right.compareTo(b.right) : a.top.compareTo(b.top));
    }
    return _Generic(m);
  });
}

/// [boxes] の中から、[fixed] と重ならず互いにも重ならない [need] 個を選べるか。
bool _room(List<BirdBox> boxes, List<BirdBox> fixed, int need) {
  if (need <= 0) return true;
  final chosen = <BirdBox>[];
  bool dfs(int from, int left) {
    if (left == 0) return true;
    for (var j = from; j < boxes.length; j++) {
      final b = boxes[j];
      var ok = true;
      for (final f in fixed) {
        if (b.hits(f)) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      for (final c in chosen) {
        if (b.hits(c)) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      chosen.add(b);
      if (dfs(j + 1, left - 1)) return true;
      chosen.removeLast();
    }
    return false;
  }

  return dfs(0, need);
}

/// 鳥の置き場所を決める(**純粋な関数**)。戻り値は 鳥ID → `scene.perches` の番号。
///
/// 1. [previous] で置いていた場所は、**段が同じで [reroll] に入っていなければそのまま**
///    (1羽が動いても、ほかは1pxも動かない)。
/// 2. 残り(新しく来た・段が変わった・つつかれた鳥)を ID 順に1羽ずつ選ぶ。
///    - その鳥の段(tier)の場所から。池の浅瀬はアオサギだけ。つつかれた鳥は、いまの場所を除く。
///    - **ほかの鳥の絵と重なる場所(1ドットのすき間込み)は選ばない**(段をまたいでも)。
///      **リス・タカの居場所(anchors 4か所)にかかる場所も選ばない**([anchorBoxes])。
///    - **先読み**: 置いたあとも、どの段にも「あと (最大羽数 − その段の羽数) 羽」の
///      いちばん大きい鳥([bound])が入る余地が残る場所だけを選ぶ。これが無いと、
///      大きい鳥が先に散らばったとき、あとから来た鳥の置き場所が無くなる
///      (2026-12-02 に試すと 28,800 回中 37 回。先読みありは 0 回)。
///    - 好み([kPerchPrefs])の大分けを順に見て、その中から [SceneBird.jitter] で1つ。
///      好みの場所が空いていなければ、その段のどこでも。
/// 3. どこも空いていないとき(起きない約束。`tree_scene_test.dart` が見る)は、前の場所か、
///    その段の最初の場所に置く。
Map<String, int> placeBirds({
  required GardenSceneData scene,
  required double scale,
  required List<SceneBird> birds,
  Map<String, int> previous = const {},
  Set<String> reroll = const {},
  ChibiSize bound = kChibiFallback,
  int maxBirds = 4,
}) {
  final sorted = [...birds]..sort((a, b) => a.id.compareTo(b.id));
  final perches = scene.perches;
  final out = <String, int>{};
  final boxes = <String, BirdBox>{};
  // リス・タカの居場所(4か所)は、いつも避ける。
  final obstacles = anchorBoxes(scene, scale);

  bool freeOf(BirdBox b, [String? except]) {
    for (final o in obstacles) {
      if (b.hits(o)) return false;
    }
    for (final e in boxes.entries) {
      if (e.key != except && b.hits(e.value)) return false;
    }
    return true;
  }

  // 1. そのまま置いておける鳥。
  final todo = <SceneBird>[];
  for (final b in sorted) {
    final prev = previous[b.id];
    if (prev != null &&
        prev >= 0 &&
        prev < perches.length &&
        !reroll.contains(b.id) &&
        perches[prev].tier == b.tier &&
        canPerch(b.id, perches[prev])) {
      final box = birdBox(perches[prev], b.size, scale);
      if (freeOf(box)) {
        out[b.id] = prev;
        boxes[b.id] = box;
        continue;
      }
    }
    todo.add(b);
  }

  // 2. 選び直す鳥。
  final generic = _generic(scene, scale, bound, obstacles);
  for (final b in todo) {
    final exclude = reroll.contains(b.id) ? previous[b.id] : null;
    final cands = <int>[];
    for (var i = 0; i < perches.length; i++) {
      final p = perches[i];
      if (p.tier != b.tier || i == exclude || !canPerch(b.id, p)) continue;
      cands.add(i);
    }
    final free = [
      for (final i in cands)
        if (freeOf(birdBox(perches[i], b.size, scale))) i
    ];
    // 先読み: 置いたあとも、どの段にも余地が残るか。
    final counts = <String, int>{};
    for (final id in out.keys) {
      final t = perches[out[id]!].tier;
      counts[t] = (counts[t] ?? 0) + 1;
    }
    counts[b.tier] = (counts[b.tier] ?? 0) + 1;
    final fixedNow = [...obstacles, ...boxes.values];
    final keep = <int>[];
    for (final i in free) {
      final f2 = [...fixedNow, birdBox(perches[i], b.size, scale)];
      var ok = true;
      for (final e in generic.byTier.entries) {
        if (!_room(e.value, f2, maxBirds - (counts[e.key] ?? 0))) {
          ok = false;
          break;
        }
      }
      if (ok) keep.add(i);
    }
    var pool = keep.isNotEmpty ? keep : free;
    if (pool.isEmpty) {
      // 起きない約束(一覧の側で場所を用意している)。落ちずに、前の場所かその段の最初へ。
      final fallback = (exclude ?? previous[b.id]) ??
          (cands.isNotEmpty ? cands.first : null);
      if (fallback == null) continue;
      out[b.id] = fallback;
      boxes[b.id] = birdBox(perches[fallback], b.size, scale);
      continue;
    }
    for (final kind in perchPrefsOf(b.id)) {
      final sub = [for (final i in pool) if (perches[i].kind == kind) i];
      if (sub.isNotEmpty) {
        pool = sub;
        break;
      }
    }
    pool.sort((x, y) {
      final px = perches[x], py = perches[y];
      return px.x != py.x ? px.x.compareTo(py.x) : px.y.compareTo(py.y);
    });
    final pick = pool[min(pool.length - 1, (b.jitter.clamp(0.0, 1.0) * pool.length).floor())];
    out[b.id] = pick;
    boxes[b.id] = birdBox(perches[pick], b.size, scale);
  }
  return out;
}

/// その土地でいちばん大きい鳥の枠(幅も高さもいちばん大きいもの。先読みに使う)。
ChibiSize landBound(Iterable<String> ids, Map<String, ChibiSize> sizes) {
  var w = kChibiFallback.w, h = kChibiFallback.h;
  for (final id in ids) {
    final s = sizes[id] ?? kChibiFallback;
    w = max(w, s.w);
    h = max(h, s.h);
  }
  return (w: w, h: h);
}
