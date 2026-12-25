/// 庭の絵に重ねる軽い層の試作(issue #45、設計
/// `docs/team/proposals/2026-12-26_ちびドットを正とする_レイヤー化と動く声物語_設計.md`)。
///
/// **3つとも既定オフの開発用フラグの裏**(`--dart-define=SCENE_GROUND=true` など)。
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

  const SceneLayerFlags(
      {this.ground = false, this.timeTint = false, this.parallax = false});

  static const SceneLayerFlags off = SceneLayerFlags();

  static const SceneLayerFlags dev = SceneLayerFlags(
    ground: bool.fromEnvironment('SCENE_GROUND'),
    timeTint: bool.fromEnvironment('SCENE_TIME'),
    parallax: bool.fromEnvironment('SCENE_PARALLAX'),
  );

  bool get any => ground || timeTint || parallax;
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

