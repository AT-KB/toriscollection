/// 植物4アーキタイプの簡易ドット表現(issue #63、設計
/// `docs/team/proposals/2026-12-26_フィールド案A_止まり場所の見直し_植物4種_設計.md`)。
///
/// CEO 12/26「植物はどんな感じ? 4種くらいで簡易化して表現したいね」。
/// 32種の植物を、庭で見分けられる **4つの形**(広葉の高木・針葉の高木・低木・草と穂)に割り当て、
/// 成長の3段階(芽・わかば・育った)を、コードで描くドット(矩形の集まり)で出す。
/// **生態データ(`plants.json`・食物網・到来確率)は1行も変えない。** これは見た目の表現だけ。
///
/// 形と段階は**純粋な関数**(格子の点の一覧)にして試験する。描くのは [PlantDotPainter] で、
/// 動かない(再描画は植物・段階が変わるときだけ)。
library;

import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/painting.dart' show HSLColor;
import 'package:flutter/rendering.dart' show CustomPainter, Size;

import 'plant_season.dart';
import 'plant_tiles.dart';

export 'plant_tiles.dart' show kPlantTiles, kTileCols, kTileRows, kTileOutline, plantTileCells;

/// 4つの形。
enum PlantArchetype {
  /// 広葉の高木(丸い樹冠。サクラ・カキ・オーク・ハナミズキ など)。
  broadleaf,

  /// 針葉の高木(とがった三角の重なり。アカマツ・テーダマツ・エンピツビャクシン)。
  conifer,

  /// 低木(地面近くの丸いかたまり。ナンテン・ツバキ・ムラサキシキブ など)。
  shrub,

  /// 草と穂(細い茎+先の穂・花。イネ・ススキ・ヒマワリ・ヨウシュヤマゴボウ)。
  herb,
}

/// 成長の3段階。
enum PlantStage { sprout, young, grown }

/// 植物ID → 形。`assets/data/plants.json` の32種すべて(試験が漏れ・余りを見る)。
/// 割り当ての理由(実物の姿)は設計文書の表。
const Map<String, PlantArchetype> kPlantArchetype = {
  // 広葉の高木(落葉・常緑広葉)
  'sakura': PlantArchetype.broadleaf, 'ume': PlantArchetype.broadleaf,
  'kaki': PlantArchetype.broadleaf, 'momiji': PlantArchetype.broadleaf,
  'egonoki': PlantArchetype.broadleaf, 'enoki': PlantArchetype.broadleaf,
  'kobushi': PlantArchetype.broadleaf, 'kunugi': PlantArchetype.broadleaf,
  'kuwa': PlantArchetype.broadleaf, 'dogwood': PlantArchetype.broadleaf,
  'magnolia': PlantArchetype.broadleaf, 'red_maple': PlantArchetype.broadleaf,
  'redbud': PlantArchetype.broadleaf, 'service_berry': PlantArchetype.broadleaf,
  'sourwood': PlantArchetype.broadleaf, 'sweetbay': PlantArchetype.broadleaf,
  'tulip_tree': PlantArchetype.broadleaf, 'white_oak': PlantArchetype.broadleaf,
  // 針葉の高木
  'pine': PlantArchetype.conifer, 'loblolly': PlantArchetype.conifer,
  'red_cedar': PlantArchetype.conifer,
  // 低木
  'nanten': PlantArchetype.shrub, 'camellia': PlantArchetype.shrub,
  'sazanka': PlantArchetype.shrub, 'murasaki_shikibu': PlantArchetype.shrub,
  'noibara': PlantArchetype.shrub, 'beautyberry': PlantArchetype.shrub,
  'buttonbush': PlantArchetype.shrub,
  // 草と穂
  'rice': PlantArchetype.herb, 'susuki': PlantArchetype.herb,
  'sunflower': PlantArchetype.herb, 'pokeweed': PlantArchetype.herb,
};

/// 花・実・紅葉の差し色(育ったときだけ点で足す)。**実物の色だけ**。分からない種は無し(緑のまま)。
const Map<String, Color> kPlantAccent = {
  'sakura': Color(0xFFE9A9B8), 'ume': Color(0xFFE6A0B0), 'kaki': Color(0xFFE08A3C),
  'momiji': Color(0xFFC8553D), 'kobushi': Color(0xFFF1EBDD),
  'dogwood': Color(0xFFF4EFE4), 'magnolia': Color(0xFFF1EBDD),
  'redbud': Color(0xFFB24E8C), 'red_maple': Color(0xFFC8553D),
  'nanten': Color(0xFFC8453B), 'camellia': Color(0xFFC8453B),
  'sazanka': Color(0xFFEBC9D2), 'murasaki_shikibu': Color(0xFF8E5BA8),
  'beautyberry': Color(0xFF8E5BA8), 'noibara': Color(0xFFF4EFE4),
  'sunflower': Color(0xFFE9C23A), 'susuki': Color(0xFFD9CFA8),
  'rice': Color(0xFFD8C46A), 'pokeweed': Color(0xFF6E3A66),
};

