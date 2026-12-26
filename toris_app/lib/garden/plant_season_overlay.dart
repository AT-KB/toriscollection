/// 季節の姿を、**案B(3Dの切り抜き絵)の植えた物**に重ねる(issue #71。既定オフ)。
/// 新しい絵は無い: 色の行列(紅葉・休み・芽ぶき)+ 花/実の点。切り抜きの形は変えない。
/// 案A(ドット)は `plant_forms.dart` が点そのものを替えるので、ここは使わない。
library;

import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/painting.dart' show ColorFilter;
import 'package:flutter/rendering.dart' show CustomPainter, Size;

import 'plant_forms.dart';
import 'plant_season.dart';

/// 切り抜きに掛ける色の行列。掛けない姿は null。
/// 紅葉は**実物の紅葉色が分かる植物だけ**(分からなければ緑のまま)。針葉樹には掛けない。
ColorFilter? seasonColorFilter(String plantId, SeasonState? s) {
  final ph = kPlantPhenology[plantId];
  if (s == null ||
      ph == null ||
      kPlantArchetype[plantId] == PlantArchetype.conifer) {
    return null;
  }
  switch (s) {
    case SeasonState.colour:
      if (ph.autumn == null) return null;
      return const ColorFilter.matrix(<double>[
        1.20, 0.30, 0, 0, 0, //
        0, 0.78, 0, 0, 0,
        0, 0, 0.50, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    case SeasonState.dormant:
    case SeasonState.fruitBare:
      // 彩度を落として褐色寄りに(葉の無い姿の代わり。形は切り抜きのまま)。
      return const ColorFilter.matrix(<double>[
        0.62, 0.30, 0.08, 0, 6, //
        0.25, 0.55, 0.10, 0, 0,
        0.20, 0.25, 0.30, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    case SeasonState.bud:
      return const ColorFilter.matrix(<double>[
        1.0, 0.15, 0, 0, 14, //
        0, 1.05, 0, 0, 14,
        0, 0, 0.80, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    case SeasonState.bloom:
    case SeasonState.fruit:
    case SeasonState.green:
      return null;
  }
}

/// 花・実の点(切り抜きの中の、樹冠・株のあたりに決まった位置で)。点の数は少なめ(絵を壊さない)。
class PlantSeasonDotsPainter extends CustomPainter {
  PlantSeasonDotsPainter(this.plantId, this.season);

  final String plantId;
  final SeasonState? season;

  @override
  void paint(Canvas canvas, Size size) {
    final ph = kPlantPhenology[plantId];
    final a = kPlantArchetype[plantId];
    final s = season;
    if (ph == null || s == null || a == null || a == PlantArchetype.conifer) {
      return;
    }
    final Color? c = switch (s) {
      SeasonState.bloom => ph.bloom,
      SeasonState.fruit || SeasonState.fruitBare => ph.fruit,
      _ => null,
    };
    if (c == null) return;
    // 点を置く楕円(枠に対する割合): 高木は上のほう・低木は下のほう・草は上の細い帯。
    final (cx, cy, rx, ry, n) = switch (a) {
      PlantArchetype.broadleaf => (0.50, 0.36, 0.30, 0.26, 26),
      PlantArchetype.shrub => (0.50, 0.68, 0.30, 0.18, 18),
      PlantArchetype.herb => (0.50, 0.30, 0.20, 0.22, 10),
      PlantArchetype.conifer => (0.5, 0.5, 0.0, 0.0, 0),
    };
    final cell = size.width / 40;
    final paint = Paint()
      ..isAntiAlias = false
      ..color = c;
    for (var i = 0; i < n; i++) {
      // 同じ植物はいつも同じ位置(ちらつかない)。楕円の中に収める。
      final u = _h(i * 2 + 1) / 1000.0, v = _h(i * 2 + 2) / 1000.0;
      final dx = (u * 2 - 1), dy = (v * 2 - 1);
      if (dx * dx + dy * dy > 1) continue;
      canvas.drawRect(
        Rect.fromLTWH(
          (cx + dx * rx) * size.width,
          (cy + dy * ry) * size.height,
          cell,
          cell,
        ),
        paint,
      );
    }
  }

  int _h(int i) {
    var h = (i * 2654435761 + plantId.hashCode * 40503) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 0x5bd1e995) & 0x7fffffff;
    return (h ^ (h >> 15)) % 1000;
  }

  @override
  bool shouldRepaint(PlantSeasonDotsPainter old) =>
      old.plantId != plantId || old.season != season;
}
