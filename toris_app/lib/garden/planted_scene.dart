/// **植えた物を庭の絵に出す**(CEO 2026-12-13「植える植物わどこだ」→ 見本 →「いいね続けて」)。
///
/// 庭の絵(`garden_scene.dart`)の植える場所①〜④に、植えた物の**切り抜き**を重ねる。
/// 形は小さく、丸く、シンプル(「茎が長すぎる」「シンプルがいい」)。32種すべて、4か所ぶん描いてある。
///
/// 素材は `assets/garden/plants/<土地>/`(PJ管理部長が `tools/garden_render/cutouts.py` で作る)。
///  - `<kind>_<spot>.webp`: 植物とその影だけの切り抜き(RGBA)。植物なしの絵に (x0, y0) で重ねると、
///    植物を描き込んだ絵とほぼ同じになる(差は平均 1/255 未満)。
///  - `plants_<土地>.json`(目録): 空いた場所の選び方 `spot_order`({tree: [...], low: [...]})、
///    種類ごとの形 `form`(tree / low)、種類×場所ごとの切り抜き・距離 `d`・植物の上の止まれる場所
///    `perches`(`plant` と `spot` つき。イネとススキはそばの地面も)・植物の後ろに隠れる庭の場所 `hides`。
///
/// ここで決めること(どれも**純粋な関数**にして試験する。`06_監査.md` §4):
///  - [assignPlantSpots]: 植えた物ごとに①〜④の1つ。**一度決まった場所は動かさない**。
///  - [plantedScene]: 土地の絵に、植えた物の切り抜きと止まれる場所を足し、隠れる場所を引いた絵。
///    隣から隣へつながらなくなった場所(島)は、そのあいだ使わない([largestPerchGroup]。安全網)。
///
/// 嵐で植えた物が倒れたら、絵からも消える(CEO 12/13「嵐は何もなくなるでいい」)。
/// 撹乱の確率などの決まりは変えない(`engine.dart` の `kDisturbanceP` のまま)。
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'garden_scene.dart';

/// 種類×植える場所ごとの切り抜き1つ(目録の `plants[kind]["1".."4"]`)。
class PlantEntry {
  final String kind;
  final int spot;

  /// 切り抜きのファイル名(目録のある場所からの相対)。
  final String image;

  /// 置く位置と大きさ(絵の画素)。
  final int x0;
  final int y0;
  final int w;
  final int h;

  /// 植物のカメラからの距離(m)。遠いものから重ねる。
  final double d;

  /// 植物の上の止まれる場所(`plant` と `spot` つき)。
  final List<ScenePerch> perches;

  /// 植物の後ろに隠れる、庭の絵の止まれる場所(足の点と大分け)。植物があるあいだは使わない。
  final List<({double x, double y, String kind})> hides;

  /// 季節の姿ごとの切り抜きのファイル名(`SeasonState.name` → ファイル)。どれも同じ四角。無ければ空。
  final Map<String, String> states;

  /// 切り抜きに足元の影まで描いてある。
  final bool grounded;

  const PlantEntry({
    this.states = const {},
    this.grounded = false,
    required this.kind,
    required this.spot,
    required this.image,
    required this.x0,
    required this.y0,
    required this.w,
    required this.h,
    required this.d,
    required this.perches,
    required this.hides,
  });
}

/// 土地ごとの植えた物の目録(`assets/garden/plants/<土地>/plants_<土地>.json`)。
class PlantCatalog {
  /// 土地(`kyoto` / `charlotte`)。
  final String land;

  /// 切り抜きを作った絵の大きさ(土地の絵と同じでなければ重ねない)。
  final int w;
  final int h;

  /// 切り抜きを作った絵の問い合わせ(`render.py` の query。土地の絵と同じ絵から作ったかを見る)。
  final String? query;

  /// 空いた場所の選び方。形(tree / low)→ 場所の番号の順(木は奥から、低い木と草は手前から)。
  final Map<String, List<int>> spotOrder;