/// 植えてからの日数 → 段階。**減らない**(日数は増えるだけ)。分からない(記録が無い)ものは育った扱い
/// (昔から植えてあるものが、更新で芽に戻らない。罰しない)。
PlantStage plantStageOf(int? daysPlanted) {
  if (daysPlanted == null) return PlantStage.grown;
  if (daysPlanted < kSproutDays) return PlantStage.sprout;
  if (daysPlanted < kYoungDays) return PlantStage.young;
  return PlantStage.grown;
}

/// 芽 → わかばに変わる日数(植えた日が 0 日目)。
const int kSproutDays = 3;

/// わかば → 育ったに変わる日数。
const int kYoungDays = 10;

/// 「草(低い形)」の段階が早いか: 草と低木は1つ早く育つ(実物でも低い物は早い)。**見た目だけ。**
PlantStage plantStageFor(String plantId, int? daysPlanted) {
  final a = kPlantArchetype[plantId];
  if (daysPlanted == null) return PlantStage.grown;
  if (a == PlantArchetype.herb || a == PlantArchetype.shrub) {
    return plantStageOf(daysPlanted + 2);
  }
  return plantStageOf(daysPlanted);
}

/// 格子の1点。`c` 列・`r` 行(左上が 0,0)、色の種類。
typedef DotCell = ({int c, int r, PlantTone tone});

/// 色の種類(実際の色は [PlantDotPainter] が決める)。
enum PlantTone {
  trunk, dark, mid, light, accent,

  /// 季節(issue #71): 花・実・枯れ草。
  bloom, fruit, dry,

  /// 金銀風タイル(issue #88): 太い輪郭。タイル表現のときだけ出る。
  outline
}

/// 格子の大きさ(列×行)。形はこの中の下の真ん中に立つ。
const int kPlantCols = 20;
const int kPlantRows = 24;

/// 形 [a]・段階 [s] の点の一覧(**純粋**。同じ入力なら同じ並び・同じ内容)。
/// [accent] が true で、育ったときだけ差し色の点が付く。
List<DotCell> plantDotCells(PlantArchetype a, PlantStage s,
    {bool accent = false,
    SeasonState? season,
    bool bloomBeforeLeaves = false,
    bool hasBloomColour = false,
    bool hasFruitColour = false,
    bool tiles = false}) {
  final cells = tiles
      ? plantTileCells(a, s, accent: accent && season == null)
      : _baseCells(a, s, accent: accent && season == null);
  if (season == null || s == PlantStage.sprout) return cells;
  return _applySeason(cells, a, s, season,
      bloomBeforeLeaves: bloomBeforeLeaves,
      hasBloomColour: hasBloomColour,
      hasFruitColour: hasFruitColour,
      rows: tiles ? kTileRows : kPlantRows);
}

