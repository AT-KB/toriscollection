/// フィールド案A「窓辺ドット庭園」の試作(issue #63。**既定オフ**。`--dart-define=SCENE_WINDOW=true`)。
///
/// CEO 12/26「Aが好み。背景だけ3Dリアル路線はもう諦める方向」。
/// 庭の絵(3D素材を描いた1枚)の代わりに、**コードで描くドット(矩形の集まり)**の庭を出す。
/// 案B(水彩ボケ)は既定のまま、フラグで見比べる。
///
/// 層(奥から手前。どれも**動かない1枚**。毎コマの処理は増やさない):
///  1. 空(段のある帯)・遠い丘・中景の木・草の地面 … 「一段落とした色」(彩度を抑え、明るい紙の色へ寄せる)。**鳥より引く**。
///  2. 止まれる場所の小物(石・丸太・切り株・テーブル・餌台・池の水・茂み)… 絵の `perches` の位置にそのまま描く
///     (鳥の足の点と絵が食い違わない。止まれる場所の一覧は変えない)。
///  3. 植えた物 … 4つの形([plantForms])と成長の段階。**ここだけ後ろの背景より彩度が高い**(鳥が止まる所)。
///  4. (鳥・時間帯の色味・接地影は、ほかの層が今までどおり)
///  5. 窓辺の前景 … 窓の枠・下の欄干・四隅の葉。止まれる場所には掛けない(試験が全部の場所で確かめる)。
///
/// **新しい大きな絵素材は要らない。** 本素材にしたい部分は設計文書 §2-3(ローカル作業)に分けた。
library;

import 'dart:math' show max, min, sin, sqrt;
import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/rendering.dart' show CustomPainter, Size;

import 'garden_scene.dart';
import 'plant_forms.dart';
import 'plant_season.dart' show SeasonState;
import 'scene_layers.dart' show inForegroundLeaves, kForegroundLeaves;

/// 背景(空・丘・中景・地面)の色。**一段引く**ため、彩度は抑える(試験 A2 が上限を見る)。
const List<Color> kWindowSky = [
  Color(0xFFD5E3E8), Color(0xFFDCE8EA), Color(0xFFE3ECEA), Color(0xFFE9F0E8),
  Color(0xFFEEF1E4), Color(0xFFF2F1E0), Color(0xFFF4F0DC),
];
const Color kWindowHillFar = Color(0xFFCBD8D2);
const Color kWindowHillNear = Color(0xFFBBCBBE);
const Color kWindowMidTree = Color(0xFFAFC2A8);
const Color kWindowMidTrunk = Color(0xFFA8A596);
const List<Color> kWindowGround = [
  Color(0xFFBCCB9E), Color(0xFFB6C799), Color(0xFFB0C294), Color(0xFFAABE8F),
];
const Color kWindowTuftLight = Color(0xFFC6D5AA);
const Color kWindowTuftDark = Color(0xFFA2B686);

/// 背景として塗る色の全部(試験が彩度・明るさを数える)。
List<Color> windowBackdropPalette() => [
      ...kWindowSky, kWindowHillFar, kWindowHillNear, kWindowMidTree,
      kWindowMidTrunk, ...kWindowGround, kWindowTuftLight, kWindowTuftDark,
    ];

// 小物(止まれる場所)の色。
const Color _stone = Color(0xFFC3C0B4);
const Color _stoneLight = Color(0xFFD3D0C4);
const Color _wood = Color(0xFFA48A6C);
const Color _woodLight = Color(0xFFB9A183);
const Color _woodDark = Color(0xFF8A7358);
const Color _water = Color(0xFFB4CFD6);
const Color _waterLight = Color(0xFFCADFE3);
const Color _bush = Color(0xFF8FB07A);
const Color _bushLight = Color(0xFFA6C48B);
const Color _bushDark = Color(0xFF789A68);

/// 地平線の高さ(絵の高さに対する割合)。止まれる場所のいちばん奥(y≈711/1350 = 0.53)より上。
const double kWindowHorizon = 0.40;