  /// 種類 → 形(tree / low)。
  final Map<String, String> form;

  /// 種類 → 場所の番号 → 切り抜き。
  final Map<String, Map<int, PlantEntry>> entries;

  /// ほかの場所の植物の後ろに隠れる、植物の上の場所(`covers_<土地>.json`。`tools/plant_cutouts_to_app.py` が
  /// 切り抜きから `hides` と同じ決まりで数える)。`<手前の植物>@<場所>` → `<奥の植物>@<場所>` → 奥の植物の場所の番号。
  /// 手前の植物が立っているあいだ、その場所は使わない(鳥が植物の前に描かれないように。12/13: 京都の
  /// サクラ・ウメを④に植えると、①の8種の場所にかかる)。無ければ空(隠れる場所なし)。
  final Map<String, Map<String, Set<int>>> covers;

  const PlantCatalog({
    required this.land,
    required this.w,
    required this.h,
    required this.spotOrder,
    required this.form,
    required this.entries,
    this.query,
    this.covers = const {},
  });

  /// `covers_<土地>.json` の中身を読む。形が違えば空。
  static Map<String, Map<String, Set<int>>> coversFromJson(Object? j) {
    final out = <String, Map<String, Set<int>>>{};
    final c = j is Map ? j['covers'] : null;
    if (c is! Map) return out;
    c.forEach((front, backs) {
      if (backs is! Map) return;
      backs.forEach((back, idx) {
        if (idx is! List) return;
        (out['$front'] ??= {})['$back'] = {for (final i in idx) if (i is num) i.toInt()};
      });
    });
    return out;
  }

  /// 植える場所の数(`spot_order` に出てくるいちばん大きい番号。いまは4 = `max_plants`)。
  int get spotCount {
    var n = 0;
    for (final l in spotOrder.values) {
      for (final s in l) {
        if (s > n) n = s;
      }
    }
    return n;
  }

  /// 切り抜きのアセットのパス。
  String assetOf(PlantEntry e) => _asset(e.image);
  String _asset(String file) => 'assets/garden/plants/$land/$file';

  /// 季節の姿ごとの切り抜きのアセットのパス。
  Map<String, String> statesOf(PlantEntry e) =>
      {for (final s in e.states.entries) s.key: _asset(s.value)};

  factory PlantCatalog.fromJson(String land, Map<String, dynamic> j,
      {Map<String, Map<String, Set<int>>> covers = const {}}) {
    final order = <String, List<int>>{};
    final so = j['spot_order'];
    if (so is Map) {
      so.forEach((k, v) {
        if (v is List) order['$k'] = [for (final s in v) if (s is num) s.toInt()];
      });
    }
    final form = <String, String>{};
    final fm = j['form'];
    if (fm is Map) fm.forEach((k, v) => form['$k'] = '$v');
    final entries = <String, Map<int, PlantEntry>>{};
    final pl = j['plants'];
    if (pl is Map) {
      pl.forEach((kind, spots) {
        if (spots is! Map) return;
        spots.forEach((sp, e) {
          final spot = int.tryParse('$sp');
          if (spot == null || e is! Map || e['d'] is! num) return;
          (entries['$kind'] ??= {})[spot] = PlantEntry(
            kind: '$kind',
            spot: spot,
            image: '${e['image']}',
            states: {
              if (e['states'] is Map)
                for (final st in (e['states'] as Map).entries) '${st.key}': '${st.value}',
            },
            grounded: e['grounded'] == true,
            x0: (e['x0'] as num).toInt(),
            y0: (e['y0'] as num).toInt(),
            w: (e['w'] as num).toInt(),
            h: (e['h'] as num).toInt(),
            d: (e['d'] as num).toDouble(),
            perches: [
              for (final p in (e['perches'] as List? ?? const []))
                ScenePerch.fromJson((p as Map).cast<String, dynamic>()),
            ],
            hides: [
              for (final hd in (e['hides'] as List? ?? const []))
                if (hd is List && hd.length >= 3 && hd[0] is num && hd[1] is num)
                  (
                    x: (hd[0] as num).toDouble(),
                    y: (hd[1] as num).toDouble(),
                    kind: '${hd[2]}'
                  ),
            ],
          );
        });
      });
    }
    return PlantCatalog(
      land: land,
      w: (j['w'] as num).toInt(),
      h: (j['h'] as num).toInt(),
      query: j['query'] is String ? j['query'] as String : null,
      spotOrder: order,
      form: form,
      entries: entries,
      covers: covers,
    );
  }

