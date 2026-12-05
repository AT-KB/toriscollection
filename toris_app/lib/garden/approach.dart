/// 近づくと逃げる・じっとしていると寄ってくる — **決まりだけ**(企画部の案B、2026-12-03)。
///
/// 案: `docs/team/proposals/2026-12-03_近づくと逃げる_寄ってくる_案.md`(§2・§3・§4・§7・§9)。
/// **いまは試作**。動くのはデバッグの版(`.dev`)だけで、切り替えは `approach_proto.dart` の
/// [kApproachProto] の1か所。CEO が実機で触ってから、採るかどうかを決める。
///
/// 絵に触れる = 身じろぎ(気配)。絵に触れずに眺める = じっと座っている。
///  - つつきすぎると、臆病な鳥ほど1段奥へ下がる(はかなさ)。触らずにいれば、ふだんの段へ戻る。
///  - 触らずに眺めていると、ときどき1羽が**いつもより1段だけ**寄ってきて、こちらを向いて光る(奇跡)。
///
/// ## 約束(案 §2-2。試験 `approach_test.dart` が見る)
///  - **庭から帰らない。** いまの段は b1・b2・b3 のどれか。
///  - **記録に触らない。** ここは `Garden` を知らない(会った回数・会った日数・図鑑・
///    `ritualDoneFor`・保存の中身・保存のキーは、気配でも静けさでも変わりようがない)。
///  - 数字・メーター・残り時間・「逃げました」は出さない(ここは画面を持たない)。
///  - 逃げない設定を作らない(「動きを減らす」でも、ここの決まりは同じに動く。見え方だけ変わる)。
///  - **時間は「絵が見えていた時間」で数える**(見えていない間は何も起きない。D7)。
///    次に何かが起きる時刻は [ApproachModel.nextEventAt] で分かるので、待っている間は
///    その時刻に1回だけ起きればよい(毎フレームの時計を回さない)。
///  - 臆病さは `birds.json` の `wariness` と、会った回数からの慣れ(`pacing.dart` の `tameness`)
///    だけで決める。新しい指標は作らない。拍(動きのテンポ)は種に固定しない。
///
/// 乱数は外から渡す(種を固定すれば、同じ操作で同じことが起きる)。
library;

import 'dart:math';

import 'package:toris_core/toris_core.dart' as core show tameness;

// ── 数(案 §7)────────────────────────────────────────────────

/// つつきすぎの窓(秒)。同じ鳥をこの間に n 回目につついたかを数える。
const double kPokeWindowSeconds = 10;

/// 下がる確率 = min([kRetreatCap], [kRetreatPerPoke] × w' × (n − 1))。
const double kRetreatPerPoke = 0.6;

/// 下がる確率の上限(必ず逃げる、にしない)。
const double kRetreatCap = 0.9;

/// 1段戻るまでの静けさ = [kReturnBaseSeconds] + [kReturnPerWariness] × w' + (0〜[kReturnJitterSeconds])。
const double kReturnBaseSeconds = 6;
const double kReturnPerWariness = 20;
const double kReturnJitterSeconds = 3;

/// 寄る・光る前に要る静けさ(秒)。触った直後に寄ると「触ると寄る」と誤解される。
const double kQuietBeforeApproach = 6;

/// 寄る見込み(1秒あたり)= [kApproachBase] × (1 − [kApproachWarinessDamp] × w')。
const double kApproachBase = 0.04;
const double kApproachWarinessDamp = 0.8;

/// いつもより近い鳥が、そばにいる時間(秒)。60〜120。
const double kStayMinSeconds = 60;
const double kStayMaxSeconds = 120;

/// 光る長さ(秒)。
const double kGlowSeconds = 1.2;

/// なじみの鳥が光るのは、庭全体で、前の光から [kGlowGapSeconds] 秒あけてから。
const double kGlowGapSeconds = 20;

/// 下がったとき羽が出る見込み(4回に1回)。枚数は1〜[kFeatherMax]。
const double kFeatherChance = 0.25;
const int kFeatherMax = 2;

/// 羽が落ちて消えるまで(秒)。
const double kFeatherSeconds = 2.8;