/// 窓の枠の太さ(絵の画素。幅 1080 のとき)。止まれる場所のいちばん端(x=73)より外。
const double kWindowFrame = 28;

/// 下の欄干の高さ(絵の画素)。いちばん下の場所(y≈1307)より下。
const double kWindowRail = 22;

/// 前景の欄干の上の縁(絵の高さ H に対する画素)。
double windowRailTop(int h) => h - kWindowRail;

/// 窓の枠・欄干・葉が掛かるか。点 ([x],[y])(絵の画素)が前景の何かの下か。**止まれる場所は全部、掛からない**
/// (試験 A4)。[margin] は鳥の足の点のまわりに残す余白(画素)。
bool underWindowForeground(GardenSceneData s, double x, double y, {double margin = 0}) {
  if (x - margin < kWindowFrame || x + margin > s.w - kWindowFrame) return true;
  if (y - margin < kWindowFrame) return true;
  if (y + margin > windowRailTop(s.h)) return true;
  return inForegroundLeaves(x / s.w, y / s.h, margin: margin / s.w);
}

int _hash(int a, int b) {
  var h = a * 73856093 ^ b * 19349663;
  h = (h ^ (h >> 13)) * 0x5bd1e995 & 0x7fffffff;
  return h;
}

Paint _px(Color c) => Paint()
  ..color = c
  ..isAntiAlias = false;

/// 背景(空・丘・中景・地面・止まれる場所の小物)。植物と前景は別([WindowPlantsPainter]・[WindowFrontPainter])。
class WindowBackPainter extends CustomPainter {
  WindowBackPainter(this.scene);

  final GardenSceneData scene;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / scene.w;
    canvas.save();
    canvas.scale(k, k);
    final w = scene.w.toDouble(), h = scene.h.toDouble();
    final yH = (h * kWindowHorizon).roundToDouble();
    void rect(double l, double t, double r, double b, Color c) =>
        canvas.drawRect(Rect.fromLTRB(l, t, r, b), _px(c));