  static final Map<String, PlantCatalog?> _cache = {};

  /// 読み込む(1回だけ)。無い・読めないときは null(植えた物は絵に出ないだけ。落ちない)。
  /// `covers_<土地>.json` は無くてもよい(隠れる場所なし)。
  static Future<PlantCatalog?> load(String land) async {
    if (_cache.containsKey(land)) return _cache[land];
    PlantCatalog? out;
    try {
      final raw =
          await rootBundle.loadString('assets/garden/plants/$land/plants_$land.json');
      var covers = const <String, Map<String, Set<int>>>{};
      try {
        covers = coversFromJson(jsonDecode(await rootBundle
            .loadString('assets/garden/plants/$land/covers_$land.json')));
      } catch (_) {}
      out = PlantCatalog.fromJson(
          land, (jsonDecode(raw) as Map).cast<String, dynamic>(),
          covers: covers);
    } catch (_) {
      out = null;
    }
    _cache[land] = out;
    return out;
  }

  /// 読み込み済みのもの(まだ・無いなら null)。
  static PlantCatalog? cached(String land) => _cache[land];

  /// 試験用: 読み込み済みとして入れる(null なら「無い」として)。
  static void putForTest(String land, PlantCatalog? c) => _cache[land] = c;
}

// ── 植える場所の割り当て ───────────────────────────────────────────

/// 植えた物ごとの植える場所(植物 ID → 1〜[spots])を決める(**純粋な関数**)。
///
/// 1. [previous](覚えている場所)は、植えてあるあいだ**そのまま**。ほかの植物が嵐で消えても動かさない。
///    (壊れた記録で同じ場所に2つあれば、[planted] の先のほうが残る。)
/// 2. まだ場所の無い物は、[planted] の順に、その形([form])の [spotOrder] で**空いている最初の場所**。
///    木は奥から、低い木と草は手前から(目録の `spot_order`。木が手前に立って庭を隠さないように)。
/// 3. 植えていない物の場所は忘れる。場所は最大 [spots] 個(= `max_plants` 4)。それより多い物は場所なし。
///    目録に形の無い物(絵の無い植物)も場所なし(描けないので)。
///
/// 覚えていなければ(引っ越しのあと・はじめての端末)、植えた順に決め直すことになる。
Map<String, int> assignPlantSpots({
  required List<String> planted,
  Map<String, int> previous = const {},
  required Map<String, String> form,
  required Map<String, List<int>> spotOrder,
  int spots = 4,
}) {
  final out = <String, int>{};
  final taken = <int>{};
  for (final p in planted) {
    if (!form.containsKey(p) || out.containsKey(p)) continue;
    final s = previous[p];
    if (s != null && s >= 1 && s <= spots && taken.add(s)) out[p] = s;
  }
  for (final p in planted) {
    if (!form.containsKey(p) || out.containsKey(p)) continue;
    final order = [
      ...(spotOrder[form[p]] ?? const <int>[]),
      for (var s = 1; s <= spots; s++) s, // 目録の順に無い場所があっても、空いていれば使う
    ];
    for (final s in order) {
      if (s >= 1 && s <= spots && taken.add(s)) {
        out[p] = s;
        break;
      }
    }
  }
  return out;
}

// ── 植えた物を重ねた絵 ────────────────────────────────────────────