/// 慣れきった鳥の臆病さは、もとの何割減か(0.5 = 半分)。0 にはしない(なじみでも野生の鳥)。
const double kTameWarinessCut = 0.5;

/// `wariness` が無い種(3種)。今のコード(`feeder_chain.dart` など)と同じ 0.5。
const double kDefaultWariness = 0.5;

// ── 純粋な関数 ───────────────────────────────────────────────

/// 臆病さ w' = `wariness` × (1 − 0.5 × 慣れ)。慣れ = `tameness`(会った回数 / 6、上限1)。
double effectiveWariness(num? wariness, int meets) {
  final w = (wariness?.toDouble() ?? kDefaultWariness).clamp(0.0, 1.0);
  return w * (1 - kTameWarinessCut * core.tameness(meets));
}

/// 10秒の窓の中で [n] 回目につついたとき、1段奥へ下がる確率。**1回目は0**(今の D5 のまま跳ぶだけ)。
double retreatChance(double wPrime, int n) =>
    n <= 1 ? 0.0 : min(kRetreatCap, kRetreatPerPoke * wPrime * (n - 1));

/// 1段戻るまでの静けさ(秒)。[jitter01] は 0〜1 のゆらぎ。
double returnSeconds(double wPrime, double jitter01) =>
    kReturnBaseSeconds +
    kReturnPerWariness * wPrime +
    kReturnJitterSeconds * jitter01.clamp(0.0, 1.0);

/// 寄る見込み(1秒あたり)。なじみの鳥(ふだんの段が手前)は、同じ見込みで「こちらを向いて光る」。
double approachRate(double wPrime) =>
    kApproachBase * (1 - kApproachWarinessDamp * wPrime);

/// いつもより近い鳥が、そばにいる時間(秒)。[u01] は 0〜1。
double stayAfterApproach(double u01) =>
    kStayMinSeconds + (kStayMaxSeconds - kStayMinSeconds) * u01.clamp(0.0, 1.0);

/// 段の番号(1 = 手前 b1、2 = 中 b2、3 = 奥 b3)。分からない名前は奥。
int tierIndex(String tier) => tier == 'b1' ? 1 : (tier == 'b2' ? 2 : 3);

/// 段の名前。
String tierName(int i) => i <= 1 ? 'b1' : (i == 2 ? 'b2' : 'b3');

// ── 起きたこと ────────────────────────────────────────────────

enum ApproachKind {
  /// つつきすぎて、1段奥へ下がった。
  retreat,

  /// 下がっていた鳥が、静けさで1段戻った。
  back,

  /// 触らずに眺めていたら、いつもより1段寄ってきた(着いたら、こちらを向いて光る)。
  comeCloser,

  /// いつもより近かった鳥が、ふだんの段へ戻った(時間が来た・絵に触れた)。
  settle,

  /// なじみの鳥(ふだんの段が手前)が、こちらを向いて光る。
  glow,
}

/// 起きたこと1つ。画面の側が見え方(跳ぶ・光る・羽)を決める。
class ApproachEvent {
  final ApproachKind kind;
  final String bird;

  /// 起きた時刻(絵が見えていた時間の秒)。
  final double at;

  /// [ApproachKind.retreat] のときだけ、出す羽の枚数(0〜2)。拾えない・数えない・残らない。
  final int feathers;

  const ApproachEvent(this.kind, this.bird, this.at, {this.feathers = 0});

  @override
  String toString() => 'ApproachEvent(${kind.name} $bird @${at.toStringAsFixed(2)}'
      '${feathers > 0 ? ' feathers=$feathers' : ''})';
}

/// 絵に触れた結果。
class Touched {
  /// つついた鳥が段を移ったか。移ったなら、横に跳ぶ代わりにその段へ跳ぶ。
  /// false なら今どおり(同じ段の別の場所へ跳ぶ。「動きを減らす」では向きを変える)。
  final bool pokedMoved;
  final List<ApproachEvent> events;
  const Touched(this.pokedMoved, this.events);

  /// 何も変わらない(止めている間・知らない鳥)。
  static const Touched none = Touched(false, []);
}

class _Bird {
  final String id;
  final int usual;
  final double w;
  int now;

  /// 窓の中でつついた時刻(見えていた時間)。
  final List<double> pokes = [];

