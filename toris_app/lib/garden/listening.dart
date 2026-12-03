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

import '../radio/sleep_mode.dart' show RadioNative;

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
