/// 庭の動きと**電池の約束**(仕様 `2026-11-29_庭の見た目_仕様と受け入れ基準.md` §1-3・§1-4、
/// 受け入れ基準 D5〜D8)。
///
/// 1. 動くのは、**アプリが前面 / 庭のタブが選ばれている / 庭の絵が画面に1pxでも見えている**の
///    3つがそろったときだけ([MotionGate])。`main.dart` はタブを `IndexedStack` で持ち、
///    `GardenPage` は `wantKeepAlive` なので、**別のタブにいても庭は作られたまま**。
///    自動では止まらない前提で、ここで止める。
/// 2. 描き直しは**毎秒30回まで**([FrameBudget]・[SceneMotion.tick])。
/// 3. 「動きを減らす」(Android の「アニメーションを削除」= `MediaQuery.disableAnimations`)が
///    オンなら、動くものは無く、移るものはその場で行き先に置く。途中の形で凍らせない。
///
/// [MotionGate] と [FrameBudget] は**庭の絵の描き方に依らない**(庭の絵が変わっても同じものを使う。
/// 2026-12-02 CEO「1枚の絵+その上で動くドットの鳥」)。[SceneMotion] はいまの庭の、
/// 鳥・リス・タカが移る動き。
library;

import 'dart:async';
import 'dart:math' show pi, sin;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

/// 動いてよいか(§1-3 の3条件と「動きを減らす」)。
@immutable
class MotionGate {
  /// アプリが前面(`AppLifecycleState.resumed` か `inactive`。裏・隠れていれば false)。
  final bool foreground;

  /// 庭のタブが選ばれている(`TickerMode` が有効)。
  final bool tabVisible;

  /// 庭の絵が画面に1pxでも見えている(スクロールで外れていない)。
  final bool onScreen;

  /// 「動きを減らす」がオン。
  final bool reduceMotion;

  const MotionGate({
    this.foreground = true,
    this.tabVisible = true,
    this.onScreen = true,
    this.reduceMotion = false,
  });

  /// 見えている(3つがそろった)。
  bool get visible => foreground && tabVisible && onScreen;

  /// 動いてよい(見えていて、「動きを減らす」がオフ)。
  bool get animate => visible && !reduceMotion;

  MotionGate copyWith({
    bool? foreground,
    bool? tabVisible,
    bool? onScreen,
    bool? reduceMotion,
  }) =>
      MotionGate(
        foreground: foreground ?? this.foreground,
        tabVisible: tabVisible ?? this.tabVisible,
        onScreen: onScreen ?? this.onScreen,
        reduceMotion: reduceMotion ?? this.reduceMotion,
      );

  @override
  bool operator ==(Object other) =>
      other is MotionGate &&
      other.foreground == foreground &&
      other.tabVisible == tabVisible &&
      other.onScreen == onScreen &&
      other.reduceMotion == reduceMotion;

  @override
  int get hashCode => Object.hash(foreground, tabVisible, onScreen, reduceMotion);

  @override
  String toString() =>
      'MotionGate(fg: $foreground, tab: $tabVisible, screen: $onScreen, reduce: $reduceMotion)';
}

/// 描き直しの上限。**毎秒 [maxPerSecond] 回まで**(D8。既定 30)。
/// 時刻(秒)を渡して、描き直してよいかを聞く。よければ記録して true。
class FrameBudget {
  final int maxPerSecond;
  double? _last;
  FrameBudget({this.maxPerSecond = 30});

  /// 次に描き直してよいまでの間(秒)。
  double get minInterval => 1.0 / maxPerSecond;

  bool take(double seconds) {
    final last = _last;
    if (last != null && seconds - last < minInterval - 1e-9) return false;
    _last = seconds;
    return true;
  }
}

class _Move {
  final Offset from;
  final Offset to;
  final double t0;

  /// 途中で上へふくらませる高さ(弧。単位は位置と同じ)。
  final double arc;

  /// この移動にかける秒数。
  final double seconds;
  const _Move(this.from, this.to, this.t0, this.arc, this.seconds);
}

/// いまの2Dの庭の、物(鳥・リス・タカ)の移動。
///
/// 前は `AnimatedPositioned` で動かしていた。それは画面の速さ(毎秒60回)で描き直すうえ、
/// 見えていないタブでも動きの時計が残る。ここでは:
///  - 移る間だけ、**毎秒30回まで**刻む([tick])。止まっている間は何もしない。
///  - 位置は [place] の `snap` の倍数にそろえる(鳥はドットの格子のまま動く)。
///  - [gate] が「動いてよい」でなければ、移る物はその場で行き先に置き、**描き直しを頼まない**。
class SceneMotion extends ChangeNotifier {
  SceneMotion({this.duration = const Duration(milliseconds: 700)});

  /// 1回の移動にかける時間(前の `AnimatedPositioned` と同じ 700ms)。
  final Duration duration;

  /// 刻みの間隔。**毎秒30回まで**(D8)。
  static const Duration tick = Duration(microseconds: 33334);

  /// 試験用: 描き直しを頼んだ回数(全部の庭の合計)。
  static int debugRedraws = 0;

  /// 移り終えた物の名前を知らせる(刻みの中から呼ぶ)。庭の鳥は、ここで次の隣へ跳ぶ
  /// (設計 §4「隣の場所へだけ移る」。段が変わると隣から隣へ何回か跳ぶ)。
  /// ここで [place] を呼べば、同じ刻みから次の移動が始まる。
  /// 「動いてよい」でなくなって、その場で行き先に置いたときは呼ばない(呼ぶ側が片づける)。
  void Function(String key)? onArrive;

