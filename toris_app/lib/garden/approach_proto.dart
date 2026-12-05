/// 近づくと逃げる・じっとしていると寄ってくる(企画部の案B)の**試作の配線**。
///
/// 決まりそのものは `approach.dart`(純粋。乱数と時刻を外から受け取る)。ここは:
///  - [kApproachProto]: 試作を動かすかの**ただ1か所の判定**(デバッグの版だけ)。
///  - [ApproachSettings]: 試作の切り替え3つ(声・羽・耳を澄ますの始まり)。**保存しない**。
///  - [ApproachController]: 「絵が見えていた時間」を数え、次に何かが起きる時刻に**1回だけ**起きる
///    タイマーを持つ(毎フレームの時計は回さない。見えていない間はタイマーも無い)。
///  - [showApproachProtoSheet]: デバッグの版だけに出す、小さな切り替えの板。
///
/// 本番の版(release)では [kApproachProto] が const false なので、庭の画面はこれを1つも作らず、
/// 今と同じ動き(つつくと横に跳ぶだけ・耳を澄ますは全員奥から)になる。
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'approach.dart';
import 'scene_motion.dart' show MotionGate;

/// **試作を動かすかの、ただ1か所の判定**(PJ管理部長 2026-12-03「判定は1か所にまとめ」)。
///
/// デバッグの版(`flutter build apk --debug` = `.dev`)だけ true。本番の版(release・profile)では
/// const false で、試作のコードは使われない。庭の画面(`garden_page.dart`)はこれを見て、
/// 試作の部品を作るかどうかだけを決める。ほかの場所で判定しない。
const bool kApproachProto = kDebugMode;

/// 試作の切り替え(デバッグの版だけ)。**保存しない** — アプリを閉じれば既定に戻る。
class ApproachSettings extends ChangeNotifier {
  ApproachSettings();

  /// アプリの中で1つ(保存はしない)。
  static final ApproachSettings current = ApproachSettings();

  bool _voice = false;
  bool _feathers = true;
  bool _listenFromCurrent = true;

  /// 寄ってきた鳥が、着いたときに小さく一声鳴く。**既定は鳴かない**(案 §8 の2)。
  bool get voice => _voice;
  set voice(bool v) => _set(() => _voice = v, _voice != v);

  /// 下がったとき、ときどき羽が出る。**既定は出す**(案 §8 の3)。
  bool get feathers => _feathers;
  set feathers(bool v) => _set(() => _feathers = v, _feathers != v);

  /// 耳を澄ますを、いまの段から始める。**既定はいまの段から**。オフなら今どおり全員奥から(案 §8 の4)。
  bool get listenFromCurrent => _listenFromCurrent;
  set listenFromCurrent(bool v) =>
      _set(() => _listenFromCurrent = v, _listenFromCurrent != v);

  void _set(void Function() f, bool changed) {
    if (!changed) return;
    f();
    notifyListeners();
  }

  /// 既定に戻す(試験の後片づけ)。
  void restoreDefaults() {
    _voice = false;
    _feathers = true;
    _listenFromCurrent = true;
    notifyListeners();
  }
}

/// 試作の時計とタイマー。庭の画面([GardenPage])が持ち、情景([TreeScene])が触れたことと
/// 見えているかを知らせる。
///
///  - 時間は**絵が見えている間だけ**進む([setGate])。見えていない間は何も起きず、タイマーも無い(D7)。
///  - 待っている間は、次に何かが起きる時刻([ApproachModel.nextEventAt])に1回だけ起きる。
///  - 起きたこと([ApproachEvent])は溜めておき、情景が作り直すときに [takeEvents] で受け取る。
///  - **記録には触らない**(ここも `approach.dart` も `Garden` を知らない)。
class ApproachController extends ChangeNotifier {
  ApproachController({
    Random? random,
    double Function()? clock,
    ApproachSettings? settings,
    this.onArrive,
  })  : model = ApproachModel(random ?? Random()),
        settings = settings ?? ApproachSettings.current,
        _clock = clock ?? _stopwatch();

  /// 決まり(純粋)。
  final ApproachModel model;

  /// 試作の切り替え。
  final ApproachSettings settings;

  /// 鳥が寄ってきた(声を出すかは呼ぶ側が [settings] を見て決める)。
  void Function(String birdId)? onArrive;

  final double Function() _clock;

  static double Function() _stopwatch() {
    final sw = Stopwatch()..start();
    return () => sw.elapsedMicroseconds / 1e6;
  }

  bool _visible = false;
  bool _foreground = true;
  double _vBase = 0;
  double? _since;
  bool _listening = false;
  bool _tutorial = false;
  Timer? _timer;
  bool _disposed = false;
  final List<ApproachEvent> _events = [];

  /// 試験用: 知らせた回数(全部の合計)。見えていない間は増えない(D7)。
  @visibleForTesting
  static int debugNotifies = 0;

  /// 試験用: 次に起きるためのタイマーを持っているか。
  @visibleForTesting
  bool get debugHasTimer => _timer != null;

  /// 試験用: タイマーで起きた回数(全部の合計)。待っている間は、次に何か起きる時刻まで増えない。
  @visibleForTesting
  static int debugWakeups = 0;

  /// 絵が見えているか(情景が知らせたもの)。
  bool get visible => _visible;

  double get _vNow =>
      _visible ? _vBase + max(0.0, _clock() - _since!) : _vBase;

  /// 絵が見えていた時間(秒)。
  double get visibleSeconds => _vNow;

  /// 静けさ(最後に絵に触れてからの、見えていた時間。秒)。見えていない間は進まない。
  double get quiet => max(0.0, _vNow - model.lastTouchAt);