/// 問い合わせ(`a=1&b=2`)を項目の集まりに。`plants=` は植えた物の指定なので見ない。
Map<String, String> _queryParams(String q) => {
      for (final part in q.split('&'))
        if (part.isNotEmpty && !part.startsWith('plants='))
          part.split('=').first: part.contains('=') ? part.substring(part.indexOf('=') + 1) : '',
    };

/// 切り抜きの目録 [catalog] が、土地の絵 [base] と**同じ絵から**作られたか。
/// 大きさが同じで、どちらにも問い合わせがあれば項目が全部同じ(並びは問わない)。
/// 違えば切り抜きがずれるので、植えた物は重ねない([plantedScene])。
bool catalogMatchesScene(GardenSceneData base, PlantCatalog catalog) {
  if (base.w != catalog.w || base.h != catalog.h) return false;
  final a = base.query, b = catalog.query;
  if (a == null || b == null) return true;
  final pa = _queryParams(a), pb = _queryParams(b);
  if (pa.length != pb.length) return false;
  for (final e in pa.entries) {
    if (pb[e.key] != e.value) return false;
  }
  return true;
}

/// [p] が、[hide](目録の `hides` の1つ)の指す庭の場所か(足の点が 0.05 画素以内・同じ大分け)。
bool _isHidden(ScenePerch p, ({double x, double y, String kind}) hide) =>
    (p.x - hide.x).abs() <= 0.05 && (p.y - hide.y).abs() <= 0.05 && p.kind == hide.kind;

final Map<String, GardenSceneData> _composed = {};

/// **安全網**: 隣から隣へ([radius] = [kNeighborRadius])つながる、いちばん大きい組の場所の番号(昇順。**純粋な関数**)。
///
/// 植えた物の後ろに隠れる場所を引くと、どこにもつながらない場所(島)ができることがある
/// (2026-12-14 PJ管理部長: シャーロットは④が②の真ん前にあり、③④に大きい植物があると②のまわりの芝が隠れ、
/// ②の植物の上と奥の低木の上が島になる。4本植えの約4分の1。どこに地面を足しても届かない)。
/// 鳥は隣へだけ移るので、島に止まった鳥はそこから出られない。**跳んで行けない場所は、そのあいだ使わない。**
///
/// - 組を数えるときは池の浅瀬(`water`)を除く(浅瀬に降りるのはアオサギだけで、ほかの鳥は通れない)。
///   浅瀬は、残った組の場所の**隣にあるものだけ**残す。
/// - いちばん大きい組が2つあれば、番号の小さい場所を含むほう(同じ一覧なら、いつも同じ答え)。
List<int> largestPerchGroup(List<ScenePerch> perches, {double radius = kNeighborRadius}) {
  final nb = perchNeighbors(perches, radius: radius);
  final n = perches.length;
  bool water(int i) => perches[i].kind == 'water';
  final group = List<int>.filled(n, -1);
  var best = -1, bestSize = 0, next = 0;
  for (var s = 0; s < n; s++) {
    if (water(s) || group[s] >= 0) continue;
    final g = next++;
    group[s] = g;
    var size = 0;
    final stack = [s];
    while (stack.isNotEmpty) {
      final u = stack.removeLast();
      size++;
      for (final v in nb[u]) {
        if (water(v) || group[v] >= 0) continue;
        group[v] = g;
        stack.add(v);
      }
    }
    if (size > bestSize) {
      best = g;
      bestSize = size;
    }
  }
  return [
    for (var i = 0; i < n; i++)
      if (water(i) ? nb[i].any((j) => !water(j) && group[j] == best) : group[i] == best) i
  ];
}

