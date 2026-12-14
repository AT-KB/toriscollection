/// ちびドット(庭の鳥・きょうの一羽の答え合わせ)。CEO 2026-11-29 ドット絵の戦略 C
/// 「庭ではかわいく、図鑑では本物に」。
///
/// 絵は `tools/chibi_sprites.py` が書く `assets/sprites/chibi/{id}.png`(全43種。
/// 小さい鳥 18×16 ドット、中くらい 22×19、大きい 25×22、アオサギ 25×28)。
/// **いちばん下の行が足(指)**。
///
/// ## ドットの決まり(仕様 §1-2)
/// 1ドット = round(2 × 端末の倍率) **物理px**(Pixel 6a・9a は倍率2.625 → 5px)。
/// 論理pxはそこから逆算する(5 / 2.625 ≒ 1.905)。「1ドット=2論理px」のままだと
/// 5.25物理pxになり、ドットの幅が5と6でまざる。
/// 拡大は物理pxの整数倍・最近傍(`FilterQuality.none`)だけ。回転しない。
/// **位置も物理pxにそろえる**([PixelSnap])— 庭の原点は左の余白 20論理px =
/// 52.5物理px と半端で、そのまま描くとドットの境目が画素の真ん中に落ちる。
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// ちびドットの大きさ(ドット数 = PNG の画素数)。
typedef ChibiSize = ({int w, int h});

/// 絵の無い種の代役(`BirdMark`)に使う枠。小さい鳥と同じ。
const ChibiSize kChibiFallback = (w: 18, h: 16);

/// 庭の1ドットの物理px。round(2 × 端末の倍率)、最小1。
/// Dart の round は .5 を0から遠いほうへ丸める(倍率2.75 → 5.5 → 6)。
int gardenDotPhysical(double devicePixelRatio) =>
    max(1, (2 * devicePixelRatio).round());

/// PNG の見出し(IHDR)から幅・高さ。PNG でなければ null。
/// 庭の席は鳥ごとの絵の幅で割るので、絵を読み終える前に大きさが要る。
ChibiSize? pngSize(Uint8List b) {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  if (b.length < 24) return null;
  for (var i = 0; i < sig.length; i++) {
    if (b[i] != sig[i]) return null;
  }
  final d = ByteData.sublistView(b);
  final w = d.getUint32(16);
  final h = d.getUint32(20);
  if (w <= 0 || h <= 0) return null;
  return (w: w, h: h);
}

/// その土地でいちばん絵の幅が広い4種の、幅の合計(ドット)。
///
/// 庭の滞在は最大4羽で、儀式は全員が奥の枝から始まる(`ritual.dart`)。
/// 4羽が1本の枝に並んでも重ならない幅を、**来ている鳥ではなく土地で**決めておく
/// (来ている鳥で決めると、大きい鳥が来るたびにドットの大きさが変わってしまう)。
int widestFourDots(Iterable<String> ids, Map<String, ChibiSize> sizes) {
  final ws = [for (final id in ids) (sizes[id] ?? kChibiFallback).w]
    ..sort((a, b) => b.compareTo(a));
  return ws.take(4).fold(0, (a, b) => a + b);
}

/// 奥行きの「空気の色」(仕様 §3-7・B14)。奥の枝の鳥は空の地平の色に10%、
/// 中は5%、手前は0%寄せる。**半透明にはしない**(色を寄せるだけ)。夜は半分。
double airTintStrength(String depth, {bool night = false}) {
  final s = switch (depth) {
    'b3' => 0.10,
    'b2' => 0.05,
    _ => 0.0,
  };
  return night ? s / 2 : s;
}

/// [global](論理px)を物理pxの格子にそろえるために、足すずれ(論理px)。
/// 1物理px の半分より小さい。
Offset pixelSnapShift(Offset global, double devicePixelRatio) {
  double f(double v) {
    final p = v * devicePixelRatio;
    return (p.roundToDouble() - p) / devicePixelRatio;
  }

  return Offset(f(global.dx), f(global.dy));
}

/// 子を、**画面の物理ピクセルの格子にそろえて**描く。
///
/// 描く瞬間に自分の画面上の位置を測り、半端(1物理px未満)を足し引きして子を描く。
/// 中の鳥の位置と大きさがドットの整数倍なら、ドットはどれも同じ物理px になる。
/// ⚠️ スクロールで動かしたあとは、次に描き直すまで前のそろえ方のまま
/// (リストの項目はスクロールでは描き直されない)。庭は画面の一番上にあるので、
/// ふだん見る位置ではそろっている。
class PixelSnap extends SingleChildRenderObjectWidget {
  const PixelSnap({super.key, super.child});

  @override
  RenderPixelSnap createRenderObject(BuildContext context) =>
      RenderPixelSnap(MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderPixelSnap renderObject) {
    renderObject.devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class RenderPixelSnap extends RenderProxyBox {
  RenderPixelSnap(this._dpr);

  double _dpr;
  set devicePixelRatio(double v) {
    if (v == _dpr) return;
    _dpr = v;
    markNeedsPaint();
  }

  /// いま足しているずれ(論理px)。描いたときに決まる。
  Offset get shift => _shift;
  Offset _shift = Offset.zero;

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    _shift = pixelSnapShift(localToGlobal(Offset.zero), _dpr);
    context.paintChild(c, offset + _shift);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    return result.addWithPaintOffset(
      offset: _shift,
      position: position,
      hitTest: (r, p) => c.hitTest(r, position: p),
    );
  }
}

/// ちびドットを、1ドット = [dot] 論理px(物理pxの整数倍)で描く。
///
/// [tint] は奥行きの空気の色(`BlendMode.srcATop` で、不透明な画素の色だけを寄せる。
/// 透明な所は透明のまま、鳥は半透明にならない)。
class ChibiImage extends StatelessWidget {
  final String asset;
  final ChibiSize size;
  final double dot;
  final Color? tint;
  const ChibiImage(
    this.asset, {
    super.key,
    required this.size,
    required this.dot,
    this.tint,
  });

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        width: size.w * dot,
        height: size.h * dot,
        // 絵は小さい(18×16)。既定の scaleDown だと拡大されないので fill で
        // 枠いっぱいに(枠は絵の整数倍なので、縦横の比は変わらない)。
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
        isAntiAlias: false,
        gaplessPlayback: true,
        color: tint,
        colorBlendMode: tint == null ? null : BlendMode.srcATop,
      );
}