  /// ふだんより奥にいるとき、次に1段戻る時刻(見えていた時間)。
  double? returnAt;

  /// いつもより近いとき、ふだんの段へ戻る時刻(見えていた時間)。
  double? stayUntil;

  _Bird(this.id, this.usual, this.w) : now = usual;
}

/// いまの段と静けさと10秒の窓(案 §2-1)。**画面も時計も持たない**。
///
/// 時刻は「絵が見えていた時間(秒)」だけで受け取る([advanceTo])。呼ぶ側(`ApproachController`)が
/// 見えている間だけ時間を進める。止めている間([paused]。耳を澄ましている・案内の途中)は何も起きず、
/// 触っても何も変わらない(乱数も引かない)。
class ApproachModel {
  ApproachModel(this._rng);

  final Random _rng;
  final Map<String, _Bird> _birds = {};
  List<_Bird> _sorted = const [];

  double _v = 0;
  double _lastTouch = 0;
  double _lastGlow = double.negativeInfinity;
  double? _nextApproach;
  double? _nextGlow;
  bool _paused = false;
  String? _signature;
  int _epoch = 0;

  /// 絵が見えていた時間(秒)。
  double get visibleSeconds => _v;

  /// 静けさ(最後に絵に触れてからの、見えていた時間)。[advanceTo] で進めた時刻まで。
  double get quiet => _v - _lastTouch;

  /// 最後に絵に触れた時刻(見えていた時間)。元に戻すと、その時刻になる。
  double get lastTouchAt => _lastTouch;

  /// 止めているか(耳を澄ましている・案内の途中)。
  bool get paused => _paused;

  /// 元に戻した回数。画面はこれが変わったら、全員をふだんの段へ**跳ばずにその場で**置く。
  int get epoch => _epoch;

  /// 知っている鳥(ID 順)。
  List<String> get birds => [for (final b in _sorted) b.id];

  /// いまの段(止めている間・知らない鳥は null — 呼ぶ側の段をそのまま使う)。
  String? tierOf(String id) {
    if (_paused) return null;
    final b = _birds[id];
    return b == null ? null : tierName(b.now);
  }

  /// ふだんの段。知らない鳥は null。
  String? usualOf(String id) {
    final b = _birds[id];
    return b == null ? null : tierName(b.usual);
  }

  /// その鳥の、窓の中のつついた回数(試験用)。
  int pokesOf(String id) => _birds[id]?.pokes.length ?? 0;

  /// いつもより近い鳥(いなければ null。同時に1羽まで)。
  String? get closerBird {
    for (final b in _sorted) {
      if (b.now < b.usual) return b.id;
    }
    return null;
  }

  /// 数えているもの(窓・戻る時刻・そばにいる時刻)が何も無いか(試験用。元に戻した直後は true)。
  bool get countersClear => _sorted.every((b) =>
      b.pokes.isEmpty && b.returnAt == null && b.stayUntil == null && b.now == b.usual);

  /// 来ている鳥と、ふだんの段・臆病さ w' を合わせる。**土地・顔ぶれ・段・臆病さのどれかが変わったら
  /// 元に戻す**(案 §2-2 の7「来ている鳥が変わった・土地を変えた」)。変わらなければ何もしない。戻したら true。
  bool sync(Map<String, String> usual, Map<String, double> wPrime,
      {String land = ''}) {
    final ids = usual.keys.toList()..sort();
    final sig = [
      'land:$land',
      for (final id in ids)
        '$id:${usual[id]}:${(wPrime[id] ?? kDefaultWariness).toStringAsFixed(6)}'
    ].join('|');
    if (sig == _signature) return false;
    _signature = sig;
    _birds
      ..clear()
      ..addAll({
        for (final id in ids)
          id: _Bird(id, tierIndex(usual[id]!), wPrime[id] ?? kDefaultWariness)
      });
    _sorted = [for (final id in ids) _birds[id]!];
    reset();
    return true;
  }

