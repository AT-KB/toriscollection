/// 庭の絵に重ねる軽い層の試作(issue #45、設計
/// `docs/team/proposals/2026-12-26_ちびドットを正とする_レイヤー化と動く声物語_設計.md`)。
///
/// **接地・時間帯・視差の3つは既定オフの開発用フラグの裏**(`--dart-define=SCENE_GROUND=true` など)。
/// 案B(水彩)だけは既定オン(issue #51)。
/// 庭の絵そのものは描き直さない。今の絵・切り抜き・鳥の上に重ねるだけ。
/// 電池は [MotionGate] の約束のまま(動くのは前面・庭のタブ・絵が見えているときだけ。毎秒30回まで)。
library;

import 'dart:math' show pi, sin;
import 'dart:ui' show Color;



/// 試作のスイッチ。[dev] は `--dart-define` から(既定はすべてオフ)。
class SceneLayerFlags {
  /// 鳥の接地: 足元の影の芯と、跳ぶ鳥の着地点の予告。
  final bool ground;

  /// 時間帯の色味: 朝・昼・夕・夜。
  final bool timeTint;

  /// わずかな視差: 近いもの(植えた物・鳥)が、ゆっくり数pxだけずれる。
  final bool parallax;

  /// フィールド案B「水彩ボケ絵本庭」(issue #49 で試作、**issue #51 で既定オン**): 背景だけ一段引く
  /// (彩度を落とす・明度を圧縮・静止の軽いぼかし)+ 前景の葉の遮蔽1層。**鳥には何も掛けない。**
  /// オフに戻す開発用フラグ: `--dart-define=SCENE_WATERCOLOR=false`。
  final bool watercolor;

  /// フィールド案A「窓辺ドット庭園」(issue #63 で試作。**既定オフ**): 庭の絵の代わりに、コードで描くドットの庭
  /// (`scene_window.dart`)。案Bと見比べる用。**オンのときは案Bの色の行列・葉は掛けない**(Aが優先)。
  /// オン: `--dart-define=SCENE_WINDOW=true`。
  final bool windowGarden;

  const SceneLayerFlags(
      {this.ground = false,
      this.timeTint = false,
      this.parallax = false,
      this.watercolor = false,
      this.windowGarden = false});

  static const SceneLayerFlags off = SceneLayerFlags();

  static const SceneLayerFlags dev = SceneLayerFlags(
    ground: bool.fromEnvironment('SCENE_GROUND'),
    timeTint: bool.fromEnvironment('SCENE_TIME'),
    parallax: bool.fromEnvironment('SCENE_PARALLAX'),
    watercolor: bool.fromEnvironment('SCENE_WATERCOLOR', defaultValue: true),
    windowGarden: bool.fromEnvironment('SCENE_WINDOW'),
  );

  bool get any => ground || timeTint || parallax || watercolor || windowGarden;
}

/// 時刻(時。小数)→ 絵に重ねる色。昼は null(何も重ねない)。
/// 色は「乗算」で重ねる前提(明るさを少し落とし、色味を寄せる)。濃さは最大でも夜の約 30%。
/// 前後の鍵の間をなめらかにつなぐ(段差で急に変わらない)。
Color? timeTintAt(double hour) {
  // (時, 色)。昼=白(乗算で変化なし)。夜は青、夕は橙、朝はやわらかい黄みの白。
  const keys = <(double, Color)>[
    (0, Color(0xFF7C8CB8)),
    (4.5, Color(0xFF7C8CB8)),
    (6.5, Color(0xFFF4E6D2)), // 朝
    (9, Color(0xFFFFFFFF)),
    (15.5, Color(0xFFFFFFFF)),
    (17.5, Color(0xFFFFD9B0)), // 夕
    (19.5, Color(0xFFA9A3C4)),
    (21, Color(0xFF7C8CB8)),
    (24, Color(0xFF7C8CB8)),
  ];
  final h = hour % 24;
  for (var i = 0; i + 1 < keys.length; i++) {
    final a = keys[i], b = keys[i + 1];
    if (h >= a.$1 && h <= b.$1) {
      final t = b.$1 == a.$1 ? 0.0 : (h - a.$1) / (b.$1 - a.$1);
      final c = Color.lerp(a.$2, b.$2, t)!;
      return c == const Color(0xFFFFFFFF) ? null : c;
    }
  }
  return null;
}