/// 土地の絵 [base] に、植えた物([spots]: 植物 → 植える場所)を重ねた絵(**純粋な関数**。同じ組み合わせは同じ物を返す)。
///
/// - 切り抜き([GardenSceneData.plants])は**遠いものから**(`d` の大きい順)。描くのは絵の上・鳥やリス・タカの下。
/// - 止まれる場所 = 土地の絵の場所のうち、どの植物の `hides` にも入らないもの + 植えた物の `perches`
///   (ほかの場所の植物の後ろに隠れるもの `covers` を除く)。そのうち、隣から隣へつながる**いちばん大きい組だけ**
///   ([largestPerchGroup]。安全網。跳んで行けない場所は、そのあいだ使わない)。[keepIslands] なら組で絞らない(試験で比べる用)。
///   隣の一覧([GardenSceneData.neighbors]、[kNeighborRadius])はこの一覧で作り直す(植物の場所にも `g` がある)。
/// - 場所の鍵([GardenSceneData.perchKey]): 土地の絵の場所は `g<元の番号>`、植物の場所は `p<植物>@<場所>#<番号>`。
///   植えた物が変わっても、残った場所は同じ鍵([PerchHops.rebase] が引き直す)。安全網で落とした場所があっても、残った場所の鍵は変わらない。
/// - 何も植えていない・目録が無い・目録が別の絵から作られた([catalogMatchesScene])ときは、土地の絵そのもの(組でも絞らない)。
GardenSceneData plantedScene(
    GardenSceneData base, PlantCatalog? catalog, Map<String, int> spots,
    {bool keepIslands = false}) {
  if (catalog == null || spots.isEmpty || !catalogMatchesScene(base, catalog)) {
    return base;
  }
  final placed = <PlantEntry>[
    for (final e in spots.entries) ?catalog.entries[e.key]?[e.value],
  ]..sort((a, b) => a.spot.compareTo(b.spot));
  if (placed.isEmpty) return base;
  final name = '${base.name}+${[for (final p in placed) '${p.kind}@${p.spot}'].join('+')}';
  final cacheKey =
      '${identityHashCode(base)}|${identityHashCode(catalog)}|$name|${keepIslands ? 'islands' : 'net'}';
  final hit = _composed[cacheKey];
  if (hit != null) return hit;

  var perches = <ScenePerch>[];
  var keys = <String>[];
  for (var i = 0; i < base.perches.length; i++) {
    final p = base.perches[i];
    if (placed.any((e) => e.hides.any((h) => _isHidden(p, h)))) continue;
    perches.add(p);
    keys.add(base.perchKey(i));
  }
  for (final e in placed) {
    // ほかの場所の植物の後ろに隠れる場所は使わない(`covers`)。鍵は番号のまま(残った場所は同じ鍵)。
    final covered = <int>{
      for (final f in placed)
        if (f != e) ...?catalog.covers['${f.kind}@${f.spot}']?['${e.kind}@${e.spot}'],
    };
    for (var k = 0; k < e.perches.length; k++) {
      if (covered.contains(k)) continue;
      perches.add(e.perches[k]);
      keys.add('p${e.kind}@${e.spot}#$k');
    }
  }
  // 安全網: 隣から隣へつながる、いちばん大きい組だけ(鍵は残った場所のまま)。
  if (!keepIslands) {
    final keep = largestPerchGroup(perches);
    if (keep.length < perches.length) {
      perches = [for (final i in keep) perches[i]];
      keys = [for (final i in keep) keys[i]];
    }
  }
  final layers = [
    for (final e in placed)
      ScenePlant(
        kind: e.kind,
        spot: e.spot,
        asset: catalog.assetOf(e),
        states: catalog.statesOf(e),
        grounded: e.grounded,
        x0: e.x0,
        y0: e.y0,
        w: e.w,
        h: e.h,
        d: e.d,
      ),
  ]..sort((a, b) => a.d != b.d ? b.d.compareTo(a.d) : a.spot.compareTo(b.spot));
  final out = GardenSceneData(
    name: name,
    image: base.image,
    w: base.w,
    h: base.h,
    air: base.air,
    bg: base.bg,
    perches: perches,
    anchors: base.anchors,
    base: base.base,
    plants: layers,
    keys: keys,
    query: base.query,
  );
  // 組み合わせは1人につき数えるほど。試験で何百通りも作るときのために、溜めすぎない。
  if (_composed.length > 256) _composed.clear();
  _composed[cacheKey] = out;
  return out;
}
