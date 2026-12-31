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

  /// 庭の中の位置(メートル。x 右・y 上・z カメラのほう)。鳥を**隣の場所へだけ**移すのに使う
  /// (設計 §4。2026-12-06 から json の `g`)。無い一覧(古い形)では null で、どこの隣にもならない。
  final ({double x, double y, double z})? g;

  /// 植えた物の上の場所なら、その植物の ID(イネ・ススキのそばの地面も、その植物の場所)。
  /// 庭の絵そのものの場所は null(CEO 2026-12-13「植える植物わどこだ」。`planted_scene.dart`)。
  final String? plant;

  /// 植えた物の上の場所なら、その植える場所の番号(1〜4)。
  final int? spot;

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
    this.g,
    this.plant,
    this.spot,
  });

  factory ScenePerch.fromJson(Map<String, dynamic> j) {
    final sh = (j['shadow'] as List?) ?? const [0, 0];
    final gj = j['g'];
    return ScenePerch(
      g: (gj is List && gj.length >= 3 && gj.every((v) => v is num))
          ? (
              x: (gj[0] as num).toDouble(),
              y: (gj[1] as num).toDouble(),
              z: (gj[2] as num).toDouble()
            )
          : null,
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
      plant: j['plant'] is String ? j['plant'] as String : null,
      spot: j['spot'] is num ? (j['spot'] as num).toInt() : null,
    );
  }
}

/// 庭の絵に重ねる、植えた物の切り抜き1枚(CEO 2026-12-13「植える植物わどこだ」)。
/// 座標は絵の画素。切り抜きを植物なしの絵に (x0, y0) で重ねると、植物を描き込んだ絵とほぼ同じになる
/// (`tools/garden_render/cutouts.py`。差は平均 1/255 未満)。
class ScenePlant {
  /// 植物の ID(`plants.json`)。
  final String kind;

  /// 植える場所の番号(1〜4)。
  final int spot;

  /// 切り抜きのアセットのパス(`assets/garden/plants/<土地>/<kind>_<spot>.webp`)。
  final String asset;

  /// 置く位置と大きさ(絵の画素)。
  final int x0;
  final int y0;
  final int w;
  final int h;

  /// 植物のカメラからの距離(m)。遠いものから重ねる。
  final double d;

  /// 季節の姿ごとの切り抜き(姿の名前 `SeasonState.name` → アセットのパス)。[asset] と同じ四角。
  /// 空なら、季節は今までどおり色と点で重ねる。あれば絵を替えるだけで、何も重ねない。
  final Map<String, String> states;

  /// 切り抜きに足元の影まで描いてある(足元の楕円を足さない)。
  final bool grounded;

  /// 季節の姿 [state] の切り抜き(描いていない姿・季節なしは、ふだんの姿)。
  String assetFor(String? state) => states[state] ?? asset;

  const ScenePlant({
    this.states = const {},
    this.grounded = false,
    required this.kind,
    required this.spot,
    required this.asset,
    required this.x0,
    required this.y0,
    required this.w,
    required this.h,
    required this.d,
  });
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

  /// 土地の絵そのものの名前(`satoyama` / `backyard`)。植えた物を重ねた絵([plantedScene])でも、
  /// もとの土地の絵の名前。土地の絵そのものなら [name] と同じ。
  final String base;

  /// 絵に重ねる植えた物の切り抜き(**遠いものから**。[plantedScene] が作る)。土地の絵そのものなら空。
  final List<ScenePlant> plants;

  /// 場所ごとの鍵(植えた物が変わっても、残った場所を引き直すため。[perchKey])。null なら番号のまま。
  final List<String>? keys;

  /// 絵を描いたときの問い合わせ(`render.py` が json の `query` に書く)。植えた物の切り抜きが
  /// 同じ絵から作られたかを確かめるのに使う。無い一覧では null。
  final String? query;

  const GardenSceneData({
    required this.name,
    required this.image,
    required this.w,
    required this.h,
    required this.air,
    required this.perches,
    this.bg = const Color(0xFF7D836E),
    this.anchors = const {},
    String? base,
    this.plants = const [],
    this.keys,
    this.query,
  }) : base = base ?? name;

  /// 場所 [i] の鍵。土地の絵の場所は `g<番号>`、植えた物の場所は `p<植物>@<場所>#<番号>`
  /// ([plantedScene])。植えた物が変わって番号がずれても、同じ場所は同じ鍵。
  String perchKey(int i) => keys?[i] ?? 'g$i';

  /// 場所ごとの**隣**(`neighbors[i]` = 場所 i から庭の中で [kNeighborRadius] 以内の場所の番号、昇順)。設計 §4。
  /// json を読んだときに [perchNeighbors] で作る(ほかの作り方なら、最初に聞かれたときに作る)。
  List<List<int>> get neighbors => _neighbors[this] ??= perchNeighbors(perches);

  static final Expando<List<List<int>>> _neighbors = Expando();

  String get imageAsset => 'assets/garden/$image';