/// 季節の姿を、もとの点の一覧に重ねる(**純粋**。位置から決まる擬似乱数なのでちらつかない)。
/// 新しい絵は無い: 点を間引く・色の種類を替える・花/実の点に替える、だけ。
List<DotCell> _applySeason(List<DotCell> base, PlantArchetype a, PlantStage s, SeasonState season,
    {required bool bloomBeforeLeaves,
    required bool hasBloomColour,
    required bool hasFruitColour,
    int rows = kPlantRows}) {
  final grown = s == PlantStage.grown;
  final out = <DotCell>[];
  bool pick(DotCell d, int pct, [int salt = 0]) => _mix(d.c + salt, d.r) % 100 < pct;
  bool leaf(DotCell d) =>
      d.tone == PlantTone.light || d.tone == PlantTone.mid || d.tone == PlantTone.dark;
  DotCell as(DotCell d, PlantTone t) => (c: d.c, r: d.r, tone: t);

  if (a == PlantArchetype.conifer) {
    // 常緑。実だけ(球果)を少し。それ以外は変えない。
    for (final d in base) {
      out.add(season == SeasonState.fruit && grown && hasFruitColour && leaf(d) && pick(d, 12, 7)
          ? as(d, PlantTone.fruit)
          : d);
    }
    return out;
  }

  if (a == PlantArchetype.herb) {
    switch (season) {
      case SeasonState.dormant:
      case SeasonState.fruitBare:
        // 地上部が枯れて、茎だけが立つ(乾いた色。穂・葉の点は無い)。
        for (final d in base) {
          if (d.tone == PlantTone.mid) out.add(as(d, PlantTone.dry));
        }
      case SeasonState.bud:
        // 芽ぶき: 茎の下のほうだけ(低く、小さく)。
        for (final d in base) {
          if (d.r >= rows - (rows / 3).round() && (d.tone == PlantTone.mid || d.tone == PlantTone.light)) {
            out.add(as(d, PlantTone.light));
          }
        }
      case SeasonState.bloom:
        for (final d in base) {
          out.add(d.tone == PlantTone.light && grown && hasBloomColour && pick(d, 55)
              ? as(d, PlantTone.bloom)
              : d);
        }
      case SeasonState.fruit:
        // 穂・花の頭(茎の先)を実の色に。
        for (final d in base) {
          out.add(d.tone == PlantTone.light && grown && hasFruitColour && _isHead(d, base)
              ? as(d, PlantTone.fruit)
              : d);
        }
      case SeasonState.colour:
        for (final d in base) {
          out.add(leaf(d) ? as(d, PlantTone.dry) : d);
        }
      case SeasonState.green:
        out.addAll(base);
    }
    return out;
  }

  switch (season) {
    case SeasonState.green:
      return base;
    case SeasonState.dormant:
    case SeasonState.fruitBare:
      // 葉が落ちる: 幹と、枝ぶりの点だけ(樹冠の点の一部を枝の色に)。
      for (final d in base) {
        if (d.tone == PlantTone.trunk) {
          out.add(d);
        } else if (leaf(d) && pick(d, 15)) {
          out.add(as(d, PlantTone.trunk));
        } else if (season == SeasonState.fruitBare && grown && hasFruitColour && leaf(d) && pick(d, 12, 5)) {
          out.add(as(d, PlantTone.fruit));
        }
      }
    case SeasonState.bud:
      // 芽ぶき: 若い葉がまばらに(明るい緑)。
      for (final d in base) {
        if (d.tone == PlantTone.trunk) {
          out.add(d);
        } else if (leaf(d) && pick(d, 45)) {
          out.add(as(d, PlantTone.light));
        }
      }
    case SeasonState.bloom:
      for (final d in base) {
        if (d.tone == PlantTone.trunk) {
          out.add(d);
        } else if (!leaf(d)) {
          out.add(d);
        } else if (grown && hasBloomColour) {
          if (bloomBeforeLeaves) {
            // 葉より先に咲く: 樹冠の多くが花、残りは枝。
            if (pick(d, 70)) out.add(as(d, pick(d, 62, 3) ? PlantTone.bloom : PlantTone.trunk));
          } else {
            out.add(pick(d, 28, 3) ? as(d, PlantTone.bloom) : d);
          }
        } else if (bloomBeforeLeaves) {
          // 色の分からない・まだ小さいとき: 若い葉がまばらに。
          if (pick(d, 55)) out.add(as(d, PlantTone.light));
        } else {
          out.add(d);
        }
      }
    case SeasonState.fruit:
      for (final d in base) {
        out.add(leaf(d) && grown && hasFruitColour && pick(d, 14, 5) ? as(d, PlantTone.fruit) : d);
      }
    case SeasonState.colour:
      // 紅葉: 点の位置はそのまま。色の種類を替えるだけ(painter が秋の色にする)。
      return base;
  }
  return out;
}

/// 草の「頭」: 茎の先(2つ上に明るい点が続かない)。
bool _isHead(DotCell d, List<DotCell> all) =>
    !all.any((o) => o.c == d.c && o.r == d.r - 2 && o.tone == PlantTone.light);

