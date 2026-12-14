/// 耳を澄ます(出会いの儀式)の、始まりと終わりの決まり(2026-12-03)。
///
/// ## なぜ切り出したか
/// 企画部の案 §11-1: 耳を澄ましている途中で端末の画面が消える(消灯30秒など)と、
/// アプリが前面から外れて儀式が止まり、**会えたかどうかに関係なく**その顔ぶれを
/// 「もう耳を澄ませた」(`Garden.ritualDoneFor`)にしていた。触らずに待つ人ほど会えず、
/// しかもやり直しても記録されない — 罰に近い(原則2)。
///
/// 決まりを画面(`garden_page.dart`)の中に書くと試験で見られないので、ここに出す
/// (開発部のルール「UI 関数の中に条件を見つけたら、関数に切り出す」)。
library;

import 'dart:async';

import '../radio/sleep_mode.dart' show RadioNative;
import 'popups.dart' show MetBird;
import 'tree_scene.dart' show SceneWatch;

/// 耳を澄ますのが止まったわけ。
enum RitualStop {
  /// 120秒まで聴いた(会えなかった鳥は飛んでいく)。
  timedOut,

  /// 「もういい」を押した。
  userStopped,

  /// アプリが前面から外れた(画面が消えた・ほかのアプリへ移った・通知を引き出した)。
  leftApp,
}

/// この止まり方で、いまの顔ぶれを「もう耳を澄ませた」(`Garden.ritualDoneFor`)にするか。
///
///  - 記録しない回([counts] が false。同じ顔ぶれに二度目)は、今どおり何も置かない。
///  - **誰にも会えないまま、アプリが前面から外れて止まった回は置かない。**
///    戻ってもう一度耳を澄ませば、その回は記録される。
///  - 会えた回・120秒まで聴いた回・「もういい」で止めた回は、今どおり置く
///    (同じ顔ぶれに繰り返して観察回数を水増しさせない決まりは残す)。
bool marksRitualDone({
  required bool counts,
  required RitualStop how,
  required bool metAny,
}) {
  if (!counts) return false;
  if (how == RitualStop.leftApp && !metAny) return false;
  return true;
}

/// 耳を澄ましている間だけ、画面を点けたままにする口。
///
/// [hold] は儀式の始まりで、[release] は**どの終わり方でも**呼ぶ(何度呼んでもよい)。
/// 中身は `RadioNative.keepScreenOn`(`RadioChannel.kt`)。依存パッケージは足していない。
/// ネイティブの口が無い環境(試験・iOS)でも落ちない。
class ScreenAwake {
  ScreenAwake({Future<void> Function(bool on)? keepScreenOn})
      : _keep = keepScreenOn ?? RadioNative.keepScreenOn;

  final Future<void> Function(bool on) _keep;
  bool _held = false;

  /// いま画面を点けたままにしているか。
  bool get held => _held;

  /// 耳を澄まし始めた。終わるまで画面を点けたままにする(最長120秒)。
  void hold() {
    if (_held) return;
    _held = true;
    _send(true);
  }

  /// 終わった。画面の点灯を端末の設定に戻す。
  void release() {
    if (!_held) return;
    _held = false;
    _send(false);
  }

  void _send(bool on) {
    try {
      // 結果は待たない(儀式の始まり・終わりを止めない)。失敗は捨てる。
      _keep(on).ignore();
    } catch (_) {
      // 口が無い環境では何もしない。
    }
  }
}

// ── 会えたを見せる時(2026-12-06)────────────────────────────────────
// 設計 §4(PJ管理部長 12/06): 耳を澄ましたときの「会えた」は、鳥が絵の上で手前の場所に
// 着いてから見せる。庭の鳥は隣から隣へ跳んで記録上の段に追いつくので、記録の上では手前に来ていても、
// 絵の上ではまだ奥の木にいることがある(奥の木から切り株まで8回・約5.6秒の例)。
// **記録(観察回数・図鑑・保存)は会えた瞬間に今どおり済ませる。** ここが決めるのは、会えた板
// (と、名前を聞く、のどれも)を出す時だけ。

