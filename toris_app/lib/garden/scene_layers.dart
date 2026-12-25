/// 庭の「層」の試作 — 接地・時間帯の色味・わずかな視差
/// (設計 `2026-12-26_ちびドットを正とする_フィールドの層と共有モーメント.md`。issue #45)。
///
/// **すべて既定オフの開発用フラグの裏**。`--dart-define=GARDEN_LAYERS=grounding,daypart,parallax`
/// (または `all`)で作った版でだけ効く。何も指定しなければ、庭は今までと1画素も変わらない
/// (試験 `scene_layers_test.dart` が確かめる)。
///
/// 中身は純粋な関数だけ(試験する)。動くもの([SceneSway])だけが時計を持ち、
/// `MotionGate`(`scene_motion.dart`)が「動いてよい」と言う間しか刻まない。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

/// どの層を出すか。
@immutable
class SceneLayerFlags {
  /// 鳥の足元の柔らかい影(枝の上にも、ごく薄く)。
  final bool grounding;

  /// 時間帯の色味(朝・昼・夕・夜)。絵は1枚のまま、掛ける色だけ変える。
  final bool daypart;

  /// わずかな視差(手前の段の鳥が、ゆっくり数px ゆれる)。
  final bool parallax;

  const SceneLayerFlags({
    this.grounding = false,
    this.daypart = false,
    this.parallax = false,
  });

  static const SceneLayerFlags off = SceneLayerFlags();
  static const SceneLayerFlags all =
      SceneLayerFlags(grounding: true, daypart: true, parallax: true);

  bool get any => grounding || daypart || parallax;