    // 1. 空(段のある帯)。
    final bandH = yH / kWindowSky.length;
    for (var i = 0; i < kWindowSky.length; i++) {
      rect(0, i * bandH, w, (i + 1) * bandH + 1, kWindowSky[i]);
    }
    // 遠い丘(2枚。列の幅 36 画素・段 12 画素)。
    for (final (layer, color, amp, base) in [
      (0, kWindowHillFar, 70.0, yH - 40),
      (1, kWindowHillNear, 54.0, yH - 6),
    ]) {
      for (var x = 0.0; x < w; x += 36) {
        final v = sin(x / 170 + layer * 2.1) * 0.6 + sin(x / 61 + layer) * 0.4;
        final top = ((base - amp * (0.55 + 0.45 * v)) / 12).round() * 12.0;
        rect(x, top, x + 36, yH + 2, color);
      }
    }
    // 2. 草の地面(段の帯)。
    final gH = (h - yH) / kWindowGround.length;
    for (var i = 0; i < kWindowGround.length; i++) {
      rect(0, yH + i * gH, w, yH + (i + 1) * gH + 1, kWindowGround[i]);
    }
    // 3. 中景の木(段の重ね。地平線に根元)。
    const xs = [60.0, 250.0, 430.0, 640.0, 820.0, 990.0];
    for (var i = 0; i < xs.length; i++) {
      final hh = 120.0 + (_hash(i, 3) % 60);
      final cx = ((xs[i] + (_hash(i, 5) % 30)) / 12).round() * 12.0;
      final base = yH + 18;
      rect(cx - 6, base - hh * 0.4, cx + 6, base, kWindowMidTrunk);
      // 樹冠: 下から3段、上ほど細い。
      for (var t = 0; t < 4; t++) {
        final half = (54.0 - t * 12) + (i % 2) * 6;
        final top = base - hh * 0.35 - (t + 1) * hh * 0.17;
        rect(cx - half, top, cx + half, top + hh * 0.17 + 1, kWindowMidTree);
      }
    }
    // 4. 草の房(決まった点。毎回同じ)。
    for (var n = 0; n < 260; n++) {
      final x = ((_hash(n, 11) % 1000) / 1000 * (w - 40) + 20 / 1) ~/ 6 * 6.0;
      final y = (yH + 24 + (_hash(n, 17) % 1000) / 1000 * (h - yH - 60)) ~/ 6 * 6.0;
      final c = n.isEven ? kWindowTuftLight : kWindowTuftDark;
      rect(x, y, x + 6, y + 12, c);
      rect(x - 6, y + 6, x, y + 12, c);
      rect(x + 6, y + 6, x + 12, y + 12, c);
    }
    // 5. 止まれる場所の小物。奥(y が小さい)から。植えた物の上の場所は植物の絵が持つ。
    final order = [
      for (var i = 0; i < scene.perches.length; i++)
        if (scene.perches[i].plant == null) i
    ]..sort((a, b) => scene.perches[a].y.compareTo(scene.perches[b].y));
    // 池の水: 水の場所のまとまりを、まとめて1つの池に。
    final water = [for (final i in order) if (scene.perches[i].kind == 'water') scene.perches[i]];
    if (water.isNotEmpty) {
      final l = water.map((p) => p.x).reduce(min) - 70;
      final r = water.map((p) => p.x).reduce(max) + 70;
      final t = water.map((p) => p.y).reduce(min) - 36;
      final b = water.map((p) => p.y).reduce(max) + 26;
      for (var y = (t / 12).floor() * 12.0; y < b; y += 12) {
        final f = 1 - ((y - (t + b) / 2).abs() / ((b - t) / 2)).clamp(0.0, 1.0);
        final half = (r - l) / 2 * (0.55 + 0.45 * f);
        final cx = (l + r) / 2;
        rect(((cx - half) / 12).round() * 12.0, y, ((cx + half) / 12).round() * 12.0, y + 12, _water);
        rect(((cx - half * 0.5) / 12).round() * 12.0, y, ((cx - half * 0.1) / 12).round() * 12.0,
            y + 4, _waterLight);
      }
    }
    for (final i in order) {
      final p = scene.perches[i];
      final d = p.dot.toDouble();
      switch (p.kind) {
        case 'flat':
          switch (p.what) {
            case 'log':
              rect(p.x - d * 6, p.y, p.x + d * 6, p.y + d * 3, _wood);
              rect(p.x - d * 6, p.y, p.x + d * 6, p.y + d, _woodLight);
              rect(p.x + d * 5, p.y, p.x + d * 6, p.y + d * 3, _woodDark);
            case 'stump':
              rect(p.x - d * 3.5, p.y, p.x + d * 3.5, p.y + d * 4, _wood);
              rect(p.x - d * 3.5, p.y, p.x + d * 3.5, p.y + d, _woodLight);
              rect(p.x + d * 2.5, p.y + d, p.x + d * 3.5, p.y + d * 4, _woodDark);
            case 'table':
              rect(p.x - d * 7, p.y, p.x + d * 7, p.y + d * 1.5, _woodLight);
              rect(p.x - d * 6, p.y + d * 1.5, p.x - d * 5, p.y + d * 5, _woodDark);
              rect(p.x + d * 5, p.y + d * 1.5, p.x + d * 6, p.y + d * 5, _woodDark);
            default: // stone
              rect(p.x - d * 4.5, p.y, p.x + d * 4.5, p.y + d * 3, _stone);
              rect(p.x - d * 3.5, p.y - d, p.x + d * 3.5, p.y, _stone);
              rect(p.x - d * 3.5, p.y - d, p.x + d * 0.5, p.y, _stoneLight);
          }
        case 'feeder':
          rect(p.x - d * 5, p.y, p.x + d * 5, p.y + d * 1.5, _woodLight); // 台
          rect(p.x - d * 0.5, p.y + d * 1.5, p.x + d * 0.5, p.y + d * 6, _woodDark); // 柱
        case 'shrub':
          final ry = d * 4, rx = d * 8;
          for (var y = -ry; y < ry; y += d) {
            final f = 1 - (y / ry) * (y / ry);
            final half = rx * (f <= 0 ? 0 : f * 0.8 + 0.2);
            final c = y < -ry * 0.3 ? _bushLight : (y > ry * 0.4 ? _bushDark : _bush);
            rect(p.x - half, p.y + d + y, p.x + half, p.y + d + y + d, c);
          }
        default: // ground / water(池は上で)
          break;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WindowBackPainter old) => old.scene.name != scene.name;
}

/// 植えた物(4つの形と成長の段階)。絵の上の植えた場所の枠([ScenePlant])に、遠いものから。
class WindowPlantsPainter extends CustomPainter {
  WindowPlantsPainter(this.scene, this.stages, [this.seasons = const {}]);

