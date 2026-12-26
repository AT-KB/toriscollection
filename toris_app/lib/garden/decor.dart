/// 庭のかざり(issue #67 B・#69)。たねで迎える**見た目だけ**のもの。石の水盤(水場)と、下の縁の置き石・草むら・小さな柵。
///
/// 守ること:
///  - **来訪・退去・確率・図鑑には一切触れない**(`evolveWhileAway` に渡さない)。実際の水場が鳥を呼ぶことはあるが、
///    このゲームの来訪の式にその根拠(データ)が無い。嘘の因果を作らない(原則4)。
///  - **新しい絵素材は要らない**。コードで描くドット(矩形)。庭の絵の右下の隅と、下の縁の帯(止まれる場所の無い所)に置く。
///  - 出す/しまうは無料・何度でも(`SeedPocket.setDecorShown`)。しまっても持ち物は減らない。
///  - 鳥の止まれる場所・植える場所には掛けない(試験が 2 つの土地の全部の場所で確かめる)。
library;

import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/rendering.dart' show CustomPainter, Size;

import 'seeds.dart';

/// 水盤の置き場所(絵の画素。絵は 1080×1350)。右下の隅。
const double kBasinX0 = 900, kBasinY0 = 1246, kBasinX1 = 1056, kBasinY1 = 1332;

const Color _stone = Color(0xFFC3C0B4);
const Color _stoneLight = Color(0xFFD6D3C8);
const Color _stoneDark = Color(0xFFA7A498);
const Color _water = Color(0xFFB4CFD6);
const Color _waterLight = Color(0xFFD3E6EA);

/// 水盤1つ。ドットは 6 画素(手前の b1 と同じ)。止まった1枚で、動かない。
class BirdBathPainter extends CustomPainter {
  const BirdBathPainter(this.w, this.h);

  /// 絵の大きさ(画素)。
  final int w, h;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / w;
    void rect(double x0, double y0, double x1, double y1, Color c) =>
        canvas.drawRect(Rect.fromLTRB(x0 * k, y0 * k, x1 * k, y1 * k), Paint()..color = c);
    const d = 6.0;
    final l = kBasinX0, r = kBasinX1, t = kBasinY0, b = kBasinY1;
    // 足(台)
    rect(l + d * 9, t + d * 8, r - d * 9, b, _stoneDark);
    rect(l + d * 8, b - d, r - d * 8, b, _stone);
    // ふち(石)。上から: ふち・水・内側の影
    rect(l + d * 2, t + d * 3, r - d * 2, t + d * 8, _stone);
    rect(l + d, t + d * 4, r - d, t + d * 6, _stone);
    rect(l + d * 2, t + d * 3, r - d * 2, t + d * 4, _stoneLight);
    // 水(段のある楕円)
    rect(l + d * 4, t + d * 4, r - d * 4, t + d * 7, _water);
    rect(l + d * 3, t + d * 5, r - d * 3, t + d * 6, _water);
    rect(l + d * 6, t + d * 4, l + d * 11, t + d * 5, _waterLight);
    rect(r - d * 11, t + d * 6, r - d * 7, t + d * 7 - 2, _waterLight);
    // 下のふち
    rect(l + d * 3, t + d * 7, r - d * 3, t + d * 8, _stoneDark);
  }

  @override
  bool shouldRepaint(BirdBathPainter old) => old.w != w || old.h != h;
}

// ── 下の縁の帯(issue #69)。絵の下端の近く。鳥の足の点(止まれる場所)はこの帯より上にある ──
/// 帯の上端と下端(絵の画素。絵は 1080×1350)。2つの土地の止まれる場所の最大の y は 1307。
const double kBandY0 = 1312, kBandY1 = 1346;

/// かざりごとの置き場所(絵の画素の x0, x1)。帯の中。水盤(x900〜)とは重ならない。
const Map<String, (double, double)> kBandX = {
  kDecorTuft: (24, 264),
  kDecorPebbles: (360, 540),
  kDecorFence: (580, 860),
};

/// 下の縁の1種。止まった1枚で、動かない。水盤とは別の層(`BirdBathPainter`)ではなく、これ1つで3種を描く。
class BandDecorPainter extends CustomPainter {
  const BandDecorPainter(this.id, this.w, this.h);
  final String id;
  final int w, h;

  @override
  void paint(Canvas canvas, Size size) {
    final range = kBandX[id];
    if (range == null) return;
    final k = size.width / w;
    void rect(double x0, double y0, double x1, double y1, Color c) =>
        canvas.drawRect(Rect.fromLTRB(x0 * k, y0 * k, x1 * k, y1 * k), Paint()..color = c);
    const d = 6.0;
    final x0 = range.$1, x1 = range.$2, yb = kBandY1;
    switch (id) {
      case kDecorFence:
        // 低い木の柵: 横の板2本・縦の杭が 6 画素の整数倍の間隔
        rect(x0, yb - d * 4, x1, yb - d * 3, _wood);
        rect(x0, yb - d * 2, x1, yb - d, _wood);
        for (var x = x0; x + d * 2 <= x1; x += d * 7) {
          rect(x, yb - d * 5, x + d * 2, yb, _woodLight);
          rect(x + d * 2 - 2, yb - d * 5 + 2, x + d * 2, yb, _woodDark);
          rect(x, yb - d * 5, x + d * 2, yb - d * 5 + 2, _woodDark);
        }
      case kDecorPebbles:
        // 3つの丸石(大・中・小)
        void stone(double x, double wd, double ht) {
          rect(x + d, yb - ht, x + wd - d, yb, _stone);
          rect(x, yb - ht + d, x + wd, yb - d / 2, _stone);
          rect(x + d, yb - ht, x + wd - d * 2, yb - ht + d / 2, _stoneLight);
          rect(x + d, yb - d / 2, x + wd - d, yb, _stoneDark);
        }
        stone(x0, d * 8, d * 4);
        stone(x0 + d * 10, d * 6, d * 3);
        stone(x0 + d * 18, d * 5, d * 2);
      case kDecorTuft:
        // 草むら: 高さの違う葉が 2 画素の幅で並ぶ
        const hs = [2, 4, 3, 5, 3, 4, 2, 3, 5, 4, 2, 3, 4, 2, 3];
        var i = 0;
        for (var x = x0; x + d <= x1 && i < hs.length * 2; x += d * 2.5, i++) {
          final ht = hs[i % hs.length] * d;
          rect(x, yb - ht, x + d, yb, i.isEven ? _grass : _grassLight);
          rect(x + d, yb - ht + d, x + d * 2, yb, i.isEven ? _grassLight : _grass);
        }
    }
  }

  @override
  bool shouldRepaint(BandDecorPainter old) => old.id != id || old.w != w || old.h != h;
}

const Color _wood = Color(0xFFB08A5E);
const Color _woodLight = Color(0xFFC9A476);
const Color _woodDark = Color(0xFF8A6A44);
const Color _grass = Color(0xFF6E9F4F);
const Color _grassLight = Color(0xFF8DBB66);