  /// 絵そのものを淡く描いてある土地(`render.py` の `pale=1`)。植えた物が庭から見分けられるように
  /// (CEO 2026-12-30「背景の草とかグレーでわかりやすい」)。このときは背景の色の行列(案B)を掛けず、
  /// 植えた物は描いた色のまま出す。
  bool get pale => (query ?? '').split('&').contains('pale=1');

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
    final perches = [
      for (final p in (j['perches'] as List? ?? const []))
        ScenePerch.fromJson((p as Map).cast<String, dynamic>()),
    ];
    final data = GardenSceneData(
      name: name,
      image: '${j['image']}',
      w: (j['w'] as num).toInt(),
      h: (j['h'] as num).toInt(),
      air: _hex('${j['air'] ?? '#c4d2dc'}'),
      bg: j['bg'] is String ? _hex('${j['bg']}') : _hex('${j['air'] ?? '#c4d2dc'}'),
      perches: perches,
      anchors: anchors,
      query: j['query'] is String ? j['query'] as String : null,
    );
    // 隣の一覧は、読んだときに1回だけ作る(純粋な関数)。
    _neighbors[data] = perchNeighbors(perches);
    return data;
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
const List<String> _kShrubFirst = ['shrub', 'branch', 'flat'];
const List<String> _kFeederFirst = ['feeder', 'branch', 'shrub'];

/// 京都の種を食べる鳥6種(シジュウカラ・ヤマガラ・カワラヒワ・イカル・シメ・カケス)。
/// 餌台 → 枝 → 茂み → 平ら(CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)。
///
/// シャーロットの [_kFeederFirst] と同じく**餌台を最初に**選ぶ。違いは最後に「平ら」が残ること:
/// 里山の手前の段(b1)には枝も茂みも無く、平らと地面だけ。[_kFeederFirst] のままだと、
/// 今まで平らを選んでいたこの6種が、手前の段で半分ほど地面に降りるようになる
/// (2026-12-13 に置き場所を 18,000 通り記録して比べた: 1,458 通りが変わった)。
/// これなら**里山の絵に餌台の場所が入るまでは、今までの [_kTreeFirst] と1か所も変わらない**
/// (同じ記録で 0 通り)。餌台の場所が入ると、その段では餌台を先に選ぶ。
const List<String> _kFeederThenTree = ['feeder', ..._kTreeFirst];

/// 鳥 → 好む場所の大分けの順(ゾーン)。ここに無い鳥は、その段のどこでも。
// 見直し(issue #63、CEO 12/26「地面にいすぎるのはなんかいまいち、基本木の上とか草の上」):
// **地面を主にするのは地上性の鳥だけ**(ヒバリ・ハクセキレイ・シロハラ・コマドリ類のロビン・ブラウンスラッシャー)。
// ほかの鳥は枝・茂み(草の上)・平らな物(石・丸太・切り株・テーブル)・餌台・水辺のどれかが先で、
// 地面は**ほかに空きが無いときの最後**。種ごとの理由は `docs/team/proposals/2026-12-26_…` §3 の表。
// **見た目の置き場所だけで、食物網・来訪・登録の数字は変えない。**
const Map<String, List<String>> kPerchPrefs = {
  // 枝 → 茂み → 平ら
  'enaga': _kTreeFirst, 'hiyodori': _kTreeFirst, 'mejiro': _kTreeFirst,
  'kibitaki': _kTreeFirst, 'uso': _kTreeFirst, 'tsubame': _kTreeFirst,
  'kogera': _kTreeFirst, 'mozu': _kTreeFirst, 'jou_bitaki': _kTreeFirst,
  'cedar_waxwing': _kTreeFirst, 'eastern_bluebird': _kTreeFirst,
  'pileated_woodpecker': _kTreeFirst, 'ruby_throated_hummingbird': _kTreeFirst,
  // ハト・カラス: 枝で休み、地面で採る。止まるのは枝 → 平ら(地面は最後)
  'kijibato': _kTreeFirst, 'hashibuto': _kTreeFirst, 'mourning_dove': _kTreeFirst,
  // 茂み(草の上)→ 枝 / 茂み → 平ら
  'uguisu': ['shrub', 'branch'],
  'carolina_wren': ['shrub', 'branch'],
  'suzume': _kShrubFirst, 'aoji': _kShrubFirst, 'song_sparrow': _kShrubFirst,
  // 地面 → 平ら(地上性。地面で採って歩く)
  'hakusekirei': _kGroundFirst, 'hibari': _kGroundFirst,
  'shirohara': _kGroundFirst, 'american_robin': _kGroundFirst,
  'brown_thrasher': _kGroundFirst,
  // 平ら → 地面 / 平ら → 枝(池の石)
  'isohiyodori': ['flat', 'ground'],
  'kawasemi': ['flat', 'branch'],
  // 水 → 地面(池の浅瀬はアオサギだけ)
  'aosagi': ['water', 'ground'],
  // 餌台 → 枝 → 茂み → 平ら(京都の種を食べる鳥。CEO 2026-12-13 京都にも餌台)
  'shijukara': _kFeederThenTree, 'yamagara': _kFeederThenTree,
  'kawarahiwa': _kFeederThenTree, 'ikaru': _kFeederThenTree,
  'shime': _kFeederThenTree, 'kakesu': _kFeederThenTree,
  // 餌台 → 枝 → 茂み
  'northern_cardinal': _kFeederFirst, 'blue_jay': _kFeederFirst,
  'carolina_chickadee': _kFeederFirst, 'tufted_titmouse': _kFeederFirst,
  'house_finch': _kFeederFirst, 'american_goldfinch': _kFeederFirst,
  'downy_woodpecker': _kFeederFirst, 'red_bellied_woodpecker': _kFeederFirst,
};

/// その鳥が好む場所の順。
List<String> perchPrefsOf(String birdId) => kPerchPrefs[birdId] ?? const [];

/// その鳥が**地面を主にする**(地上性。好みの先頭が `ground`)か。
bool isGroundBird(String birdId) {
  final p = perchPrefsOf(birdId);
  return p.isNotEmpty && p.first == 'ground';
}

/// [kind] の場所が、その鳥の**ゾーン**(好みの大分け)の中か。好みが無い鳥は、どこでも。
/// 隣から隣へ跳ぶ途中でも、ゾーンの外(木の鳥が地面へ降りる)はできるだけ避ける
/// (**ほかに道が無いときは通る**。`hopTree` の `avoid` の数え方)。
bool inZone(String birdId, String kind) {
  final p = perchPrefsOf(birdId);
  return p.isEmpty || p.contains(kind);
}

/// その鳥が食べる植物(種データの `eats_plants`)。植えた物の上の場所を先に選ぶのに使う
/// (CEO 2026-12-13 植えた物を絵に。**見た目の置き場所だけ**で、[kPerchPrefs] と同じ扱い。
/// 食物網の計算は変えない)。
Set<String> eatsPlantsOf(Map<String, dynamic>? bird) => {
      for (final p in ((bird?['eats_plants'] as List?) ?? const [])) '$p',
    };

/// [p] が、[likes](その鳥が食べる植物)のどれかの上の場所か。イネ・ススキのそばの地面も含む
/// (その植物の場所として一覧に入っている)。
bool isLikedPerch(Set<String> likes, ScenePerch p) =>
    p.plant != null && likes.contains(p.plant);

/// [p] の植物に、その鳥がどれだけ用があるか(小さいほど先)。用が無ければ null。
/// 0 = 来た理由の植物([SceneBird.why])、1 = 食べる植物、2 = 食べる虫がいま付いている植物。
/// どれも食物網にあるつながりだけ(CEO 2026-12-30「ちゃんと木を植えたから来た感じにしたい」)。
int? plantRank(SceneBird b, ScenePerch p) {
  final id = p.plant;
  if (id == null) return null;
  if (id == b.why) return 0;
  if (b.likes.contains(id)) return 1;
  return b.visits.contains(id) ? 2 : null;
}

/// 絵の上で、その鳥がいる段。**用のある植物が庭にあれば、その植物のある段**([plantRank] の小さい順)。
/// 同じ順の植物がいくつかの段にあれば、もとの段([SceneBird.tier])にいちばん近い段(同じ近さなら手前)。
/// 用のある植物が無ければ、もとの段のまま。
///
/// 見た目の置き場所だけ。記録上の近さ(`depthOf`)・会えた数・来る確率は変えない。「そっと見守る」のあいだは
/// 使わない(近づいてくるのを見せる時間なので、近さどおりに置く)。
String plantTierOf(GardenSceneData scene, SceneBird b) {
  const order = {'b1': 0, 'b2': 1, 'b3': 2};
  final home = order[b.tier] ?? 0;
  int? bestRank;
  var best = b.tier, bestGap = 99;
  for (final p in scene.perches) {
    final r = plantRank(b, p), t = order[p.tier];
    if (r == null || t == null) continue;
    final gap = (t - home).abs();
    if (bestRank == null || r < bestRank ||
        (r == bestRank && (gap < bestGap || (gap == bestGap && t < (order[best] ?? 9))))) {
      bestRank = r;
      best = p.tier;
      bestGap = gap;
    }
  }
  return best;
}

/// その鳥が [p] に降りられるか。池の浅瀬(`water`)はアオサギだけ(設計 §2)。
bool canPerch(String birdId, ScenePerch p) =>
    p.kind != 'water' || perchPrefsOf(birdId).contains('water');

// ── 隣の場所(設計 §4「隣の場所へだけ移る」)──────────────────────────
// CEO 2026-12-06「大きな移動は極力控えたいな、リアリティ観点で。隣の点とかだけにするといいね」。
// 鳥が**見える形で**移るときは、1回の跳びは必ず隣の場所へ。段が変わるときは隣から隣へ何回か跳ぶ。

/// 「隣」とみなす庭の中の距離(メートル)。2つの場所の `g` がこれ以内なら隣。
/// 絵の道具の計算では、どの場所からどの場所へも約2m 以内の移動を重ねて行ける
/// (京都 1.98m・シャーロット 1.94m。`render.py` が出す)。少しだけ広くとる。
const double kNeighborRadius = 2.2;

/// 2つの場所の、庭の中の距離(メートル)。どちらかに `g` が無ければ無限大(隣にならない)。
double perchGap(ScenePerch a, ScenePerch b) {
  final p = a.g, q = b.g;
  if (p == null || q == null) return double.infinity;
  final dx = p.x - q.x, dy = p.y - q.y, dz = p.z - q.z;
  return sqrt(dx * dx + dy * dy + dz * dz);
}

/// 場所ごとの隣の一覧(**純粋な関数**)。`out[i]` = 場所 i から [radius] 以内の場所の番号(昇順、i 自身は含まない)。
List<List<int>> perchNeighbors(List<ScenePerch> perches,
    {double radius = kNeighborRadius}) {
  final out = [for (var i = 0; i < perches.length; i++) <int>[]];
  for (var i = 0; i < perches.length; i++) {
    for (var j = i + 1; j < perches.length; j++) {
      if (perchGap(perches[i], perches[j]) <= radius) {
        out[i].add(j);
        out[j].add(i);
      }
    }
  }
  for (final l in out) {
    l.sort();
  }
  return out;
}

/// [hopTree] の結果。ある場所から、隣から隣へ跳んで行ける場所と、その道。
class HopTree {
  HopTree._(this.start, this._pen, this._hops, this._dist, this._prev);

  /// 出発の場所。
  final int start;
  final List<int> _pen;
  final List<int> _hops;
  final List<double> _dist;
  final List<int> _prev;

  /// [i] へ行けるか。
  bool reaches(int i) => i >= 0 && i < _hops.length && _hops[i] >= 0;

  /// [i] まで何回跳ぶか(行けなければ -1)。
  int hopsTo(int i) => _hops[i];

  /// [i] までの庭の中の道のり(メートル)。
  double distanceTo(int i) => _dist[i];

  /// どちらが近いか(負なら [a])。避けたい場所を通る回数 → 跳ぶ回数 → 道のり の順。
  int compare(int a, int b) {
    if (_pen[a] != _pen[b]) return _pen[a] - _pen[b];
    if (_hops[a] != _hops[b]) return _hops[a] - _hops[b];
    return _dist[a].compareTo(_dist[b]);
  }

  /// [goal] までの道([start] を含まず [goal] を含む)。行けなければ null。[goal] が [start] なら空。
  List<int>? pathTo(int goal) {
    if (!reaches(goal)) return null;
    final out = <int>[];
    for (var i = goal; i != start; i = _prev[i]) {
      out.add(i);
    }
    return out.reversed.toList();
  }
}

/// [start] から隣から隣へ跳んで行ける場所と、いちばん近い道(**純粋な関数**)。
///
/// 近さは「[avoid] の場所に降りる回数 → 跳ぶ回数 → 庭の中の道のり」の順に比べる
/// (跳ぶ回数を先に見る。道のりだけで比べると、0.2m 刻みの細かい跳びを何十回も重ねてしまう)。
/// [ok] が false の場所には降りない([start] は問わない)。
HopTree hopTree(GardenSceneData scene, int start,
    {required bool Function(int i) ok, bool Function(int i)? avoid}) {
  final n = scene.perches.length;
  final nb = scene.neighbors;
  final pen = List<int>.filled(n, 0);
  final hops = List<int>.filled(n, -1);
  final dist = List<double>.filled(n, double.infinity);
  final prev = List<int>.filled(n, -1);
  final done = List<bool>.filled(n, false);
  // 降りてよいか / 避けたいか は場所ごとに1回だけ聞く(0 = まだ、1 = はい、2 = いいえ)。
  final okMemo = List<int>.filled(n, 0);
  final avoidMemo = List<int>.filled(n, 0);
  bool okAt(int i) => (okMemo[i] == 0 ? (okMemo[i] = ok(i) ? 1 : 2) : okMemo[i]) == 1;
  bool avoidAt(int i) => avoid != null &&
      (avoidMemo[i] == 0 ? (avoidMemo[i] = avoid(i) ? 1 : 2) : avoidMemo[i]) == 1;
  bool better(int pa, int ha, double da, int pb, int hb, double db) =>
      pa != pb ? pa < pb : (ha != hb ? ha < hb : da < db - 1e-9);
  if (start >= 0 && start < n) {
    hops[start] = 0;
    dist[start] = 0;
    while (true) {
      var u = -1;
      for (var i = 0; i < n; i++) {
        if (done[i] || hops[i] < 0) continue;
        if (u < 0 || better(pen[i], hops[i], dist[i], pen[u], hops[u], dist[u])) u = i;
      }
      if (u < 0) break;
      done[u] = true;
      for (final v in nb[u]) {
        if (done[v] || !okAt(v)) continue;
        final pv = pen[u] + (avoidAt(v) ? 1 : 0);
        final hv = hops[u] + 1;
        final dv = dist[u] + perchGap(scene.perches[u], scene.perches[v]);
        if (hops[v] < 0 || better(pv, hv, dv, pen[v], hops[v], dist[v])) {
          pen[v] = pv;
          hops[v] = hv;
          dist[v] = dv;
          prev[v] = u;
        }
      }
    }
  }
  return HopTree._(start, pen, hops, dist, prev);
}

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
List<BirdBox> anchorBoxes(GardenSceneData scene, double scale) =>
    anchorBoxesByName(scene, scale).values.toList();

/// [anchorBoxes] を居場所の名前つきで(`squirrel` / `squirrel_near` / `hawk` / `hawk_near`)。
Map<String, BirdBox> anchorBoxesByName(GardenSceneData scene, double scale) => {
      for (final e in scene.anchors.entries)
        e.key: boxAt(
          footPhysical(e.value.x, e.value.y, scale).x,
          footPhysical(e.value.x, e.value.y, scale).y,
          kAnimalDots[e.key.startsWith('squirrel') ? 'squirrel' : 'hawk']!,
          perchDotPhysical(e.value.dot, scale),
        ),
    };

// ── 置き方(設計 §4)─────────────────────────────────────────

/// 置く鳥1羽。
class SceneBird {
  final String id;

  /// 近さ(b1 手前・b2 中・b3 奥)。`depthOf` と儀式の `branch` のまま。
  final String tier;
  final ChibiSize size;

  /// 鳥ごとのゆらぎ(0〜1)。どの場所にするかを決める。
  final double jitter;

  /// その鳥が食べる植物([eatsPlantsOf])。植えてあれば、その植物の上の場所を**先に**選ぶ
  /// (見た目だけ。[kPerchPrefs] より先。CEO 2026-12-13)。
  final Set<String> likes;

  /// その鳥が食べる虫が、いま付いている植えた物(食物網)。[likes] の次に選ぶ(CEO 2026-12-30)。
  final Set<String> visits;

  /// 「なぜ来たか」の一文が言う植物(`whyLink`)。いちばん先に選ぶ(文と絵をそろえる)。
  final String? why;
  const SceneBird(this.id, this.tier, this.size, this.jitter,
      {this.likes = const {}, this.visits = const {}, this.why});

  SceneBird withTier(String t) =>
      SceneBird(id, t, size, jitter, likes: likes, visits: visits, why: why);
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

/// 鳥の置き場所(**行き先**)を決める(**純粋な関数**)。戻り値は 鳥ID → `scene.perches` の番号。
///
/// 1. [previous] で置いていた場所は、**段が同じで [reroll] に入っていなければそのまま**
///    (1羽が動いても、ほかは1pxも動かない)。
/// 2. 残り(新しく来た・段が変わった・つつかれた鳥)を ID 順に1羽ずつ選ぶ。どの鳥も:
///    - その鳥の段(tier)の場所から。池の浅瀬はアオサギだけ。
///    - **ほかの鳥の絵と重なる場所(1ドットのすき間込み)は選ばない**(段をまたいでも)。ほかの鳥の行き先とも、
///      **いま絵の上でいる場所**([at]・[busy]。跳んでいる間は前と後の2か所)とも重ならない場所。
///      **リス・タカの居場所(anchors 4か所)にかかる場所も選ばない**([anchorBoxes])。
///    - **先読み**: 置いたあとも、どの段にも「あと (最大羽数 − その段の羽数) 羽」の
///      いちばん大きい鳥([bound])が入る余地が残る場所を先に選ぶ。これが無いと、
///      大きい鳥が先に散らばったとき、あとから来た鳥の置き場所が無くなる
///      (2026-12-02 に試すと 28,800 回中 37 回。先読みありは 0 回)。
///    - その鳥が食べる植えた物の上の場所([SceneBird.likes]・[isLikedPerch])をいちばん先に、
///      次に好み([kPerchPrefs])の大分けを先に。好みの場所が空いていなければ、その段のどこでも。
///      (どちらも見た目の置き場所だけ。食物網の計算は変えない。)
///
///    選び方は鳥によって違う(設計 §4「隣の場所へだけ移る」。2026-12-06 CEO):
///    - **つつかれた鳥**: いまいる場所の**隣**([GardenSceneData.neighbors])の、同じ段の空いた場所から
///      [SceneBird.jitter] で1つ。**隣が空いていなければ動かない**(前の場所のまま。絵は向きだけ変える)。
///    - **段が変わった鳥**(と、前の場所が使えなくなった鳥): いま絵の上でいる場所([at]。無ければ前の場所)から
///      隣から隣へ跳んで**いちばん近い**場所([hopTree])。いま行ける場所 → 好み → 近さ の順。
///      [animalsAt] は、いまリス・タカがいる居場所(そこには途中でも降りない)。
///    - **新しく来た鳥**: その段の場所から [SceneBird.jitter] で1つ(その場に現れる)。
/// 3. どこも空いていないとき(起きない約束。`tree_scene_test.dart` が見る)は、前の場所か、
///    その段の最初の場所に置く。
Map<String, int> placeBirds({
  required GardenSceneData scene,
  required double scale,
  required List<SceneBird> birds,
  Map<String, int> previous = const {},
  Set<String> reroll = const {},
  Map<String, int> at = const {},
  Map<String, Set<int>> busy = const {},
  Set<String> animalsAt = const {},
  ChibiSize bound = kChibiFallback,
  int maxBirds = 4,
}) {
  final sorted = [...birds]..sort((a, b) => a.id.compareTo(b.id));
  final perches = scene.perches;
  bool valid(int? i) => i != null && i >= 0 && i < perches.length;
  final out = <String, int>{};
  final boxes = <String, BirdBox>{};
  // リス・タカの居場所(4か所)は、いつも避ける。
  final named = anchorBoxesByName(scene, scale);
  final obstacles = named.values.toList();
  // いま絵の上で鳥がいる場所(跳んでいる間は前と後)。言われていなければ、前の行き先にいる。
  final drawn = <String, List<BirdBox>>{};
  for (final b in sorted) {
    final where = busy[b.id] ??
        <int>{
          if (valid(at[b.id]))
            at[b.id]!
          else if (valid(previous[b.id]))
            previous[b.id]!
        };
    drawn[b.id] = [
      for (final i in where)
        if (valid(i)) birdBox(perches[i], b.size, scale)
    ];
  }

  // 鳥ごとの、場所ごとの四角(この呼び出しの中だけの作り置き)。
  final boxFns = <String, BirdBox Function(int)>{};
  BirdBox Function(int) boxesOf(SceneBird o) => boxFns[o.id] ??= () {
        final cache = List<BirdBox?>.filled(perches.length, null);
        return (int i) => cache[i] ??= birdBox(perches[i], o.size, scale);
      }();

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
    final prev = valid(previous[b.id]) ? previous[b.id] : null;
    final from = valid(at[b.id]) ? at[b.id] : prev;
    final boxOf = boxesOf(b);
    // ほかの鳥の行き先・いま絵の上でいる場所・リス・タカの居場所のどれにも重ならない。
    bool clear(int i) {
      final box = boxOf(i);
      if (!freeOf(box, b.id)) return false;
      for (final e in drawn.entries) {
        if (e.key == b.id) continue;
        for (final o in e.value) {
          if (box.hits(o)) return false;
        }
      }
      return true;
    }

    // 先読み: 置いたあとも、どの段にも余地が残るか。
    final counts = <String, int>{};
    for (final id in out.keys) {
      final t = perches[out[id]!].tier;
      counts[t] = (counts[t] ?? 0) + 1;
    }
    counts[b.tier] = (counts[b.tier] ?? 0) + 1;
    final fixedNow = [...obstacles, ...boxes.values];
    bool roomy(int i) {
      final f2 = [...fixedNow, boxOf(i)];
      for (final e in generic.byTier.entries) {
        if (!_room(e.value, f2, maxBirds - (counts[e.key] ?? 0))) return false;
      }
      return true;
    }

    // つながり: ここに止まっても、ほかの鳥(とこの鳥自身)を閉じ込めない。鳥は隣へだけ移るので、
    // 止まった鳥の絵が通り道を塞ぐと、その向こうの鳥が段を移れなくなる(2026-12-06 の試験で、
    // アオサギの縦長の絵が京都の左奥の石を塞ぎ、イソヒヨドリが出られなくなった)。
    // 止まっている鳥の絵(行き先)と、いまリス・タカがいる所を壁にして、行ける段が減らないか見る。
    // 鳥がまだいない所も見る: 幹の根元に大きい鳥が止まると、木の中が丸ごと手前とつながらなくなり、
    // あとから木に来た鳥が閉じ込められる(同じ日の試験)。その土地のいちばん大きい鳥([bound])で、
    // どこかの段へ行けない場所の数([_strandedCount])が増えない場所を先に選ぶ。
    // ただし、その鳥が食べる植物の上の場所では、この「鳥がまだいない所」の数は見ない(CEO 2026-12-14「1で進めて」。
    // 下の trap)。鳥がいる所を閉じ込めないことは、どの場所でも今までどおり見る。
    final hard = [
      for (final e in named.entries)
        if (animalsAt.contains(e.key)) e.value
    ];
    final checks = <({SceneBird bird, int start, List<BirdBox> walls, Set<String> before})>[];
    var checksReady = false;
    void prepareChecks() {
      if (checksReady) return;
      checksReady = true;
      for (final o in sorted) {
        if (o.id == b.id) continue;
        final starts = <int>{
          if (valid(at[o.id]))
            at[o.id]!
          else if (valid(previous[o.id]))
            previous[o.id]!,
          if (out[o.id] != null) out[o.id]!,
        };
        final walls = [
          ...hard,
          for (final e in boxes.entries)
            if (e.key != o.id) e.value
        ];
        for (final st in starts) {
          checks.add((
            bird: o,
            start: st,
            walls: walls,
            before: _tiersFrom(scene, o.id, st, boxesOf(o), walls),
          ));
        }
      }
    }

    final allTiers = {for (final p in perches) p.tier};
    final parked = [...hard, ...boxes.values];
    final roomBox = boxesOf(SceneBird('', '', bound, 0));
    int? strandedBefore;
    // どれだけ閉じ込めるか(0 なら閉じ込めない)。この鳥自身が行けない段がある → 1000、
    // ほかの鳥の行ける段が減る → 1羽・1か所ごとに 100、どこかの段へ行けない場所が増える → その数(99 まで)。
    // 閉じ込めない場所が無いとき(手前の段が混んでいるとき)は、いちばん小さい所を選ぶ。
    //
    // **その鳥が食べる植物の上の場所([isLikedPerch])では、3つめ(行けない場所が増える)を数えない**
    // (CEO 2026-12-14「1で進めて」)。京都の①の低い植物(ヤブツバキ・ムラサキシキブ・ノイバラ)の上に、
    // それを食べる大きめの鳥(ヒヨドリ・シロハラ・イソヒヨドリ)がとまると、その鳥の絵が奥の段の真ん中の地面を
    // ふさぎ、左奥の石5か所が手前の段へ行けなくなる。3つめを数えると、食べる鳥はいつも自分の植物を飛ばして
    // ほかへとまっていた(4本植えの約6%)。**空いている場所が、その鳥がいるあいだ通れなくなるのは許す**
    // (そこにはまだ鳥がいない。鳥がどけば通れる)。**鳥を閉じ込めるのは、今までどおり許さない**
    // (1つめ・2つめはそのまま数える。左奥の石に先に鳥がいれば、食べる鳥は①の上を選ばない)。
    final trapMemo = <int, int>{};
    int trap(int i) => trapMemo[i] ??= () {
          var score = 0;
          if (_tiersFrom(scene, b.id, i, boxOf, parked).length < allTiers.length) {
            score += 1000;
          }
          prepareChecks();
          final mine = boxOf(i);
          for (final c in checks) {
            final after = _tiersFrom(
                scene, c.bird.id, c.start, boxesOf(c.bird), [...c.walls, mine]);
            if (!after.containsAll(c.before)) score += 100;
          }
          if (plantRank(b, perches[i]) != null) return score;
          strandedBefore ??= _strandedCount(scene, roomBox, parked);
          final more = _strandedCount(scene, roomBox, [...parked, mine]) - strandedBefore!;
          return score + more.clamp(0, 99);
        }();
    bool connected(int i) => trap(i) == 0;

    final tapped = reroll.contains(b.id) &&
        prev != null &&
        from != null &&
        perches[prev].tier == b.tier;
    int? pick;
    if (tapped) {
      // つつかれた: 同じ段の、空いている隣の場所へ。無ければ動かない(絵は向きだけ変える)。
      final near = [
        for (final j in scene.neighbors[from])
          if (j != from &&
              perches[j].tier == b.tier &&
              canPerch(b.id, perches[j]) &&
              clear(j) &&
              connected(j))
            j
      ];
      pick = near.isEmpty ? prev : _jitterPick(perches, near, b, roomy, (_) => 0);
    } else {
      var cands = [
        for (var i = 0; i < perches.length; i++)
          if (perches[i].tier == b.tier && canPerch(b.id, perches[i]) && clear(i)) i
      ];
      if (cands.isEmpty) {
        // どこも、いま跳んでいる途中の鳥にかかっている。その鳥はどくので、止まっている鳥の絵
        // (行き先)とリス・タカの居場所にかからない場所から選ぶ(着く前の最後の1跳びは、空くまで待つ)。
        cands = [
          for (var i = 0; i < perches.length; i++)
            if (perches[i].tier == b.tier &&
                canPerch(b.id, perches[i]) &&
                freeOf(boxOf(i), b.id))
              i
        ];
      }
      if (cands.isNotEmpty) {
        if (from != null) {
          // 段が変わった: いまいる場所から、隣から隣へ跳んでいちばん近い場所。
          final walls = <BirdBox>[
            ...boxes.values,
            for (final e in drawn.entries)
              if (e.key != b.id) ...e.value,
            for (final e in named.entries)
              if (animalsAt.contains(e.key)) e.value,
          ];
          final staticWalls = <BirdBox>[
            ...boxes.values,
            for (final e in named.entries)
              if (animalsAt.contains(e.key)) e.value,
          ];
          final soft = <BirdBox>[
            for (final e in named.entries)
              if (!animalsAt.contains(e.key)) e.value,
          ];
          pick = _nearestPick(scene, b, from, cands, roomy, trap, boxOf,
              walls: walls, staticWalls: staticWalls, soft: soft);
        } else {
          // 新しく来た: その段の場所からゆらぎで1つ(その場に現れる)。
          pick = _jitterPick(perches, cands, b, roomy, trap);
        }
      }
    }
    if (pick == null) {
      // 起きない約束(一覧の側で場所を用意している)。落ちずに、前の場所かその段の最初へ。
      int? first;
      for (var i = 0; i < perches.length; i++) {
        if (perches[i].tier == b.tier && canPerch(b.id, perches[i])) {
          first = i;
          break;
        }
      }
      pick = prev ?? first;
      if (pick == null) continue;
    }
    out[b.id] = pick;
    boxes[b.id] = boxOf(pick);
  }
  return out;
}

/// [id] の鳥が [start] から、[walls] に重ならない場所だけを隣から隣へ通って行ける段。
Set<String> _tiersFrom(GardenSceneData scene, String id, int start,
    BirdBox Function(int) boxOf, List<BirdBox> walls) {
  final perches = scene.perches;
  final want = {for (final p in perches) p.tier}.length;
  final got = <String>{perches[start].tier};
  final seen = List<bool>.filled(perches.length, false)..[start] = true;
  final stack = [start];
  while (stack.isNotEmpty && got.length < want) {
    final u = stack.removeLast();
    for (final v in scene.neighbors[u]) {
      if (seen[v]) continue;
      seen[v] = true;
      if (!canPerch(id, perches[v])) continue;
      final bx = boxOf(v);
      if (walls.any(bx.hits)) continue;
      got.add(perches[v].tier);
      stack.add(v);
    }
  }
  return got;
}

/// 閉じ込めるかどうか([trap])を確かめる場所の数の上限(1羽を選ぶごと)。並びは良い順なので、
/// 先頭のほうで見つからなければ、確かめた中でいちばん良い場所にする。確かめるのは1か所につき
/// 隣の一覧を何回かたどる重い計算で、全部(奥の段は約100か所)を見ると 1回で 30ms を超えることがある
/// (2026-12-06、試験の環境で。上限ありは数ms)。
const int _kTrapChecks = 24;

/// [walls] を壁にしたとき、[boxOf] の大きさの鳥が降りられる場所(池の浅瀬を除く)のうち、
/// 隣から隣へたどっても行けない段がある場所の数。止まった鳥の絵が通り道を切ると増える。
int _strandedCount(
    GardenSceneData scene, BirdBox Function(int) boxOf, List<BirdBox> walls) {
  final perches = scene.perches;
  final n = perches.length;
  final want = {for (final p in perches) p.tier}.length;
  final free = [
    for (var i = 0; i < n; i++)
      perches[i].kind != 'water' && !walls.any(boxOf(i).hits)
  ];
  final seen = List<bool>.filled(n, false);
  var stranded = 0;
  for (var s = 0; s < n; s++) {
    if (!free[s] || seen[s]) continue;
    seen[s] = true;
    final stack = [s];
    final tiers = <String>{};
    var size = 0;
    while (stack.isNotEmpty) {
      final u = stack.removeLast();
      size++;
      tiers.add(perches[u].tier);
      for (final v in scene.neighbors[u]) {
        if (free[v] && !seen[v]) {
          seen[v] = true;
          stack.add(v);
        }
      }
    }
    if (tiers.length < want) stranded += size;
  }
  return stranded;
}

/// 好みの大分けを先に、[SceneBird.jitter] で1つ(新しく来た鳥・つつかれた鳥)。
/// 先読みで余地が残る場所([roomy])を先に。無ければ [free] のどれでも。
/// ゆらぎで決まった場所がほかの鳥(かこの鳥自身)を閉じ込めるなら([trap] が 0 でない)、
/// 並びの次へ。好みの大分けに閉じ込めない場所が無ければ次の大分け → どの大分けでも → 余地を問わず、
/// の順に探す。どこも閉じ込めるなら、閉じ込めがいちばん小さい場所(余地が残る場所を先に)。
int _jitterPick(List<ScenePerch> perches, List<int> free, SceneBird b,
    bool Function(int) roomy, int Function(int) trap) {
  final keep = [for (final i in free) if (roomy(i)) i];
  int at(List<int> pool) =>
      min(pool.length - 1, (b.jitter.clamp(0.0, 1.0) * pool.length).floor());
  List<int> byX(Iterable<int> l) => [...l]..sort((x, y) {
      final px = perches[x], py = perches[y];
      return px.x != py.x ? px.x.compareTo(py.x) : px.y.compareTo(py.y);
    });
  // 探す順: 用のある植えた物の上([plantRank] の順)→ 好みの大分けの順 → どこでも。
  final filters = <bool Function(int)?>[
    for (final r in const [0, 1, 2]) (i) => plantRank(b, perches[i]) == r,
    for (final kind in perchPrefsOf(b.id)) (i) => perches[i].kind == kind,
    // 好みの場所が空いていなくても、地上性でない鳥は**地面を最後に**(ほかのどこかが先)。
    if (!isGroundBird(b.id)) (i) => perches[i].kind != 'ground',
    null,
  ];
  final tried = <int>[];
  outer:
  for (final base in [keep, free]) {
    if (base.isEmpty) continue;
    for (final f in filters) {
      final pool = byX(f == null ? base : base.where(f));
      if (pool.isEmpty) continue;
      final k = at(pool);
      for (var n = 0; n < pool.length; n++) {
        final i = pool[(k + n) % pool.length];
        if (tried.contains(i)) continue;
        if (tried.length >= _kTrapChecks) break outer;
        tried.add(i);
        if (trap(i) == 0) return i;
      }
    }
  }
  // どこも閉じ込める: 確かめた中で、閉じ込めがいちばん小さい場所(余地が残る場所を先に)。
  final keepSet = keep.toSet();
  int? best;
  for (final i in tried) {
    if (best == null ||
        trap(i) < trap(best) ||
        (trap(i) == trap(best) && keepSet.contains(i) && !keepSet.contains(best))) {
      best = i;
    }
  }
  if (best != null) return best;
  final pool = byX(keep.isNotEmpty ? keep : free);
  return pool[at(pool)];
}

/// [from] から隣から隣へ跳んで、いちばん近い行き先(段が変わった鳥)。
///
/// 並べ方: ① いま行ける(途中も [walls] に重ならない)→ ② ほかの鳥がどけば行ける([staticWalls] だけ)→ ③ 行けない、
/// の順に、その中で好みの大分け → 近さ([HopTree.compare]。③は庭の中のまっすぐの距離)。
/// ①②(行ける場所)から選ぶ。③は①②が1つも無いときだけ。
/// 先読みで余地が残り、ほかの鳥を閉じ込めない([trap] が 0)最初の場所。無ければ閉じ込めないだけ。
/// どこも閉じ込めるなら、閉じ込めがいちばん小さい場所(余地が残る場所を先に、次に並び順)。
/// (閉じ込めると、その鳥はほかの鳥が動くまで段を移れない。)
/// [soft] はリス・タカの居場所でいま誰もいない所(通れるが、できるだけ避ける)。
int _nearestPick(GardenSceneData scene, SceneBird b, int from, List<int> cands,
    bool Function(int) roomy, int Function(int) trap, BirdBox Function(int) boxOf,
    {required List<BirdBox> walls,
    required List<BirdBox> staticWalls,
    required List<BirdBox> soft}) {
  final perches = scene.perches;
  HopTree tree(List<BirdBox> w) => hopTree(scene, from,
      ok: (i) => canPerch(b.id, perches[i]) && !w.any(boxOf(i).hits),
      avoid: (i) =>
          !inZone(b.id, perches[i].kind) ||
          (soft.isNotEmpty && soft.any(boxOf(i).hits)));
  final now = tree(walls);
  HopTree? later;
  int cls(int i) {
    if (now.reaches(i)) return 0;
    later ??= tree(staticWalls);
    return later!.reaches(i) ? 1 : 2;
  }

  final prefs = perchPrefsOf(b.id);
  int rank(int i) {
    // その鳥が食べる植えた物の上がいちばん先(見た目だけ。CEO 2026-12-13)。
    final want = plantRank(b, perches[i]);
    if (want != null) return want - 3;
    final r = prefs.indexOf(perches[i].kind);
    return r < 0 ? prefs.length : r;
  }

  final c = {for (final i in cands) i: cls(i)};
  final order = [...cands]
    ..sort((x, y) {
      final cx = c[x]!, cy = c[y]!;
      if (cx != cy) return cx - cy;
      final rx = rank(x), ry = rank(y);
      if (rx != ry) return rx - ry;
      final t = cx == 0 ? now : (cx == 1 ? later : null);
      final d = t != null
          ? t.compare(x, y)
          : perchGap(perches[from], perches[x])
              .compareTo(perchGap(perches[from], perches[y]));
      return d != 0 ? d : x - y;
    });
  // 行ける場所(いま、またはほかの鳥がどけば)を先に。行けない場所は、行ける場所が1つも無いときだけ。
  for (final group in [
    [for (final i in order) if (c[i]! <= 1) i],
    [for (final i in order) if (c[i]! == 2) i],
  ]) {
    int? best;
    var bestTrap = 1 << 30;
    var bestRoomy = false;
    var checked = 0;
    for (final i in group) {
      if (checked++ >= _kTrapChecks && best != null) break;
      final t = trap(i);
      if (t > bestTrap) continue;
      final r = roomy(i);
      if (t == 0 && r) return i;
      if (t < bestTrap || (r && !bestRoomy)) {
        best = i;
        bestTrap = t;
        bestRoomy = r;
      }
    }
    if (best != null) return best;
  }
  return order.first;
}

/// 絵の上の鳥が、いまどこにいて、どこへ向かっているか(設計 §4「隣の場所へだけ移る」。
/// 2026-12-06 CEO「大きな移動は極力控えたいな、リアリティ観点で。隣の点とかだけにするといいね」)。
///
/// - 行き先([goal])は [placeBirds] が決める。**記録上の段(`depthOf`・儀式の `branch`)はすぐ変わり、
///   絵の上の鳥([at])が隣から隣へ跳んで、あとから追いつく。** 追いつく前に次の段の変わり目が来ても、
///   今いる場所から続ける。
/// - **1回の跳びは必ず隣**([GardenSceneData.neighbors]。庭の中で [kNeighborRadius] 以内)へ。
/// - 途中に降りる場所も、ほかの鳥の絵(いる場所・跳んでいる間は前と後・行き先)と重ならない(1ドットのすき間込み)。
///   いまリス・タカがいる所([animalsAt])にも降りない。リス・タカの居場所でも、いま誰もいなければ通れる
///   (できるだけ避ける。シャーロットの日陰の木の右側は、居場所4か所を全部塞ぐと外とつながらないため)。
///   塞がれていたら別の道を探し、無ければ同じ段のほかの空いた場所を行き先にし直し、それも無ければ**待つ**。
/// - 途中の場所は種類を問わない。ただし池の浅瀬(`water`)はアオサギだけ。
/// - 時計は持たない。跳ぶ時間(700ms・弧)は [SceneMotion] の仕事で、ここは「次にどの隣へ跳ぶか」だけ。
///   画面([TreeScene])と試験が同じものを回す(試験は固定の乱数で何千回も)。
class PerchHops {
  PerchHops(this.scene);

  final GardenSceneData scene;

  /// 鳥ID → 行き先(記録上の段の場所)。
  Map<String, int> goal = {};

  /// 鳥ID → 絵の上でいる場所。跳んでいる間は、降りる先。
  final Map<String, int> at = {};

  /// 跳んでいる鳥 → 跳ぶ前の場所。降りたら消す。
  final Map<String, int> from = {};

  /// いまリス・タカがいる居場所の名前(`anchors` のキー。移っている間は前と後の2つ)。
  Set<String> animalsAt = const {};

  /// 跳んでいるが、跳ぶ前の場所がもう絵に無い鳥(植えた物が消えて、その上から隣へ跳んだ。[rebase])。
  /// [from] には入れられない(番号が無い)ので、別に持つ。降りたら消す。
  final Set<String> _airborne = {};

  Map<String, SceneBird> _birds = {};
  double _scale = 1;
  ChibiSize _bound = kChibiFallback;
  int _maxBirds = 4;

  /// 跳んでいる途中か。
  bool flying(String id) => from.containsKey(id) || _airborne.contains(id);

  /// 行き先に着いて止まっている。
  bool settled(String id) =>
      !flying(id) && at[id] != null && at[id] == goal[id];

  /// 絵の上でいまふさいでいる場所(跳んでいる間は前と後)。
  Set<int> busyOf(String id) => {
        if (at[id] != null) at[id]!,
        if (from[id] != null) from[id]!,
      };

  Map<String, Set<int>> _busyAll() => {for (final id in at.keys) id: busyOf(id)};

  /// 来ている鳥と段を伝えて、行き先を決め直す(画面を作るたび)。戻り値は**新しく現れた鳥**
  /// (その場に置く)。[settle] なら、跳ばずにその場で行き先に置く
  /// (見えていない・動きを減らす・幅が変わった。D6・D7)。
  Set<String> update({
    required double scale,
    required List<SceneBird> birds,
    Set<String> reroll = const {},
    Set<String>? animalsAt,
    ChibiSize bound = kChibiFallback,
    int maxBirds = 4,
    bool settle = false,
  }) {
    if (animalsAt != null) this.animalsAt = animalsAt;
    final ids = {for (final b in birds) b.id};
    at.removeWhere((k, _) => !ids.contains(k));
    from.removeWhere((k, _) => !ids.contains(k));
    _airborne.removeWhere((k) => !ids.contains(k));
    _birds = {for (final b in birds) b.id: b};
    _scale = scale;
    _bound = bound;
    _maxBirds = maxBirds;
    goal = placeBirds(
      scene: scene,
      scale: scale,
      birds: birds,
      previous: {
        for (final e in goal.entries)
          if (ids.contains(e.key)) e.key: e.value
      },
      reroll: reroll,
      at: at,
      busy: _busyAll(),
      animalsAt: this.animalsAt,
      bound: bound,
      maxBirds: maxBirds,
    );
    final appeared = <String>{};
    for (final b in birds) {
      final g = goal[b.id];
      if (g == null) {
        at.remove(b.id);
        from.remove(b.id);
        _airborne.remove(b.id);
      } else if (!at.containsKey(b.id)) {
        appeared.add(b.id);
        at[b.id] = g;
      } else if (settle) {
        at[b.id] = g;
        from.remove(b.id);
        _airborne.remove(b.id);
      }
    }
    return appeared;
  }

  /// 庭の外から飛んでくる(降りる場所は [at] のまま。降りるまで [flying])。
  void flyIn(String id) {
    if (at.containsKey(id)) _airborne.add(id);
  }

  /// 跳び終えた(降りた)。
  void land(String id) {
    from.remove(id);
    _airborne.remove(id);
  }

  /// 全部の鳥を、跳ばずにその場で行き先に置く(見えていない間・動きを減らす。D6・D7)。
  void settleAll() {
    goal.forEach((id, g) => at[id] = g);
    from.clear();
    _airborne.clear();
  }

  /// 同じ土地の、**植えた物が変わった絵** [next] に乗り換える(CEO 2026-12-13「植える植物わどこだ」
  /// 「嵐は何もなくなるでいい」)。戻り値は新しい [PerchHops](この [PerchHops] は使わない)。
  ///
  /// - 場所は鍵([GardenSceneData.perchKey])で引き直す。**残った場所にいる鳥・残った場所へ向かう鳥は、
  ///   そのまま**(1羽が動いても、ほかは1pxも動かない。設計 §4)。
  /// - 行き先が消えた鳥(植えた物が消えた・新しく植えた物の後ろに隠れた)は行き先を持たない。
  ///   次の [update] が、いまいる場所から隣から隣へ跳んで行ける場所を選び直す。
  /// - **いる場所が消えた鳥は、今の「隣へ跳ぶ」決まりで移る**: 消えた場所から庭の中で
  ///   [kNeighborRadius] 以内の、空いている場所へ1回跳ぶ(同じ段 → 近い順。池の浅瀬はアオサギだけ。
  ///   ほかの鳥の絵・いまリス・タカがいる所とは重ならない)。跳び終えるまで [flying]。
  ///   隣が1つも空いていなければ、その場から消えて、行き先にその場で現れる(新しく来た鳥と同じ。
  ///   起きにくい: 植物の上の場所は、どれも庭の絵の場所と 2.2m 以内でつながっている。`perch_hops_test.dart`)。
  /// 戻り値の [PerchHops.lastRebaseHops] に、隣へ跳んだ鳥(鳥ID → (消えた場所の鍵, 跳んだ先の番号))。
  PerchHops rebase(GardenSceneData next) {
    final out = PerchHops(next)
      ..animalsAt = animalsAt
      .._birds = _birds
      .._scale = _scale
      .._bound = _bound
      .._maxBirds = _maxBirds;
    final index = <String, int>{
      for (var i = 0; i < next.perches.length; i++) next.perchKey(i): i,
    };
    int? map(int? i) => (i == null || i < 0 || i >= scene.perches.length)
        ? null
        : index[scene.perchKey(i)];
    final lost = <String>[];
    for (final id in [...at.keys]..sort()) {
      final g = map(goal[id]);
      if (g != null) out.goal[id] = g;
      final a = map(at[id]);
      if (a == null) {
        lost.add(id);
        continue;
      }
      out.at[id] = a;
      if (from.containsKey(id)) {
        final f = map(from[id]);
        if (f != null) {
          out.from[id] = f;
        } else {
          out._airborne.add(id);
        }
      } else if (_airborne.contains(id)) {
        out._airborne.add(id);
      }
    }
    // 絵の上にまだいない鳥の行き先(ふつうは無い)も引き継ぐ。
    for (final e in goal.entries) {
      if (out.goal.containsKey(e.key) || at.containsKey(e.key)) continue;
      final g = map(e.value);
      if (g != null) out.goal[e.key] = g;
    }
    // いる場所が消えた鳥: 消えた場所の隣の空いた場所へ跳ぶ。
    final perches = next.perches;
    BirdBox boxOf(String id, int i) =>
        birdBox(perches[i], _birds[id]?.size ?? kChibiFallback, _scale);
    final named = anchorBoxesByName(next, _scale);
    for (final id in lost) {
      final old = scene.perches[at[id]!];
      final tier = _birds[id]?.tier ?? old.tier;
      final walls = <BirdBox>[
        for (final o in out.at.keys)
          if (o != id) ...[
            for (final i in out.busyOf(o)) boxOf(o, i),
            if (out.goal[o] != null) boxOf(o, out.goal[o]!),
          ],
        for (final e in named.entries)
          if (animalsAt.contains(e.key)) e.value,
      ];
      final near = [
        for (var j = 0; j < perches.length; j++)
          if (perchGap(old, perches[j]) <= kNeighborRadius &&
              canPerch(id, perches[j]))
            j
      ]..sort((x, y) {
          final tx = perches[x].tier == tier ? 0 : 1;
          final ty = perches[y].tier == tier ? 0 : 1;
          if (tx != ty) return tx - ty;
          final d = perchGap(old, perches[x]).compareTo(perchGap(old, perches[y]));
          return d != 0 ? d : x - y;
        });
      int? to;
      for (final j in near) {
        final bx = boxOf(id, j);
        if (!walls.any(bx.hits)) {
          to = j;
          break;
        }
      }
      if (to == null) {
        // 隣が空いていない: その場から消える(行き先にその場で現れる)。
        out.goal.remove(id);
        continue;
      }
      out.at[id] = to;
      out._airborne.add(id);
      out.lastRebaseHops[id] = (gone: scene.perchKey(at[id]!), to: to);
    }
    return out;
  }

  /// 直前の [rebase] で、いる場所が消えて隣へ跳んだ鳥(試験と画面の記録用)。
  final Map<String, ({String gone, int to})> lastRebaseHops = {};

  /// [id] を隣へ1回跳ばせる(止まっていて、行き先に着いていないとき)。跳んだら (前, 後)。
  /// 行き先への道が今は無ければ、同じ段で今行けるいちばん近い空いた場所を行き先にし直す。
  /// それも無ければ null(**待つ**。ほかの鳥が降りたら、また聞かれる)。
  ({int from, int to})? hop(String id) {
    final a = at[id], g = goal[id];
    if (a == null || g == null || !_birds.containsKey(id) || flying(id) || a == g) {
      return null;
    }
    var path = _tree(id, a).pathTo(g);
    if (path == null) {
      final others = {
        for (final e in goal.entries)
          if (e.key != id) e.key: e.value
      };
      final ng = placeBirds(
        scene: scene,
        scale: _scale,
        birds: _birds.values.toList(),
        previous: others,
        at: at,
        busy: _busyAll(),
        animalsAt: animalsAt,
        bound: _bound,
        maxBirds: _maxBirds,
      )[id];
      if (ng != null && ng != g) {
        goal[id] = ng;
        path = ng == a ? const <int>[] : _tree(id, a).pathTo(ng);
      }
    }
    if (path == null || path.isEmpty) return null;
    final to = path.first;
    from[id] = a;
    at[id] = to;
    return (from: a, to: to);
  }

  /// 止まっていて行き先に着いていない鳥を、ID 順に1回ずつ跳ばせる。跳んだものを返す。
  ///
  /// 誰も跳べず、誰も跳んでいないのに、着いていない鳥がいるとき(途中で止まった鳥どうしが、
  /// 互いの通り道をふさいでいる)は、1羽が隣の空いた場所へ**よける**([_stepAside])。
  /// そのままだと、誰も降りないので次に聞かれることも無く、いつまでも動かない。
  List<({String id, int from, int to})> hopAll() {
    final out = [
      for (final id in [...at.keys]..sort())
        if (hop(id) case final h?) (id: id, from: h.from, to: h.to),
    ];
    if (out.isEmpty && from.isEmpty && _airborne.isEmpty) {
      final h = _stepAside();
      if (h != null) out.add(h);
    }
    return out;
  }

  /// 途中で止まった鳥どうしが互いをふさいでいるとき、1羽を隣の空いた場所へよけさせる。
  /// よけたあとで、ほかの止まった鳥のどれかが行き先へ行けるようになる場所だけ。ID 順に最初の1つ。
  ({String id, int from, int to})? _stepAside() {
    final waiting = [
      for (final id in [...at.keys]..sort())
        if (!settled(id) && _birds.containsKey(id)) id
    ];
    if (waiting.length < 2) return null;
    final perches = scene.perches;
    for (final w in waiting) {
      final a = at[w]!;
      final tree = _tree(w, a);
      for (final n in scene.neighbors[a]) {
        if (!tree.reaches(n) || tree.hopsTo(n) != 1) continue;
        at[w] = n; // よけたつもりで、ほかの鳥の道を見る
        final helps = waiting.any((v) =>
            v != w && _tree(v, at[v]!).reaches(goal[v]!));
        at[w] = a;
        if (!helps) continue;
        from[w] = a;
        at[w] = n;
        assert(perchGap(perches[a], perches[n]) <= kNeighborRadius);
        return (id: w, from: a, to: n);
      }
    }
    return null;
  }

  /// [id] から見た、いまの道(ほかの鳥の行き先・いる場所・いまリス・タカがいる所は通れない)。
  HopTree _tree(String id, int start) {
    final b = _birds[id]!;
    final perches = scene.perches;
    final walls = <BirdBox>[];
    for (final e in goal.entries) {
      final o = _birds[e.key];
      if (e.key == id || o == null) continue;
      walls.add(birdBox(perches[e.value], o.size, _scale));
    }
    for (final other in at.keys) {
      final o = _birds[other];
      if (other == id || o == null) continue;
      for (final i in busyOf(other)) {
        walls.add(birdBox(perches[i], o.size, _scale));
      }
    }
    final soft = <BirdBox>[];
    anchorBoxesByName(scene, _scale).forEach(
        (name, box) => (animalsAt.contains(name) ? walls : soft).add(box));
    final mine = List<BirdBox?>.filled(perches.length, null);
    BirdBox boxOf(int i) => mine[i] ??= birdBox(perches[i], b.size, _scale);
    return hopTree(scene, start,
        ok: (i) => canPerch(id, perches[i]) && !walls.any(boxOf(i).hits),
        avoid: (i) =>
          !inZone(b.id, perches[i].kind) ||
          (soft.isNotEmpty && soft.any(boxOf(i).hits)));
  }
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