  /// いまの段。止めている間(耳を澄ましている・案内の途中)・知らない鳥は null(呼ぶ側の段を使う)。
  String? tierOf(String id) => model.tierOf(id);

  /// 元に戻した回数。変わったら、情景は全員を跳ばずにその場で置く。
  int get epoch => model.epoch;

  // ── 庭の画面から ────────────────────────────────────────────

  /// 土地・来ている鳥・ふだんの段・臆病さ w' を合わせる(庭の画面が作り直すたびに呼んでよい)。
  /// 土地・顔ぶれ・段が変わっていたら元に戻す。**ここでは知らせない**(呼ぶ側が作り直している最中)。
  void sync({
    String land = '',
    required Map<String, String> usual,
    required Map<String, double> wPrime,
  }) {
    if (_disposed) return;
    _catchUp();
    if (model.sync(usual, wPrime, land: land)) {
      _events.clear();
      _schedule();
    }
  }

  /// 耳を澄ましている間は止める。終わったら元に戻す(案 §2-2 の7・8)。
  void setListening(bool on) {
    _listening = on;
    _applyPause();
  }

  /// 案内(チュートリアル)の間は止める。終わったら元に戻す(案 §2-2 の8)。
  void setTutorial(bool on) {
    _tutorial = on;
    _applyPause();
  }

  void _applyPause() {
    if (_disposed) return;
    final p = _listening || _tutorial;
    if (p == model.paused) return;
    _catchUp();
    model.setPaused(p);
    _events.clear();
    _schedule();
  }

  /// 元に戻す(全員ふだんの段、数えていたものは0)。
  void reset() {
    if (_disposed) return;
    model.reset();
    _events.clear();
    _schedule();
    _notify();
  }

  // ── 情景から ────────────────────────────────────────────────

  /// 情景の動いてよい条件([MotionGate])。**見えている間だけ時間が進む。**
  /// アプリが裏から前面に戻ったら元に戻す(案 §2-2 の7)。
  void setGate(MotionGate g) {
    if (_disposed) return;
    final back = !_foreground && g.foreground;
    _foreground = g.foreground;
    _setVisible(g.visible);
    if (back) reset();
  }

  /// 情景が無くなった(見えていない)。
  void detachView() {
    if (_disposed) return;
    _setVisible(false);
  }

  /// 鳥をつついた。
  Touched poke(String birdId) => _touch(poked: birdId);

  /// 絵の、鳥のいないところに触れた。
  Touched touch() => _touch();

  /// 溜まっている起きたことを受け取る(受け取ったら空になる)。
  List<ApproachEvent> takeEvents() {
    if (_events.isEmpty) return const [];
    final out = List<ApproachEvent>.of(_events);
    _events.clear();
    return out;
  }

  // ── 中身 ──────────────────────────────────────────────────

  Touched _touch({String? poked}) {
    if (_disposed) return Touched.none;
    final caught = _catchUp();
    final r = model.touch(poked: poked);
    _deliver(r.events);
    _schedule();
    if (caught > 0 || r.events.isNotEmpty) _notify();
    return r;
  }

  void _setVisible(bool v) {
    if (v == _visible) return;
    if (v) {
      _visible = true;
      _since = _clock();
    } else {
      // 見えなくなるまでに来ていたぶんを先に起こし、そこで時間を止める。
      _catchUp();
      _vBase = _vNow;
      _visible = false;
      _since = null;
    }
    _schedule();
  }

  int _catchUp() {
    if (_disposed) return 0;
    final ev = model.advanceTo(_vNow);
    _deliver(ev);
    return ev.length;
  }

  void _deliver(List<ApproachEvent> ev) {
    if (ev.isEmpty) return;
    _events.addAll(ev);
    for (final e in ev) {
      if (e.kind == ApproachKind.comeCloser) onArrive?.call(e.bird);
    }
  }

  /// 次に起きる時刻に1回だけ起きるタイマー。見えていない・予定が無いなら持たない。
  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !_visible) return;
    final t = model.nextEventAt;
    if (t == null) return;
    final us = max(0, ((t - _vNow) * 1e6).ceil());
    _timer = Timer(Duration(microseconds: us), _onTimer);
  }

  void _onTimer() {
    _timer = null;
    if (_disposed) return;
    debugWakeups++;
    final n = _catchUp();
    _schedule();
    if (n > 0) _notify();
  }

  void _notify() {
    if (_disposed) return;
    debugNotifies++;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

/// 試作の切り替えの板(デバッグの版だけ。庭の見出しの右の小さなつまみから開く)。
/// **保存しない**(閉じても変えたものは残るが、アプリを閉じれば既定に戻る)。
Future<void> showApproachProtoSheet(
    BuildContext context, ApproachSettings settings) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => ListenableBuilder(
      listenable: settings,
      builder: (ctx, _) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(t('Prototype (debug build only)'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: kInk)),
          ),
          SwitchListTile(
            key: const ValueKey('approach_proto_voice'),
            title: Text(t('A bird that comes closer calls once, softly')),
            value: settings.voice,
            onChanged: (v) => settings.voice = v,
          ),
          SwitchListTile(
            key: const ValueKey('approach_proto_feathers'),
            title: Text(t('Feathers now and then')),
            value: settings.feathers,
            onChanged: (v) => settings.feathers = v,
          ),
          SwitchListTile(
            key: const ValueKey('approach_proto_listen'),
            title: Text(t('Listening starts from where each bird is now')),
            subtitle: Text(t('Off: everyone starts from the back, as before')),
            value: settings.listenFromCurrent,
            onChanged: (v) => settings.listenFromCurrent = v,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
                t('Not saved. Back to the defaults when the app closes.'),
                style: const TextStyle(fontSize: 12, color: kSub)),
          ),
        ],
      ),
    ),
  );
}