  final Map<String, Offset> _shown = {};
  final Map<String, Offset> _target = {};
  final Map<String, double> _snap = {};
  final Map<String, _Move> _moves = {};
  Timer? _timer;
  double _t = 0;
  bool _disposed = false;

  /// 見えていない間に動きを片づけたので、見えたら1回描き直す必要がある。
  bool _stale = false;

  MotionGate _gate = const MotionGate();
  MotionGate get gate => _gate;

  /// 条件を変える。**ここでは描き直しを頼まない**(呼ぶ側の作り直しの途中かもしれないので)。
  /// 戻り値が true なら、呼ぶ側が1回作り直す(見えていない間に片づけた動きを見せるため)。
  bool updateGate(MotionGate g) {
    if (g == _gate) return false;
    _gate = g;
    if (!g.animate && _moves.isNotEmpty) {
      _finishAll();
      if (!g.visible) _stale = true;
    }
    _reschedule();
    if (g.visible && _stale) {
      _stale = false;
      return true;
    }
    return false;
  }

  /// 移っている途中か。
  bool get moving => _moves.isNotEmpty;

  /// [key] が移っている途中か。
  bool isMoving(String key) => _moves.containsKey(key);

  /// [key] の移動がどこまで進んだか(0〜1。止まっていれば 1)。
  /// 庭の鳥は、半分を過ぎたら行き先のドットの大きさにする(設計 §4)。
  double progress(String key) {
    final m = _moves[key];
    if (m == null) return 1;
    return m.seconds <= 0 ? 1 : ((_t - m.t0) / m.seconds).clamp(0.0, 1.0);
  }

  /// [key] の物の行き先を [target] にする。前と違えば、動いてよい間は [duration] かけて
  /// 移る(初めての物はその場に置く)。動けない間はその場で行き先に置く。いまの位置を返す。
  /// 位置は [snap] の倍数にそろえる(ドット単位なら 1)。
  /// [arc] は途中で上へふくらませる高さ(少し弧を描いて跳ぶ。0 ならまっすぐ)。
  /// [instant] なら動かさずにその場で置く(画面の幅が変わって、全部の位置が変わったとき)。
  /// [over] はこの移動だけの時間(無ければ [duration])、[delay] は動き出すまでの間(飛んでくる鳥をずらす)。
  Offset place(String key, Offset target,
      {double snap = 1,
      double arc = 0,
      bool instant = false,
      Duration? over,
      Duration delay = Duration.zero}) {
    _snap[key] = snap;
    final old = _target[key];
    if (old == target && _shown.containsKey(key)) return _shown[key]!;
    _target[key] = target;
    final now = _shown[key];
    if (now == null || instant || !_gate.animate) {
      _moves.remove(key);
      _shown[key] = target;
      if (!_gate.visible) _stale = true;
      return target;
    }
    _moves[key] = _Move(now, target, _t + delay.inMicroseconds / 1e6, arc,
        (over ?? duration).inMicroseconds / 1e6);
    _reschedule();
    return now;
  }

  /// 行き先(まだ置いていない物は null)。
  Offset? target(String key) => _target[key];

  /// いまの位置(まだ置いていない物は null)。
  Offset? shown(String key) => _shown[key];

  /// [keys] に無い物を忘れる(庭から帰った鳥)。
  void forgetExcept(Set<String> keys) {
    for (final k in [..._shown.keys]) {
      if (!keys.contains(k)) {
        _shown.remove(k);
        _target.remove(k);
        _snap.remove(k);
        _moves.remove(k);
      }
    }
    _reschedule();
  }

  void _finishAll() {
    for (final e in _moves.entries) {
      _shown[e.key] = e.value.to;
    }
    _moves.clear();
  }

  void _reschedule() {
    final want = !_disposed && _gate.animate && _moves.isNotEmpty;
    if (want && _timer == null) {
      _timer = Timer.periodic(tick, (_) => _onTick());
    } else if (!want && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  static double _ease(double p) {
    final q = 1 - p;
    return 1 - q * q * q; // easeOutCubic(前の AnimatedPositioned と同じ)
  }

  void _onTick() {
    if (_disposed) return;
    _t += tick.inMicroseconds / 1e6;
    var changed = false;
    final arrived = <String>[];
    for (final key in [..._moves.keys]) {
      final m = _moves[key]!;
      final p = m.seconds <= 0 ? 1.0 : ((_t - m.t0) / m.seconds).clamp(0.0, 1.0);
      final k = _ease(p);
      final s = _snap[key] ?? 1;
      double q(double v) => (v / s).roundToDouble() * s;
      final next = p >= 1
          ? m.to
          : Offset(q(m.from.dx + (m.to.dx - m.from.dx) * k),
              q(m.from.dy + (m.to.dy - m.from.dy) * k - sin(pi * p) * m.arc));
      if (next != _shown[key]) {
        _shown[key] = next;
        changed = true;
      }
      if (p >= 1) {
        _moves.remove(key);
        arrived.add(key);
        // 降りた画は1回描く(足元の影・行き先のドットの大きさ。位置が前の刻みと同じでも)。
        changed = true;
      }
    }
    for (final key in arrived) {
      onArrive?.call(key);
    }
    _reschedule();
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
