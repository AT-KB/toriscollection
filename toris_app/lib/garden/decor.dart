/// 庭のかざり(issue #67 B)。たねで迎える**見た目だけ**のもの。1種だけ: 石の水盤(水場)。
///
/// 守ること:
///  - **来訪・退去・確率・図鑑には一切触れない**(`evolveWhileAway` に渡さない)。実際の水場が鳥を呼ぶことはあるが、
///    このゲームの来訪の式にその根拠(データ)が無い。嘘の因果を作らない(原則4)。
///  - **新しい絵素材は要らない**。コードで描くドット(矩形)。庭の絵の右下の隅(止まれる場所の無い所)に置く。
///  - 鳥の止まれる場所・植える場所には掛けない(試験が 2 つの土地の全部の場所で確かめる)。
library;

import 'dart:ui' show Canvas, Color, Paint, Rect;

import 'package:flutter/rendering.dart' show CustomPainter, Size;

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