/// 端末の「いまの時」(小数)。
double hourNow() {
  final t = DateTime.now();
  return t.hour + t.minute / 60;
}

/// 4つの顔の名前(試験・文書用)。
String timeFaceOf(double hour) {
  final h = hour % 24;
  if (h >= 5 && h < 9) return 'morning';
  if (h >= 9 && h < 16) return 'day';
  if (h >= 16 && h < 19.5) return 'evening';
  return 'night';
}

/// 視差の横ずれ(論理px)。周期 [periodSec] 秒で ±[amp] をゆっくり往復し、
/// [step](物理px の逆数など)の倍数にそろえる(ドットの格子から外れない。描き直しも減る)。
double parallaxOffset(double seconds,
    {double amp = 2.0, double periodSec = 14, double step = 0.5}) {
  final v = sin(2 * pi * seconds / periodSec) * amp;
  return (v / step).roundToDouble() * step;
}


// ───────────── 案B「水彩ボケ絵本庭」(issue #49。既定オフ) ─────────────

/// 背景の彩度の残し方(1 = そのまま)。一段だけ落とす。
const double kWatercolorSat = 0.74;

/// 背景の明度の圧縮(1 = そのまま)。真ん中の明るさに寄せる(暗い所は少し明るく、明るい所は少し暗く)。
const double kWatercolorSqueeze = 0.84;

/// 明度を寄せる先(0〜255)。真ん中(128)でなく**明るい紙の色**へ寄せる。128 だと背景が暗い鳥の色に
/// 近づいて鳥が読みにくくなった(`tool/watercolor_check.py` で測った。文書 §4-3)。
const double kWatercolorLift = 190;

/// 背景を静止で柔らかくする縮み方。絵を 1/[kWatercolorSoft] の大きさで読み込み、引き伸ばして描く
/// (**読み込むときの1回だけの処理**。毎コマ のぼかし=blur は使わない)。
const int kWatercolorSoft = 3;

/// 彩度を [sat]・明度の圧縮を [squeeze] にする色の行列(`ColorFilter.matrix` の 4×5)。
/// 輝度の重みは Rec.601。**背景の絵と植えた物にだけ掛け、鳥には掛けない。**
List<double> watercolorMatrix(
    {double sat = kWatercolorSat, double squeeze = kWatercolorSqueeze}) {
  const lr = 0.299, lg = 0.587, lb = 0.114;
  final a = (1 - sat);
  // 彩度: 色 = 輝度 + sat × (色 − 輝度)。続けて、明るさを [kWatercolorLift] のほうへ寄せる。
  double m(double lum, bool diag) => squeeze * (a * lum + (diag ? sat : 0));
  final off = (1 - squeeze) * kWatercolorLift;
  return [
    m(lr, true), m(lg, false), m(lb, false), 0, off,
    m(lr, false), m(lg, true), m(lb, false), 0, off,
    m(lr, false), m(lg, false), m(lb, true), 0, off,
    0, 0, 0, 1, 0,
  ];
}

/// 前景の葉の1かたまり。位置・大きさは絵の幅・高さに対する割合(0〜1)。
class LeafBlob {
  final double cx, cy, rx, ry;
  const LeafBlob(this.cx, this.cy, this.rx, this.ry);
}

/// 前景の葉(1層)。**四隅と下の縁だけ**。鳥の止まれる場所には掛けない(試験 W4 が全部の場所で確かめる)。
const List<LeafBlob> kForegroundLeaves = [
  LeafBlob(0.00, 1.00, 0.10, 0.045),
  LeafBlob(0.08, 1.00, 0.06, 0.020),
  LeafBlob(1.00, 1.00, 0.10, 0.045),
  LeafBlob(0.92, 1.00, 0.06, 0.020),
  LeafBlob(0.00, 0.00, 0.12, 0.035),
  LeafBlob(1.00, 0.00, 0.12, 0.035),
];

/// 葉が掛かる範囲に、点 ([fx],[fy]) = (横, 縦の割合) が入るか。
bool inForegroundLeaves(double fx, double fy, {double margin = 0}) {
  for (final l in kForegroundLeaves) {
    final dx = (fx - l.cx) / (l.rx + margin);
    final dy = (fy - l.cy) / (l.ry + margin);
    if (dx * dx + dy * dy <= 1) return true;
  }
  return false;
}
