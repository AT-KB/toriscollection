/// ポストカードの枠(issue #69)。たねで迎える**見た目だけ**のもの。コードで描く(新しい絵素材なし)。
///
/// 守ること: 枠は鳥・名前・日付・「なぜ来たか」の**上には被らない**(外側のふちだけ)。
/// 付け替え・外しは無料で何度でも。買った枠は減らない。枠は来訪・確率・図鑑に触れない。
library;

import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/rendering.dart' show CustomPainter, Size;

import 'seeds.dart';

/// 枠の太さ(カード幅に対する割合)。カードの余白(幅の .07)より内側に収まる。
const double kFrameThickness = 0.05;

class PostcardFramePainter extends CustomPainter {
  const PostcardFramePainter(this.id);
  final String id;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void rect(double x0, double y0, double x1, double y1, Color c) =>
        canvas.drawRect(Rect.fromLTRB(x0, y0, x1, y1), Paint()..color = c);
    // 4辺に同じ太さの帯を引く(上・下・左・右)。
    void band(double inset, double th, Color c) {
      rect(inset, inset, w - inset, inset + th, c);
      rect(inset, h - inset - th, w - inset, h - inset, c);
      rect(inset, inset, inset + th, h - inset, c);
      rect(w - inset - th, inset, w - inset, h - inset, c);
    }

    switch (id) {
      case kFramePaper:
        // 白いふち + 内側の細い線(写真の紙の縁)
        band(0, w * .035, const Color(0xFFFFFDF6));
        band(w * .035, w * .004, const Color(0xFFD9D2C0));
      case kFrameLeaf:
        // 緑の二重線 + 四隅の葉(小さな四角を斜めに並べたドット)
        band(w * .02, w * .006, const Color(0xFF6E9F4F));
        band(w * .034, w * .003, const Color(0xFF8DBB66));
        final d = w * .018;
        for (final (cx, cy, sx, sy) in [
          (w * .02, w * .02, 1.0, 1.0),
          (w * .98, w * .02, -1.0, 1.0),
          (w * .02, h - w * .02, 1.0, -1.0),
          (w * .98, h - w * .02, -1.0, -1.0),
        ]) {
          for (var i = 0; i < 3; i++) {
            final x = cx + sx * d * (i + 1), y = cy + sy * d * (i + 1);
            rect(
              x - d / 2,
              y - d / 2,
              x + d / 2,
              y + d / 2,
              i == 1 ? const Color(0xFF8DBB66) : const Color(0xFF6E9F4F),
            );
          }
        }
      case kFrameDots:
        // ドットのふち: 同じ大きさの四角が交互の色で並ぶ(ちびドットに合わせる)
        final d = w * .03;
        final nx = (w / d).floor(), ny = (h / d).floor();
        Color c(int i) =>
            i.isEven ? const Color(0xFFB4CFD6) : const Color(0xFFF1D9A8);
        for (var i = 0; i < nx; i++) {
          rect(i * d, 0, (i + 1) * d, d, c(i));
          rect(i * d, h - d, (i + 1) * d, h, c(i + ny));
        }
        for (var j = 1; j < ny - 1; j++) {
          rect(0, j * d, d, (j + 1) * d, c(j));
          rect(w - d, j * d, w, (j + 1) * d, c(j + nx));
        }
    }
  }

  @override
  bool shouldRepaint(PostcardFramePainter old) => old.id != id;
}