  /// **元に戻す**(案 §2-2 の7): 全員ふだんの段へ。数えていたもの(窓・静けさ・戻る時刻・
  /// そばにいる時間・光った時刻)は0。
  void reset() {
    for (final b in _sorted) {
      b.now = b.usual;
      b.pokes.clear();
      b.returnAt = null;
      b.stayUntil = null;
    }
    _lastTouch = _v;
    _lastGlow = double.negativeInfinity;
    _epoch++;
    _resample();
  }

  /// 止める / 続ける。止めている間は何も起きない。**止めたのを解いたら元に戻す**
  /// (耳を澄ますを終えた・案内が終わった)。
  void setPaused(bool p) {
    if (p == _paused) return;
    _paused = p;
    if (p) {
      _nextApproach = null;
      _nextGlow = null;
    } else {
      reset();
    }
  }

  /// 次に何かが起きる時刻(見えていた時間)。予定が無い・止めているなら null。
  double? get nextEventAt => _earliest()?.t;

  /// 1回の [advanceTo] で起こす出来事の上限(守り)。決まりが正しければ届かない
  /// (戻るは6秒・光るは20秒・そばにいるは60秒あき、寄るは同時に1羽まで)。届いたら
  /// 「同じ時刻に起き続ける」不具合なので、そこで止める(画面が固まる・電池を食う、を防ぐ)。
  static const int maxEventsPerAdvance = 200000;

  /// 見えていた時間を [v] まで進め、その間に起きることを時刻の順に起こす。
  List<ApproachEvent> advanceTo(double v) {
    final out = <ApproachEvent>[];
    if (v < _v) return out;
    if (_paused) {
      _v = v;
      return out;
    }
    while (true) {
      final e = _earliest();
      if (e == null || e.t > v) break;
      if (out.length >= maxEventsPerAdvance) {
        // 画面には出ない(試験・デバッグの版で落とすための文)。監査の決まりに合わせて英語で書く。
        assert(false, 'ApproachModel: events keep firing at the same instant (rule bug)');
        break;
      }
      _v = max(_v, e.t);
      e.fire(out);
    }
    _v = v;
    return out;
  }

  /// 絵に触れた(いまの時刻 = [visibleSeconds])。[poked] はつついた鳥(鳥のいないところなら null)。
  ///
  /// 1. 静けさは0から数え直す。
  /// 2. いつもより近い鳥は、確率 w' でふだんの段へ戻る。
  /// 3. つついた鳥: 10秒の窓の n 回目なら、確率 [retreatChance] で1段奥へ(奥の鳥は下がらない)。
  ///    下がったら窓は0。4回に1回、羽が1〜2枚。
  /// 4. 下がっている鳥の「戻る」は、静けさの数え直しに合わせて引き直す。
  Touched touch({String? poked}) {
    if (_paused || _sorted.isEmpty) return Touched.none;
    final events = <ApproachEvent>[];
    _lastTouch = _v;
    var pokedMoved = false;

    final c = _closer();
    if (c != null && _rng.nextDouble() < c.w) {
      c.now = c.usual;
      c.stayUntil = null;
      events.add(ApproachEvent(ApproachKind.settle, c.id, _v));
      if (c.id == poked) {
        pokedMoved = true;
        c.pokes.clear();
      }
    }

    final b = poked == null ? null : _birds[poked];
    if (b != null && !pokedMoved) {
      b.pokes
        ..removeWhere((t) => _v - t >= kPokeWindowSeconds)
        ..add(_v);
      final n = b.pokes.length;
      if (b.now < 3 && n >= 2 && _rng.nextDouble() < retreatChance(b.w, n)) {
        b.now += 1;
        b.pokes.clear();
        if (b.now >= b.usual) b.stayUntil = null;
        var feathers = 0;
        if (_rng.nextDouble() < kFeatherChance) {
          feathers = 1 + _rng.nextInt(kFeatherMax);
        }
        events.add(
            ApproachEvent(ApproachKind.retreat, b.id, _v, feathers: feathers));
        pokedMoved = true;
      }
    }

    for (final x in _sorted) {
      x.returnAt =
          x.now > x.usual ? _v + returnSeconds(x.w, _rng.nextDouble()) : null;
    }
    _resample();
    return Touched(pokedMoved, events);
  }

  // ── 中身 ──────────────────────────────────────────────────