  /// `grounding,daypart` / `all` / 空 を読む。知らない語は無視する。
  static SceneLayerFlags parse(String s) {
    final w = s.split(',').map((e) => e.trim().toLowerCase()).toSet();
    if (w.contains('all')) return all;
    return SceneLayerFlags(
      grounding: w.contains('grounding'),
      daypart: w.contains('daypart'),
      parallax: w.contains('parallax'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SceneLayerFlags &&
      other.grounding == grounding &&
      other.daypart == daypart &&
      other.parallax == parallax;

  @override
  int get hashCode => Object.hash(grounding, daypart, parallax);

  @override
  String toString() =>
      'SceneLayerFlags(grounding: $grounding, daypart: $daypart, parallax: $parallax)';
}

const String _fromBuildSpec = String.fromEnvironment('GARDEN_LAYERS');

/// いま使う指定。作ったときの `--dart-define=GARDEN_LAYERS=...`(空 = オフ)。試験が差し替える。
SceneLayerFlags sceneLayerFlags = _fromBuildSpec == ''
    ? SceneLayerFlags.off
    : SceneLayerFlags.parse(_fromBuildSpec);

// ───────────────────────── 時間帯 ─────────────────────────

enum DayPart { dawn, day, dusk, night }

/// 端末の今の時(0〜23)。`tree_scene.dart` は時刻を見ない決まり(試験 §6-1)なので、時計はここに置く。
/// **フラグ `daypart` が入っているときだけ呼ばれる**(既定の庭は時刻を見ない)。
int currentHour() => DateTime.now().hour;

/// 時(0〜23)→ 時間帯。朝 5〜8・昼 9〜15・夕 16〜18・夜 19〜4。
/// 日の出入りは土地・月で変わるが、これは見た目の目安(計算の季節・時刻とは別。設計 §4)。
DayPart dayPartOf(int hour) {
  final h = hour % 24;
  if (h >= 5 && h < 9) return DayPart.dawn;
  if (h >= 9 && h < 16) return DayPart.day;
  if (h >= 16 && h < 19) return DayPart.dusk;
  return DayPart.night;
}

/// 絵(と植えた物の切り抜き)に掛ける色(`BlendMode.modulate` = 各色に掛け算)。
/// 昼は null(掛けない = 今の絵のまま)。夜でも暗くしすぎない(鳥と植物が読めること)。
Color? sceneModulate(DayPart p) => switch (p) {
      DayPart.dawn => const Color(0xFFFFE8D6),
      DayPart.day => null,
      DayPart.dusk => const Color(0xFFFFC8A0),
      DayPart.night => const Color(0xFF7F8DBA),
    };

/// 鳥に重ねる色。**斑紋(フィールドマーク)を読めなくしない**よう、とても薄く。
/// 昼・朝は無し。夕と夜だけ、絵と同じ向きにわずかに寄せる。
Color? birdDaypartTint(DayPart p) => switch (p) {
      DayPart.dusk => const Color(0xFFFF9A50).withValues(alpha: 0.10),
      DayPart.night => const Color(0xFF3A4C8C).withValues(alpha: 0.14),
      _ => null,
    };

/// 足元の影の濃さの倍率。夜は薄く(暗い絵に黒い影は目立つ)。
double shadowStrength(DayPart p) => switch (p) {
      DayPart.night => 0.5,
      DayPart.dusk => 0.85,
      _ => 1.0,
    };

// ───────────────────────── 接地 ─────────────────────────

/// 枝・低木の上の鳥の、ごく薄い接地の影の色(平らな面の影 `kSceneShadow` = 35% より薄い 16%)。
const Color kPerchContactShadow = Color(0x29141A12);

/// 接地の影(枝の上用)の幅・高さ。鳥の絵の幅に対する比。平らな面の影(0.68 × 0.18)より小さく、
/// 足の真下に貼りつく。
const double kContactShadowW = 0.46;
const double kContactShadowH = 0.11;

// ───────────────────────── 視差 ─────────────────────────

/// 近さの段ごとの、ゆれの幅(論理px)。手前ほど大きい。奥(b3)は動かさない。
double swayAmplitude(String tier) => switch (tier) {
      'b1' => 2.0,
      'b2' => 1.0,
      _ => 0.0,
    };

/// ゆれの周期(秒)。ゆっくり(息づかい程度)。
const double kSwayPeriod = 16.0;

/// 時刻 [seconds] での、段 [tier] の鳥の横ゆれ(**物理px の整数**。ドットの格子を崩さない)。
int swayPhysicalPx(double seconds, String tier, double dpr) {
  final a = swayAmplitude(tier);
  if (a == 0) return 0;
  final v = math.sin(2 * math.pi * seconds / kSwayPeriod) * a * dpr;
  return v.round();
}

/// ゆれの時計。**動いてよい間だけ**刻み、**値が変わったときだけ**描き直しを頼む。
/// 刻みは毎秒10回まで(`MotionGate` の毎秒30回の約束の内側)。止めると何も残らない。
class SceneSway extends ChangeNotifier {
  SceneSway({this.dpr = 1});

  double dpr;
  static const Duration tick = Duration(milliseconds: 100);

  /// 試験用: 描き直しを頼んだ回数。
  static int debugRedraws = 0;

  Timer? _timer;
  double _t = 0;
  bool _on = false;
  bool _disposed = false;
  final Map<String, int> _last = {};

  bool get running => _timer != null;

  /// 動かす/止める。止めたら、ゆれは0に戻す(止まった絵は真ん中)。
  void setRunning(bool on) {
    if (_disposed || on == _on) return;
    _on = on;
    if (on) {
      _timer = Timer.periodic(tick, (_) => _onTick());
    } else {
      _timer?.cancel();
      _timer = null;
      if (_last.values.any((v) => v != 0)) {
        _last.clear();
        debugRedraws++;
        notifyListeners();
      }
    }
  }

  /// 段 [tier] の、いまの横ゆれ(物理px)。
  int offsetPx(String tier) => _on ? swayPhysicalPx(_t, tier, dpr) : 0;

  void _onTick() {
    if (_disposed) return;
    _t += tick.inMicroseconds / 1e6;
    var changed = false;
    for (final tier in const ['b1', 'b2']) {
      final v = swayPhysicalPx(_t, tier, dpr);
      if (_last[tier] != v) {
        _last[tier] = v;
        changed = true;
      }
    }
    if (changed) {
      debugRedraws++;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