List<DotCell> _baseCells(PlantArchetype a, PlantStage s, {bool accent = false}) {
  final out = <int, DotCell>{}; // r*cols+c → 点(あとから描いたものが上)
  void put(int c, int r, PlantTone t) {
    if (c < 0 || c >= kPlantCols || r < 0 || r >= kPlantRows) return;
    out[r * kPlantCols + c] = (c: c, r: r, tone: t);
  }

  final mid = kPlantCols ~/ 2; // 10
  final base = kPlantRows - 1; // 地面の行

  // 芽: どの形も同じ小さな双葉(まだ種類は分からない。実物でも芽は似ている)。
  if (s == PlantStage.sprout) {
    for (var r = base - 2; r <= base; r++) {
      put(mid, r, PlantTone.mid);
    }
    put(mid - 1, base - 3, PlantTone.light);
    put(mid - 2, base - 3, PlantTone.light);
    put(mid + 1, base - 4, PlantTone.light);
    put(mid + 2, base - 4, PlantTone.light);
    return out.values.toList();
  }

  final f = s == PlantStage.young ? 0.62 : 1.0; // 大きさの割合

  // 楕円の塗り(中心 cx,cy・半径 rx,ry)。上は明るく、下は暗く。
  void blob(double cx, double cy, double rx, double ry) {
    for (var r = (cy - ry).floor(); r <= (cy + ry).ceil(); r++) {
      for (var c = (cx - rx).floor(); c <= (cx + rx).ceil(); c++) {
        final dx = (c + 0.5 - cx) / rx, dy = (r + 0.5 - cy) / ry;
        if (dx * dx + dy * dy > 1) continue;
        final lit = dy * 0.7 + dx * 0.3; // 左上が明るい
        put(c, r, lit < -0.25 ? PlantTone.light : (lit > 0.35 ? PlantTone.dark : PlantTone.mid));
      }
    }
  }

  switch (a) {
    case PlantArchetype.broadleaf:
      final h = (kPlantRows * f).round();
      final trunkH = (h * 0.38).round();
      for (var r = base - trunkH + 1; r <= base; r++) {
        put(mid - 1, r, PlantTone.trunk);
        put(mid, r, PlantTone.trunk);
      }
      final ry = (h - trunkH) / 2;
      blob(mid.toDouble(), base - trunkH - ry + 2, 8.5 * f + 1.5, ry);
    case PlantArchetype.conifer:
      final h = (kPlantRows * f).round();
      for (var r = base - 2; r <= base; r++) {
        put(mid, r, PlantTone.trunk);
      }
      // 三角を3段重ねる(下ほど広い)。
      final tiers = 3;
      final tierH = ((h - 3) / tiers).ceil() + 1;
      for (var t = 0; t < tiers; t++) {
        final bottom = base - 3 - t * (tierH - 2);
        final wMax = (6.0 - t * 1.4) * f + 1;
        for (var k = 0; k < tierH; k++) {
          final r = bottom - k;
          final half = wMax * (1 - k / tierH);
          for (var c = (mid - half).ceil(); c <= (mid + half).floor(); c++) {
            put(c, r, c < mid - half * 0.2 ? PlantTone.light : (c > mid + half * 0.4 ? PlantTone.dark : PlantTone.mid));
          }
        }
      }
    case PlantArchetype.shrub:
      final h = (kPlantRows * 0.46 * f).round();
      blob(mid.toDouble(), base - h / 2 + 1, 8.0 * f + 1, h / 2);
      // 低木は幹が見えない(地面から直接)。株元の暗い1行。
      for (var c = mid - 2; c <= mid + 2; c++) {
        put(c, base, PlantTone.dark);
      }
    case PlantArchetype.herb:
      // 細い茎の束(3本)+先の穂・花。
      final stems = [mid - 3, mid, mid + 3];
      for (var i = 0; i < stems.length; i++) {
        final hh = ((kPlantRows * (0.62 - i % 2 * 0.14)) * f).round();
        for (var r = base - hh + 1; r <= base; r++) {
          put(stems[i], r, PlantTone.mid);
        }
        // 葉(茎の途中に横へ1〜2点)
        put(stems[i] - 1, base - (hh ~/ 3), PlantTone.light);
        put(stems[i] + 1, base - (hh * 2 ~/ 3), PlantTone.light);
        // 穂・花の頭(育ったときだけ差し色。その前は緑の穂先)
        final top = base - hh;
        final head = (s == PlantStage.grown && accent) ? PlantTone.accent : PlantTone.light;
        put(stems[i], top, head);
        put(stems[i] - 1, top, head);
        put(stems[i] + 1, top, head);
        put(stems[i], top - 1, head);
      }
  }

  // 差し色(育った高木・低木に、決まった位置の点)。同じ植物はいつも同じ場所(ちらつかない)。
  if (accent && s == PlantStage.grown && a != PlantArchetype.herb) {
    final cells = out.values.where((d) => d.tone == PlantTone.light || d.tone == PlantTone.mid).toList()
      ..sort((x, y) => x.r != y.r ? x.r.compareTo(y.r) : x.c.compareTo(y.c));
    for (var i = 0; i < cells.length; i++) {
      if (_mix(cells[i].c, cells[i].r) % 100 < 20) {
        put(cells[i].c, cells[i].r, PlantTone.accent);
      }
    }
  }
  return out.values.toList()
    ..sort((x, y) => x.r != y.r ? x.r.compareTo(y.r) : x.c.compareTo(y.c));
}