  _Bird? _closer() {
    for (final b in _sorted) {
      if (b.now < b.usual) return b;
    }
    return null;
  }

  void _resample() {
    _resampleApproach();
    _resampleGlow();
  }

  /// 寄れる鳥: ふだんの段が中・奥で、いまふだんの段にいる。いつもより近い鳥がいれば誰も寄らない。
  List<_Bird> _approachers() {
    if (_paused || _closer() != null) return const [];
    return [for (final b in _sorted) if (b.usual >= 2 && b.now == b.usual) b];
  }

  /// 光れる鳥: ふだんの段が手前で、いま手前にいる。
  List<_Bird> _glowers() {
    if (_paused) return const [];
    return [for (final b in _sorted) if (b.usual == 1 && b.now == 1) b];
  }

  double _exp(double rate) => -log(1 - _rng.nextDouble()) / rate;

  void _resampleApproach() {
    final el = _approachers();
    final rate = el.fold<double>(0, (s, b) => s + approachRate(b.w));
    if (el.isEmpty || rate <= 0) {
      _nextApproach = null;
      return;
    }
    _nextApproach = max(_v, _lastTouch + kQuietBeforeApproach) + _exp(rate);
  }

  void _resampleGlow() {
    final el = _glowers();
    final rate = el.fold<double>(0, (s, b) => s + approachRate(b.w));
    if (el.isEmpty || rate <= 0) {
      _nextGlow = null;
      return;
    }
    final start = [_v, _lastTouch + kQuietBeforeApproach, _lastGlow + kGlowGapSeconds]
        .reduce(max);
    _nextGlow = start + _exp(rate);
  }

  /// 見込みに比例して1羽選ぶ。
  _Bird _pick(List<_Bird> el) {
    final rate = el.fold<double>(0, (s, b) => s + approachRate(b.w));
    var u = _rng.nextDouble() * rate;
    for (final b in el) {
      u -= approachRate(b.w);
      if (u < 0) return b;
    }
    return el.last;
  }

  /// いちばん早い予定(同じ時刻なら 戻る → そばを離れる → 寄る → 光る の順、同じ種類は ID 順)。
  ({double t, void Function(List<ApproachEvent>) fire})? _earliest() {
    if (_paused) return null;
    ({double t, void Function(List<ApproachEvent>) fire})? best;
    void consider(double? t, void Function(List<ApproachEvent>) fire) {
      if (t == null) return;
      if (best == null || t < best!.t) best = (t: t, fire: fire);
    }

    for (final b in _sorted) {
      consider(b.returnAt, (out) => _fireBack(b, out));
    }
    for (final b in _sorted) {
      consider(b.stayUntil, (out) => _fireSettle(b, out));
    }
    consider(_nextApproach, _fireApproach);
    consider(_nextGlow, _fireGlow);
    return best;
  }

  void _fireBack(_Bird b, List<ApproachEvent> out) {
    b.now -= 1;
    b.returnAt =
        b.now > b.usual ? _v + returnSeconds(b.w, _rng.nextDouble()) : null;
    out.add(ApproachEvent(ApproachKind.back, b.id, _v));
    _resample();
  }

  void _fireSettle(_Bird b, List<ApproachEvent> out) {
    b.now = b.usual;
    b.stayUntil = null;
    out.add(ApproachEvent(ApproachKind.settle, b.id, _v));
    _resample();
  }

  void _fireApproach(List<ApproachEvent> out) {
    final el = _approachers();
    if (el.isEmpty) {
      _nextApproach = null;
      return;
    }
    final b = _pick(el);
    b.now -= 1;
    b.stayUntil = _v + stayAfterApproach(_rng.nextDouble());
    // 着いたら光る。光った時刻は、なじみの鳥の「20秒に1回まで」に数える。
    _lastGlow = _v;
    out.add(ApproachEvent(ApproachKind.comeCloser, b.id, _v));
    _resample();
  }

  void _fireGlow(List<ApproachEvent> out) {
    final el = _glowers();
    if (el.isEmpty) {
      _nextGlow = null;
      return;
    }
    final b = _pick(el);
    _lastGlow = _v;
    out.add(ApproachEvent(ApproachKind.glow, b.id, _v));
    _resampleGlow();
  }
}