  final GardenSceneData scene;

  /// 植物ID → 段階。無い植物は育った扱い。
  final Map<String, PlantStage> stages;

  /// 植物ID → 季節の姿(issue #71。既定オフ。無い植物は今までの絵)。
  final Map<String, SeasonState> seasons;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / scene.w;
    for (final p in scene.plants) {
      final r = Rect.fromLTWH(p.x0 * k, p.y0 * k, p.w * k, p.h * k);
      canvas.save();
      canvas.translate(r.left, r.top);
      // 足元の影(段のある1本)。
      final shadow = _px(const Color(0x33405838));
      canvas.drawRect(
          Rect.fromLTWH(r.width * 0.18, r.height - 4 * k * 3, r.width * 0.64, 4 * k * 3), shadow);
      PlantDotPainter(p.kind, stages[p.kind] ?? PlantStage.grown, season: seasons[p.kind], tiles: kPlantTiles)
          .paint(canvas, Size(r.width, r.height));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(WindowPlantsPainter old) =>
      old.scene.name != scene.name ||
      !_sameStages(old.stages, stages) ||
      !_sameSeasons(old.seasons, seasons);

  static bool _sameSeasons(Map<String, SeasonState> a, Map<String, SeasonState> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  static bool _sameStages(Map<String, PlantStage> a, Map<String, PlantStage> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}

/// 窓辺の前景(枠・欄干・四隅の葉)。鳥より上に1枚。止まれる場所には掛けない。
class WindowFrontPainter extends CustomPainter {
  const WindowFrontPainter(this.w, this.h);

  final int w, h;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / w;
    canvas.save();
    canvas.scale(k, k);
    const wood = Color(0xFF8B7357);
    const woodLight = Color(0xFFA68C6C);
    void rect(double l, double t, double r, double b, Color c) =>
        canvas.drawRect(Rect.fromLTRB(l, t, r, b), _px(c));
    final W = w.toDouble(), H = h.toDouble();
    // 枠(上・左・右)。
    rect(0, 0, W, kWindowFrame, wood);
    rect(0, 0, kWindowFrame, H, wood);
    rect(W - kWindowFrame, 0, W, H, wood);
    rect(kWindowFrame, kWindowFrame - 6, W - kWindowFrame, kWindowFrame, woodLight);
    // 欄干(下)。
    final top = windowRailTop(h);
    rect(0, top, W, H, wood);
    rect(0, top, W, top + 6, woodLight);
    // 四隅の葉(案Bと同じ割合の配置。4画素の格子に揃えた段の楕円)。
    const cell = 6.0;
    final leaf = _px(const Color(0xFF4F7A4C));
    final leafLight = _px(const Color(0xFF6E9A5E));
    for (final l in kForegroundLeaves) {
      final cx = l.cx * W, cy = l.cy * H, rx = l.rx * W, ry = l.ry * H;
      for (var y = cy - ry; y <= cy + ry; y += cell) {
        final dy = (y + cell / 2 - cy) / ry;
        if (dy.abs() > 1) continue;
        final half = rx * sqrt(max(0.0, 1 - dy * dy));
        final x0 = ((cx - half) / cell).floor() * cell;
        final x1 = ((cx + half) / cell).ceil() * cell;
        final yy = (y / cell).floor() * cell;
        canvas.drawRect(Rect.fromLTRB(x0, yy, x1, yy + cell), dy < -0.3 ? leafLight : leaf);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WindowFrontPainter old) => old.w != w || old.h != h;
}