/// 点の位置から決まる擬似乱数(同じ位置はいつも同じ。ちらつかない・縞にならない)。
int _mix(int c, int r) {
  var h = (c * 73856093) ^ (r * 19349663);
  h = ((h ^ (h >> 13)) * 0x5bd1e995) & 0x7fffffff;
  return (h ^ (h >> 15)) & 0x7fffffff;
}

/// 形・段階を描く絵(動かない)。[rect] は絵の上の四角(植えた場所の枠)。
/// 点の大きさは枠の高さと幅の小さいほうに合わせた正方形で、枠の下の真ん中に置く。
class PlantDotPainter extends CustomPainter {
  PlantDotPainter(this.plantId, this.stage, {this.season, this.tiles = false});

  final String plantId;
  final PlantStage stage;

  /// 季節の姿(issue #71。null なら今までの絵)。
  final SeasonState? season;

  /// 金銀風タイル(issue #88。案Aの中で既定オン `PLANT_TILES=false` で戻す)。粗い格子・太い輪郭・少ない色。
  final bool tiles;

  static const _green = {
    PlantTone.trunk: Color(0xFF7A604A),
    PlantTone.dark: Color(0xFF4C7550),
    PlantTone.mid: Color(0xFF6A9A5E),
    PlantTone.light: Color(0xFF93BC74),
  };
  static const _coniferGreen = {
    PlantTone.trunk: Color(0xFF7A604A),
    PlantTone.dark: Color(0xFF365E4A),
    PlantTone.mid: Color(0xFF4A7A5C),
    PlantTone.light: Color(0xFF6E9A72),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final a = kPlantArchetype[plantId] ?? PlantArchetype.shrub;
    final accent = kPlantAccent[plantId];
    final cols = tiles ? kTileCols : kPlantCols, rows = tiles ? kTileRows : kPlantRows;
    final cell = (size.width / cols) < (size.height / rows) ? size.width / cols : size.height / rows;
    final w = cell * cols, h = cell * rows;
    final x0 = (size.width - w) / 2, y0 = size.height - h;
    var pal = a == PlantArchetype.conifer ? _coniferGreen : _green;
    final ph = season == null ? null : kPlantPhenology[plantId];
    if (season == SeasonState.colour && ph?.autumn != null && a != PlantArchetype.conifer) {
      pal = _autumnPalette(ph!.autumn!, pal[PlantTone.trunk]!);
    }
    final paint = Paint()..isAntiAlias = false;
    final cells = plantDotCells(a, stage,
        accent: accent != null,
        season: ph == null ? null : season,
        bloomBeforeLeaves: ph?.bloomBeforeLeaves ?? false,
        hasBloomColour: ph?.bloom != null,
        hasFruitColour: ph?.fruit != null,
        tiles: tiles);
    for (final d in cells) {
      paint.color = switch (d.tone) {
        PlantTone.accent => accent ?? pal[PlantTone.light]!,
        PlantTone.bloom => ph?.bloom ?? pal[PlantTone.light]!,
        PlantTone.fruit => ph?.fruit ?? pal[PlantTone.light]!,
        PlantTone.dry => const Color(0xFFC9B98C),
        PlantTone.outline => kTileOutline,
        _ => pal[d.tone]!,
      };
      canvas.drawRect(
          Rect.fromLTWH(x0 + d.c * cell, y0 + d.r * cell, cell + 0.5, cell + 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(PlantDotPainter old) =>
      old.plantId != plantId || old.stage != stage || old.season != season || old.tiles != tiles;

  /// 紅葉の3色(明・中・暗)。中の色が実物の色、明暗はそこから。
  static Map<PlantTone, Color> _autumnPalette(Color c, Color trunk) {
    Color shade(double dl) {
      final h = HSLColor.fromColor(c);
      return h.withLightness((h.lightness + dl).clamp(0.0, 1.0)).toColor();
    }

    return {
      PlantTone.trunk: trunk,
      PlantTone.dark: shade(-0.12),
      PlantTone.mid: c,
      PlantTone.light: shade(0.10),
    };
  }
}