/// 着くのを待つ上限。塞がれて着けないときも、これで見せる(PJ管理部長「最長 6 秒ほど」)。
/// 会えたと記録されるのは、手前の段に2歩(4〜6.5秒)いたあとなので、ふつうはもう着いている。
const Duration kMetRevealMaxWait = Duration(seconds: 6);

/// 会えた鳥を、見せる時まで並べておく(純粋。時計を持たない)。
///
/// 見せてよいのは: 着くのを待たなくてよい鳥(手前の場所に降りて止まった・動きを減らす・
/// 絵が見えていない・絵の上にいない)、または上限が来た鳥([markDue])。
class MetReveal {
  final List<MetBird> _waiting = [];
  final Set<String> _due = {};

  /// 待っている鳥(会えた順)。
  List<String> get waiting => [for (final m in _waiting) m.id];

  bool get isEmpty => _waiting.isEmpty;

  /// 会えた鳥を並べる(同じ鳥は1回だけ)。
  void add(MetBird m) {
    if (_waiting.any((w) => w.id == m.id)) return;
    _waiting.add(m);
  }

  /// [id] の待つ上限が来た。
  void markDue(String id) {
    if (_waiting.any((m) => m.id == id)) _due.add(id);
  }

  /// 見せてよい鳥を、会えた順に取り出す。[shouldWait] が true の鳥は、上限が来るまで残す。
  List<MetBird> take(bool Function(String id) shouldWait) {
    final out = <MetBird>[];
    _waiting.removeWhere((m) {
      if (_due.contains(m.id) || !shouldWait(m.id)) {
        out.add(m);
        _due.remove(m.id);
        return true;
      }
      return false;
    });
    return out;
  }

  /// 全部を取り出す(耳を澄ますのが終わったとき。待たずに見せる)。
  List<MetBird> takeAll() {
    final out = [..._waiting];
    _waiting.clear();
    _due.clear();
    return out;
  }
}

/// 会えた鳥を、絵の上で手前に着いてから [onReady] に渡す(上限 [maxWait])。
///
/// [watch] が変わるたび(鳥が降りた・動きを減らすになった・絵が見えなくなった)と、上限の時計で
/// 見直す。庭の画面(`garden_page.dart`)はこれを使い、渡された鳥を会えた板に出す。
class MetRevealer {
  MetRevealer(this.watch, this.onReady, {this.maxWait = kMetRevealMaxWait}) {
    watch.addListener(release);
  }

  final SceneWatch watch;
  final void Function(List<MetBird> ready) onReady;
  final Duration maxWait;
  final MetReveal _queue = MetReveal();
  final Map<String, Timer> _timers = {};
  bool _disposed = false;

  /// 試験用: 見せた時の様子を書き足す先。null なら書かない。
  /// `atFront` 手前の場所に降りて止まっていた / `immediate` 待たない場面だった(動きを減らす・
  /// 絵が見えていない・絵の上にいない)/ `due` 上限([maxWait])が来て見せた。
  static List<({String id, bool atFront, bool immediate, bool due})>? debugLog;

  /// 待っている鳥。
  List<String> get waiting => _queue.waiting;

  /// 会えた(記録は済んでいる)。着いていれば、すぐ [onReady]。
  void add(MetBird m) {
    if (_disposed) return;
    _queue.add(m);
    _timers.remove(m.id)?.cancel();
    _timers[m.id] = Timer(maxWait, () {
      _timers.remove(m.id);
      _queue.markDue(m.id);
      release();
    });
    release();
  }

  /// 見せてよい鳥がいれば [onReady] に渡す。
  void release() {
    if (_disposed) return;
    final ready = _queue.take(watch.shouldWait);
    if (ready.isEmpty) return;
    for (final m in ready) {
      // 上限の時計が鳴って見せるときは、時計はもう外れている。
      final t = _timers.remove(m.id);
      t?.cancel();
      debugLog?.add((
        id: m.id,
        atFront: watch.atFront.contains(m.id),
        immediate: !watch.animating || !watch.drawn.contains(m.id),
        due: t == null,
      ));
    }
    onReady(ready);
  }

  /// 全部を取り出す(耳を澄ますのが終わったとき)。時計は止める。
  List<MetBird> takeAll() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    return _queue.takeAll();
  }

  void dispose() {
    _disposed = true;
    takeAll();
    watch.removeListener(release);
  }
}
