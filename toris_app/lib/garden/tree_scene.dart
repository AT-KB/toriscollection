/// 庭の情景 — **先に描いた1枚の絵**と、その上の**ちびドットの鳥**
/// (設計 `2026-12-02_庭の絵をアプリに入れる_設計.md`。CEO 12/02「理解した 続けて 実装ベースで」)。
///
/// - 絵は土地ごとに1枚(京都 = 里山、シャーロット = 裏庭。`garden_scene.dart`)。
///   **朝昼夜・季節で変えない。** 画面の幅いっぱい(左右の余白なし・角丸なし)、高さは幅 × h / w。
///   タブレットでは幅を 560 論理px までにして真ん中に置く。読み込み中は絵の平均色で埋める。
/// - 植えたものは、**同じ描き方で描いた切り抜き**を絵の植える場所①〜④に重ねる(CEO 2026-12-13
///   「植える植物わどこだ」→「いいね続けて」。`planted_scene.dart`)。遠いものから、鳥・リス・タカより下。
///   絵文字は今までどおり情景に置かない(1枚の絵に絵文字を置くと、そこだけ浮く。設計 §3)。
///   下の「植えたもの」の一覧には今までどおり出る。植えた物が消えたら(嵐・取り除く)切り抜きも消え、
///   その上にいた鳥は隣の空いた場所へ跳ぶ([PerchHops.rebase])。
/// - 鳥は一覧の場所(足の点)に、くっきり置く([placeBirds])。近さの3段(b1 手前・b2 中・b3 奥)は
///   `depthOf` と儀式の `branch` のまま。1ドット = max(1, round(`dot` × 情景の物理px幅 / `w`))
///   物理px。位置も物理pxにそろえる([PixelSnap])。**近さで大きさが変わる**(設計 §4)。
/// - 空気の色: b3 は絵の霞の色に10%、b2 は5%、b1 は0%寄せる。**半透明にしない**(B10)。
/// - 影: 平らな面(`surface`)の上の鳥だけ、足元にぼかした暗い楕円。枝の上は描かない。
/// - 描く順は遠い鳥(`d` が大きい)から。
///
/// **鳥は場所を移って近づいてくる。** つつくと同じ段の**隣の**空いた場所へ跳ぶ
/// (CEO「ぴょんぴょん飛ぶのはいい感じ」)。**1羽が動いても、ほかは動かない。**
/// **見える形で移るときは、1回の跳びは必ず隣の場所へ**(庭の中で2.2m 以内。CEO 12/06「大きな移動は
/// 極力控えたい、リアリティ観点で。隣の点とかだけにするといいね」)。段が変わると、記録上の段はすぐ変わり、
/// 絵の上の鳥が隣から隣へ何回か跳んで追いつく([PerchHops])。新しく来る鳥・帰る鳥はその場に現れる・消える。
///
/// **リスとタカは `feeder_chain` が「いる」と言うときだけ**、絵の `anchors` の場所に出す
/// (シャーロット。鳥と同じちびドット `assets/sprites/animals/`)。驚かせている間は鳥のいる木に寄る。
///
/// ## 電池の約束(仕様 §1-3・§1-4・D5〜D8)
/// 鳥・リス・タカが移る動きは [SceneMotion] が刻む(**毎秒30回まで**、700ms、少し弧を描く)。
/// 動くのは **アプリが前面・庭のタブが選ばれている・庭の絵が画面に見えている** 間だけ。
/// 見えていない間・「動きを減らす」のときは、移る物をその場で行き先に置く(描き直しを頼まない)。
/// 「動きを減らす」のときにつつくと、跳ねずに**その場で向きだけ変える**(D5)。
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueNotifier, mapEquals, setEquals;
import 'package:flutter/material.dart';

import '../ui/bird_mark.dart';
import 'chibi.dart';
import 'decor.dart';
import 'seeds.dart' show kDecorBirdBath;
import 'garden_scene.dart';
import 'scene_layers.dart';
import 'scene_life.dart';
import 'plant_forms.dart' show PlantStage;
import 'plant_season.dart' show SeasonState;
import 'plant_season_overlay.dart';
import 'scene_motion.dart';
import 'scene_window.dart';

/// 来ている鳥。
class PerchedBird {
  final String id;
  final String english;

  /// 近さ。b1 が手前。会った回数で決まる(現行の _obs_to_depth)。
  final String depth;

  /// ちびドットのパス(`assets/sprites/chibi/{id}.png`)。無ければ `BirdMark` で代用。
  final String? chibi;

  /// ちびドットの大きさ(ドット)。無ければ小さい鳥の枠(18×16)。
  final ChibiSize? dots;

  /// 種データ(絵が無いとき、その鳥の色で代役を描くのに使う)。
  final Map<String, dynamic>? data;

  /// その鳥が食べる植物。植えてあれば、その植物の上の場所を先に選ぶ(見た目だけ)。
  /// 無ければ [data] の `eats_plants`([eatsPlantsOf])。
  final Set<String>? likes;

  /// その鳥が食べる虫が、いま付いている植えた物(食物網)。[likes] の次に選ぶ。
  final Set<String> visits;

  /// 「なぜ来たか」の一文が言う植物。いちばん先に選ぶ。
  final String? why;

  /// 常連さんのなかよし段(0〜5。台帳の値。見た目のそぶりの落ち着きにだけ使う。issue #83)。
  final int bondTier;
  const PerchedBird(
      {required this.id,
      required this.english,
      required this.depth,
      this.data,
      this.chibi,
      this.dots,
      this.likes,
      this.visits = const {},
      this.why,
      this.bondTier = 0});
}

/// 来た鳥が庭の外から飛んでくる時間と、何羽もいるときのずらし(CEO 2026-12-30)。
const Duration kFlyInTime = Duration(milliseconds: 1500);
const Duration kFlyInStagger = Duration(milliseconds: 450);

/// 植えた物がふわっと現れる時間。
const Duration kSproutTime = Duration(milliseconds: 1100);

/// 影の色(#141A12 の35%)。
const Color kSceneShadow = Color(0x59141A12);


/// 庭の絵の上で、鳥がいまどこにいるか(外から読む口。[TreeScene] が書く)。
///
/// 耳を澄まして「会えた」を、**鳥が絵の上で手前の場所に着いてから**見せるのに使う
/// (設計 §4、2026-12-06。記録は会えた瞬間に今どおり済ませ、見せる時だけを合わせる)。
/// 変わったら知らせる。画面を作っている途中には知らせず、その直後に1回だけ。
class SceneWatch extends ChangeNotifier {
  bool _animating = false;
  Set<String> _drawn = const {};
  Set<String> _atFront = const {};
  bool _scheduled = false;
  bool _disposed = false;

  /// 鳥を跳ばせて見せているか(絵が見えていて、「動きを減らす」がオフ)。false のときは、
  /// 鳥は跳ばずにその場で行き先に置かれる(着くのを待つ意味が無い)。
  bool get animating => _animating;

  /// 絵の上にいる鳥。
  Set<String> get drawn => _drawn;

  /// 手前の段(b1)の場所に降りて止まっている鳥(跳んでいる途中は含まない)。
  Set<String> get atFront => _atFront;

  /// [id] が絵の上で手前に着くのを待つか。跳ばせて見せていて、その鳥が絵の上にいて、
  /// まだ手前の場所に降りていないときだけ待つ。
  bool shouldWait(String id) =>
      _animating && _drawn.contains(id) && !_atFront.contains(id);

  /// [TreeScene] が書く。
  void update(
      {required bool animating,
      required Set<String> drawn,
      required Set<String> atFront}) {
    if (_disposed) return;
    if (animating == _animating &&
        setEquals(drawn, _drawn) &&
        setEquals(atFront, _atFront)) {
      return;
    }
    _animating = animating;
    _drawn = Set.unmodifiable(drawn);
    _atFront = Set.unmodifiable(atFront);
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class TreeScene extends StatefulWidget {
  final List<PerchedBird> birds;

  /// 土地の絵と場所の一覧(植えた物を重ねた絵なら [plantedScene] の結果)。
  /// null(読み込み中・まだ無い)なら、絵の無い箱だけ。
  final GardenSceneData? scene;

  /// 餌台に来ている動物が居るか(リスを描く)。`feeder_chain` の結果そのもの。
  final bool hasSquirrel;

  /// 猛禽が居るか(タカを描く)。`feeder_chain` の結果そのもの。
  final bool hasRaptor;

  /// その土地でいちばん大きい鳥の枠(置き場所の先読みに使う。[landBound])。
  final ChibiSize bound;

  /// 鳥がいまどこにいるかを書く先([SceneWatch])。無ければ書かない。
  final SceneWatch? watch;

  /// いま驚かされているか。'squirrel' / 'hawk' / null。
  ///
  /// CEO 2026-08-18「リスや鷹が木に近づいて、鳥が逃げていくアクション」。
  /// **鳥が下がるのは儀式側の仕事**(`Ritual._hop`)で、ここは
  /// 「近づいてくる絵」だけを受け持つ。両方をここでやると、絵と記録が
  /// ずれる(絵では逃げているのに数字は近づいたまま、になりうる)。
  final String? scare;

  /// 軽い層の試作(`scene_layers.dart`)。既定は開発用フラグ(すべてオフ)。
  final SceneLayerFlags layers;

  /// 時間帯の色味に使う「いまの時(小数)」(試験用。null なら端末の時計。`scene_layers.dart` が読む)。
  /// **絵の選び方は時刻を見ない**(§6-1 の試験)。時刻に触れるのは色味の層だけ。
  final double Function()? hourClock;

  /// 鳥のそぶり(呼吸・つつく・羽づくろい・見まわす・歌う・飛び立つ)を出すか(`scene_life.dart`)。
  /// 既定は出す。動くのは [MotionGate] が「動いてよい」ときだけ。
  final bool life;

  /// いま声が鳴っていて、近くにいる鳥(「そっと見守る」のあいだ)。**鳴いている鳥だけ**、
  /// 声に合わせて体をはずませる(同時に鳴くとき、動きもそろう)。
  final Set<String> singing;

  /// 寄り添い(issue #101)が**実際に起きた**とき(2羽が応えた時点)。種ID(a < b)。庭が日付つきで記録する。
  final void Function(String a, String b)? onCompanion;

  /// 相方(issue #122)が常連さんのそばで**並んで休んだ**とき(頭を寄せはじめた時点)。常連さんの種ID。
  /// 庭が日付つきで記録する。相方は来訪者ではない(登録・命名・台帳には何も渡さない)。
  final void Function(String id)? onTwin;

  /// 植えた物ごとの成長の段階(案A「窓辺ドット庭園」だけが読む。無い植物は育った扱い。`plant_forms.dart`)。
  final Map<String, PlantStage> plantStages;

  /// 植えた物ごとの季節の姿(issue #71。既定オフ。空なら今までと同じ。案A・案Bの両方が読む)。
  final Map<String, SeasonState> plantSeasons;

  /// 迎えた庭のかざり(見た目だけ。issue #67)。
  final Set<String> decor;

  /// 用のある植えた物がある鳥を、近さの段より先にその植物へ寄せる([plantTierOf]。CEO 2026-12-30
  /// 「ちゃんと木を植えたから来た感じにしたい」)。「そっと見守る」のあいだは庭が false を渡す。
  final bool gather;

  /// 来た鳥が庭の外から飛んできて、植えた物がふわっと現れる(CEO 2026-12-30)。
  /// 見えていない・「動きを減らす」のときは、今までどおりその場に出す。
  final bool entrances;

  const TreeScene({
    super.key,
    required this.birds,
    this.scene,
    this.scare,
    this.hasSquirrel = false,
    this.hasRaptor = false,
    this.bound = kChibiFallback,
    this.watch,
    this.layers = SceneLayerFlags.dev,
    this.hourClock,
    this.life = true,
    this.singing = const {},
    this.onCompanion,
    this.onTwin,
    this.plantStages = const {},
    this.plantSeasons = const {},
    this.decor = const {},
    this.gather = false,
    this.entrances = false,
  });

  /// 試験用: 画面が始めた跳び(鳥ID・前の場所・後の場所)を書き足す先。null なら書かない。
  /// 「見える跳びはどれも隣へ」を、画面の上で確かめるため(設計 §4)。
  @visibleForTesting
  static List<({String id, int from, int to})>? debugHops;

  /// 試験用: 場所を選ぶゆらぎの乱数(null なら毎回ちがう)。見本の絵を同じに描き直すため。
  @visibleForTesting
  static Random? debugRandom;

  @override
  State<TreeScene> createState() => _TreeSceneState();
}

class _TreeSceneState extends State<TreeScene> with WidgetsBindingObserver {
  /// 鳥ごとの、場所を選ぶゆらぎ(0〜1)。つつくと引き直す。
  final Map<String, double> _pos = {};

  /// 鳥の行き先と、絵の上でいま居る場所(跳んでいる間は前と後)。**動いた鳥だけ選び直す**。
  /// 土地(絵)が変わったら作り直す。
  PerchHops? _hops;

  /// つつかれて、隣の場所へ跳ぶ鳥。
  final Set<String> _reroll = {};

  /// リス・タカがいまいる anchor の名前と、移る前の anchor。
  final Map<String, String> _animalAt = {};
  final Map<String, String> _animalFrom = {};

  /// 「動きを減らす」のときに、つついて向きを変えた鳥(左右を反転して描く)。
  final Map<String, bool> _flip = {};
  final Random _rng = TreeScene.debugRandom ?? Random();

  /// 鳥・リス・タカの移動(毎秒30回まで。見えていない間は動かさない)。
  final SceneMotion _motion = SceneMotion();

  /// ふわっと現れるのを待っている植えた物(庭の絵が見えたら始める)。
  final Set<String> _sprouts = {};

  /// 前に描いたときの縮尺(幅が変わったら、動かさずに置き直す)。
  double? _lastScale;

  /// 視差の横ずれ(論理px)。値が変わったときだけ、層が描き直される。
  final ValueNotifier<double> _par = ValueNotifier<double>(0);
  Timer? _parTimer;
  final Stopwatch _parClock = Stopwatch();

  /// 鳥のそぶり(`scene_life.dart`)。時計は [MotionGate] が「動いてよい」ときだけ回す。
  final _LifeNotifier _life = _LifeNotifier();
  Timer? _lifeTimer;
  /// そぶりの時計(秒)。刻みごとに 0.125 足す(試験で時間を進められる)。
  double _lifeT = 0;
  Map<String, LifePose> _poses = const {};

  /// 驚いて飛び立った鳥の、飛び立った時刻(_lifeT の秒)。戻ったら外す。
  final Map<String, double> _flushAt = {};

  /// 近くにいる別種の常連さん2羽の組(描くたびに更新。`companionPairs`)。
  List<(String, String)> _nearPairs = const [];

  /// いま起きている寄り添い(始まった時刻・組・先に鳴くほう・記録したか)。
  ({double start, (String, String) pair, bool first, bool noted})? _companion;

  /// この枠はもう考えた(1枠1回)。
  int _companionSlotDone = -1;

  /// 相方が並べる常連さん(段3以上・止まっている・横に空きがある)と、相方が来る側(-1 左・1 右)。描くたびに更新。
  Map<String, int> _twinSpots = const {};

  /// いま起きている相方の場面(始まった時刻・常連さん・側・記録したか)。
  ({double start, String id, int side, bool noted})? _twin;

  /// 相方を描くための、いまの形(変わったときだけ描き直す)。
  ({String id, int side, LifePose twin, int gap})? _twinView;

  /// 相方の枠はもう考えた(1枠1回)・開いている間に起きた回数。
  int _twinSlotDone = -1;
  int _twinCount = 0;

  /// 試験用: そぶりで描き直した回数。
  static int debugLifeRedraws = 0;

  /// 庭の絵が入っているスクロール(画面から外れたら止めるため)。
  ScrollPosition? _scroll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 跳び終えたら、行き先に着くまで次の隣へ(同じ刻みから)。
    _motion.onArrive = _arrived;
    _motion.updateGate(_motion.gate.copyWith(
        foreground: isForeground(WidgetsBinding.instance.lifecycleState)));
  }

  /// 「アプリが前面」か。`inactive`(通知を引き下ろしている等)は、まだ画面に見えているので前面。
  static bool isForeground(AppLifecycleState? s) =>
      s == null ||
      s == AppLifecycleState.resumed ||
      s == AppLifecycleState.inactive;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _setGate(_motion.gate.copyWith(foreground: isForeground(state)));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pos = Scrollable.maybeOf(context)?.position;
    if (!identical(pos, _scroll)) {
      _scroll?.removeListener(_checkOnScreen);
      _scroll = pos;
      _scroll?.addListener(_checkOnScreen);
    }
    // タブ(TickerMode)と「動きを減らす」。このあと作り直されるので、ここで setState は要らない。
    _motion.updateGate(_motion.gate.copyWith(
      tabVisible: TickerMode.valuesOf(context).enabled,
      reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
    ));
    _syncParallax();
    _syncLife();
    _precache();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnScreen());
  }

  @override
  void didUpdateWidget(TreeScene old) {
    super.didUpdateWidget(old);
    // 驚かされた(リス・タカ)。いる鳥は飛び立ち、数秒で戻る(罰ではない。記録は何も変わらない)。
    if (old.scare == null && widget.scare != null && _lifeTimer != null) {
      final t = _lifeT;
      for (final b in widget.birds) {
        _flushAt[b.id] = t;
      }
    }
    _syncLife();
    final was = old.scene, now = widget.scene;
    if (was?.name == now?.name) return;
    final hops = _hops;
    if (was != null && now != null && was.base == now.base && hops != null) {
      // 同じ土地で、植えた物が変わった(植えた・取り除いた・嵐で倒れた。CEO 2026-12-13)。
      // 残った場所の鳥はそのまま。消えた場所にいた鳥は、隣の空いた場所へ跳ぶ([PerchHops.rebase])。
      _hops = hops.rebase(now);
      if (widget.entrances) {
        final before = {for (final p in was.plants) p.kind};
        for (final p in now.plants) {
          if (!before.contains(p.kind)) _sprouts.add(p.kind);
        }
        _startSprouts();
      }
    } else {
      // 土地が変わった。前の絵の場所は使わない(鳥は新しい絵にその場で現れる)。
      _hops = null;
      _animalAt.clear();
      _animalFrom.clear();
    }
    _precache();
    _publish();
  }

  /// 植えたばかりの物を、見えているときにふわっと出しはじめる。「動きを減らす」ならすぐ出す。
  /// 庭の絵が画面の外なら、見えるまで待つ([_setGate] がまた呼ぶ)。
  void _startSprouts() {
    if (_sprouts.isEmpty) return;
    final g = _motion.gate;
    if (!g.animate && !g.reduceMotion) return;
    for (final k in _sprouts) {
      _motion.place('plant:$k', Offset.zero, instant: true);
      _motion.place('plant:$k', const Offset(100, 0), over: kSproutTime);
    }
    _sprouts.clear();
  }

  /// 最初に出るときに白く抜けないよう、絵(と植えた物の切り抜き)を先に読み始める(設計 §3)。
  void _precache() {
    final s = widget.scene;
    if (s == null) return;
    precacheImage(AssetImage(s.imageAsset), context).catchError((_) {});
    for (final p in s.plants) {
      // 切り抜きが読めなくても、その植物が絵に出ないだけ(知らせない。落ちない)。
      precacheImage(AssetImage(p.assetFor(widget.plantSeasons[p.kind]?.name)), context,
              onError: (_, _) {})
          .catchError((_) {});
    }
  }

  /// 視差の刻み。[MotionGate] が「動いてよい」のときだけ、毎秒30回まで。
  /// 値は 0.5px 刻みなので、実際に描き直されるのは1秒に数回。
  void _syncParallax() {
    final want = widget.layers.parallax && _motion.gate.animate;
    if (want && _parTimer == null) {
      _parClock.start();
      _parTimer = Timer.periodic(SceneMotion.tick, (_) {
        _par.value = parallaxOffset(_parClock.elapsedMicroseconds / 1e6);
      });
    } else if (!want && _parTimer != null) {
      _parTimer!.cancel();
      _parTimer = null;
      _parClock.stop();
      _par.value = 0; // 止まったら元の位置(途中で凍らせない)
    }
  }

  /// 鳥のそぶりの刻み。[MotionGate] が「動いてよい」ときだけ、約8回/秒。
  /// 姿勢が変わった鳥がいたときだけ描き直す(多くの刻みで何も描き直さない)。
  void _syncLife() {
    final want = widget.life && _motion.gate.animate && widget.birds.isNotEmpty;
    if (want && _lifeTimer == null) {
      _lifeTimer =
          Timer.periodic(const Duration(milliseconds: 125), (_) => _lifeTick());
    } else if (!want && _lifeTimer != null) {
      _lifeTimer!.cancel();
      _lifeTimer = null;
      _flushAt.clear();
      _twin = null; // 止まったら相方も静かに消える(途中の形で凍らせない)
      _twinView = null;
      if (_poses.isNotEmpty) {
        _poses = const {}; // 止まったら元の位置(途中の形で凍らせない)
        if (mounted) _life.bump();
      }
    }
  }

  void _lifeTick() {
    if (!mounted) return;
    _lifeT += 0.125;
    final t = _lifeT;
    final next = <String, LifePose>{};
    for (final b in widget.birds) {
      final params = lifeParamsFor(b.id, b.data, bondTier: b.bondTier);
      final fl = _flushAt[b.id];
      if (fl != null) {
        final since = t - fl;
        if (flushDone(since, params.flushSeconds)) {
          _flushAt.remove(b.id);
        } else {
          final f = flushPose(since, params.flushSeconds);
          next[b.id] = f.hidden ? _hiddenPose : f.pose;
          continue;
        }
      }
      next[b.id] =
          lifePose(b.id, params, t, singing: widget.singing.contains(b.id));
    }
    _companionTick(t, next);
    final twinBefore = _twinView;
    _twinTick(t, next);
    if (mapEquals(next, _poses) && twinBefore == _twinView) return;
    _poses = next;
    debugLifeRedraws++;
    _life.bump();
  }

  /// 寄り添い(`scene_life.dart`)。既存のそぶりの時計(約8回/秒)に乗せるだけで、新しい時計は無い。
  /// 声が鳴っている間(儀式)・飛び立っている鳥がいるときは起きない。**音は鳴らさない**(見た目だけ)。
  void _companionTick(double t, Map<String, LifePose> next) {
    final c = _companion;
    bool ok((String, String) p) =>
        _nearPairs.contains(p) &&
        _twin?.id != p.$1 &&
        _twin?.id != p.$2 &&
        !_flushAt.containsKey(p.$1) &&
        !_flushAt.containsKey(p.$2) &&
        widget.singing.isEmpty;
    if (c != null) {
      final u = t - c.start;
      if (u >= kCompanionLength || !ok(c.pair)) {
        _companion = null; // 終わった・離れた・驚いた: 静かに消える(記録は応えた時点で済んでいる)
        return;
      }
      if (!c.noted && u >= kCompanionAnswerAt) {
        _companion = (start: c.start, pair: c.pair, first: c.first, noted: true);
        widget.onCompanion?.call(c.pair.$1, c.pair.$2);
      }
      final p1 = companionPose(c.first, u), p2 = companionPose(!c.first, u);
      if (p1 != null) next[c.pair.$1] = p1;
      if (p2 != null) next[c.pair.$2] = p2;
      return;
    }
    final slot = (t / kCompanionSlot).floor();
    if (slot == _companionSlotDone) return;
    if (t - slot * kCompanionSlot < companionStartIn(slot)) return;
    _companionSlotDone = slot; // 1枠1回(起きなくても、この枠はもう考えない)
    if (!companionSlotFires(slot)) return;
    final pick = companionPick(slot, _nearPairs.where(ok).toList());
    if (pick == null) return;
    _companion = (start: t, pair: pick.$1, first: pick.$2, noted: false);
  }

  /// 相方(`scene_life.dart` の「寄り添いの相方」)。既存のそぶりの時計に乗せるだけで、新しい時計は無い。
  /// 条件は**場面の層だけ**(来訪・滞在・退去・登録の確率・置き場所の判定には触れない)。
  /// 声が鳴っている間・飛び立っている鳥がいる間・寄り添いC の最中は起きない。**音は鳴らさない**。
  void _twinTick(double t, Map<String, LifePose> next) {
    final w = _twin;
    final c = _companion;
    bool ok(String id) =>
        _twinSpots.containsKey(id) &&
        !_flushAt.containsKey(id) &&
        widget.singing.isEmpty &&
        (c == null || (c.pair.$1 != id && c.pair.$2 != id));
    if (w != null) {
      final u = t - w.start;
      if (u >= kTwinLength || !ok(w.id) || !_twinSpots.containsKey(w.id)) {
        _twin = null; // 終わった・離れた・驚いた: 静かに消える
        _twinView = null;
        return;
      }
      if (!w.noted && u >= kTwinNoteAt) {
        _twin = (start: w.start, id: w.id, side: w.side, noted: true);
        widget.onTwin?.call(w.id);
      }
      final f = twinPose(u);
      if (!f.visible) {
        _twinView = null;
      } else {
        next[w.id] = LifePose(dx: w.side * f.mine.dx, dy: f.mine.dy);
        _twinView = (
          id: w.id,
          side: w.side,
          twin: LifePose(dx: -w.side * f.twin.dx, dy: f.twin.dy),
          gap: f.gap,
        );
      }
      return;
    }
    final slot = (t / kTwinSlot).floor();
    if (slot == _twinSlotDone) return;
    if (t - slot * kTwinSlot < twinStartIn(slot)) return;
    _twinSlotDone = slot; // 1枠1回(起きなくても、この枠はもう考えない)
    if (!twinSlotFires(slot) || _twinCount >= kTwinMaxPerView || c != null) {
      return;
    }
    final cands = [
      for (final b in widget.birds)
        if (b.bondTier >= kTwinMinTier &&
            ok(b.id) &&
            twinCalmNow(
              b.id,
              lifeParamsFor(b.id, b.data, bondTier: b.bondTier),
              t,
            ))
          b.id,
    ];
    final id = twinPick(slot, cands);
    if (id == null) return;
    _twinCount++;
    _twin = (start: t, id: id, side: _twinSpots[id]!, noted: false);
  }

  /// 飛び立って見えない間の目印(この値のとき鳥は描かない)。
  static const LifePose _hiddenPose = LifePose(dx: 9999);

  void _setGate(MotionGate g) {
    final redraw = _motion.updateGate(g);
    _syncParallax();
    _syncLife();
    // 動けなくなった(裏・画面の外): 跳んでいる途中の鳥も、その場で行き先に置く(D7)。
    if (!_motion.gate.animate) _settleHops();
    _startSprouts();
    _publish();
    if (redraw && mounted) setState(() {});
  }

  /// 跳んでいる途中・待っている鳥を、跳ばずにその場で行き先に置く(描き直しは頼まない)。
  void _settleHops() {
    final hops = _hops, scale = _lastScale;
    if (hops == null || scale == null) return;
    hops.settleAll();
    for (final id in hops.at.keys) {
      _placeBird(hops, id, scale, instant: true);
    }
  }

  /// 鳥の足の点を、絵の上でいま居る場所([PerchHops.at])へ。変われば [SceneMotion] で跳ぶ
  /// (700ms、少し弧を描く。跳ぶ距離の15%だけ上へふくらむ)。
  void _placeBird(PerchHops hops, String id, double scale, {bool instant = false}) {
    final at = hops.at[id];
    if (at == null) return;
    final p = hops.scene.perches[at];
    final f = footPhysical(p.x, p.y, scale);
    final to = Offset(f.x.toDouble(), f.y.toDouble());
    final key = 'bird:$id';
    final now = _motion.shown(key);
    final dist = now == null ? 0.0 : (to - now).distance;
    _motion.place(key, to, arc: dist * 0.15, instant: instant);
    // 動いていなければ、もう降りている(その場に置いた・同じ場所)。跳んでいる印を残さない
    // (植えた物が消えて隣へ跳んだ鳥も、ここか [_arrived] で降りる)。
    if (!_motion.isMoving(key)) hops.land(id);
  }

  /// 止まっていて行き先に着いていない鳥を、隣へ1回ずつ跳ばせる(塞がれていれば待つ)。
  void _hopOn(PerchHops hops, double scale) {
    for (final h in hops.hopAll()) {
      TreeScene.debugHops?.add(h);
      _placeBird(hops, h.id, scale);
    }
  }

  /// [SceneMotion] で移り終えた。鳥なら降りた印をつけ、まだ行き先でなければ次の隣へ。
  /// リス・タカなら移る前の居場所が空いたので、待っていた鳥がいれば跳ばせる。
  void _arrived(String key) {
    final hops = _hops, scale = _lastScale;
    if (hops == null || scale == null || !mounted) return;
    if (key.startsWith('bird:')) hops.land(key.substring(5));
    hops.animalsAt = _animalPlaces();
    if (_motion.gate.animate) _hopOn(hops, scale);
    _publish();
  }

  /// 鳥がいまどこにいるかを [TreeScene.watch] に書く(跳ばせて見せているか・絵の上にいる鳥・
  /// 手前の段の場所に降りて止まっている鳥)。
  void _publish() {
    final w = widget.watch;
    if (w == null) return;
    final hops = _hops;
    if (hops == null || widget.scene == null) {
      w.update(animating: false, drawn: const {}, atFront: const {});
      return;
    }
    w.update(
      animating: _motion.gate.animate,
      drawn: hops.at.keys.toSet(),
      atFront: {
        for (final e in hops.at.entries)
          if (!hops.flying(e.key) && hops.scene.perches[e.value].tier == 'b1') e.key
      },
    );
  }

  /// いまリス・タカがいる居場所(移っている間は前と後)。鳥は途中でもここに降りない。
  Set<String> _animalPlaces() => {
        for (final e in _animalAt.entries) ...[
          e.value,
          if (_motion.isMoving(e.key) && _animalFrom[e.key] != null)
            _animalFrom[e.key]!,
        ],
      };

  void _checkOnScreen() {
    if (!mounted) return;
    _setGate(_motion.gate.copyWith(onScreen: _measureOnScreen()));
  }

  /// 庭の絵が、入っているスクロールの見える範囲と1pxでも重なっているか。
  /// スクロールに入っていない・まだ大きさが決まっていないときは「見えている」。
  bool _measureOnScreen() {
    final box = context.findRenderObject();
    final scrollable = Scrollable.maybeOf(context);
    if (box is! RenderBox || !box.hasSize || !box.attached || scrollable == null) {
      return true;
    }
    final vp = scrollable.context.findRenderObject();
    if (vp is! RenderBox || !vp.hasSize || !vp.attached) return true;
    final a = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    final b = MatrixUtils.transformRect(
        vp.getTransformTo(null), Offset.zero & vp.size);
    return a.overlaps(b);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_checkOnScreen);
    _parTimer?.cancel();
    _lifeTimer?.cancel();
    _life.dispose();
    _par.dispose();
    _motion.dispose();
    // 絵が無くなった。待っている側が、着くのを待ち続けないように。
    widget.watch?.update(animating: false, drawn: const {}, atFront: const {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final maxW = c.maxWidth.isFinite ? c.maxWidth : kSceneMaxWidth;
      final w = min(maxW, kSceneMaxWidth);
      final scene = widget.scene;
      final h = scene == null ? w * 1350 / 1080 : w * scene.h / scene.w;
      final dpr = MediaQuery.devicePixelRatioOf(context);

      final children = <Widget>[
        // 読み込み中は絵の平均色(白く抜けない)。
        Positioned.fill(
          child: ColoredBox(
              key: const ValueKey('scene_backdrop'),
              color: scene?.bg ?? const Color(0xFF7D836E)),
        ),
        // 案B(試作・既定オフ): 背景(絵と植えた物)にだけ、彩度を落とし明度を詰める色の行列を掛け、
        // 絵は小さく読み込んで引き伸ばす(静止の柔らかさ。毎コマのぼかしではない)。**鳥には掛けない**(下の鳥の層)。
        // 案A(試作・既定オフ): 絵の代わりに、コードで描くドットの庭(動かない1枚ずつ)。植えた物だけ近い層(視差)。
        if (scene != null && widget.layers.windowGarden) ...[
          Positioned.fill(
            child: CustomPaint(
                key: const ValueKey('scene_window_back'),
                painter: WindowBackPainter(scene)),
          ),
          Positioned.fill(
            child: _nearLayer(CustomPaint(
                key: const ValueKey('scene_window_plants'),
                painter: WindowPlantsPainter(scene, widget.plantStages, widget.plantSeasons))),
          ),
        ],
        if (scene != null && !widget.layers.windowGarden)
          Positioned.fill(
            child: _backdrop(Stack(children: [
              Positioned.fill(
                child: Image.asset(
                  scene.imageAsset,
                  key: const ValueKey('scene_image'),
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  cacheWidth: _watercolor
                      ? (scene.w / kWatercolorSoft).round()
                      : null,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              // 植えた物の切り抜き(CEO 2026-12-13「植える植物わどこだ」)。遠いものから、絵と同じ
              // 拡大縮小・位置合わせ(絵の画素 × 幅 / 絵の幅)で。鳥・リス・タカより下。
              Positioned.fill(
                child: _nearLayer(Stack(children: [
                  for (final p in scene.plants)
                    if (!p.grounded) _plantShadow(p, w / scene.w),
                  for (final p in scene.plants) _plantLayer(p, w / scene.w),
                ])),
              ),
            ])),
          ),
      ];
      // 庭のかざり(見た目だけ。issue #67)。植えた物の上、鳥の下。止まれる場所の無い右下の隅。
      if (scene != null && widget.decor.contains(kDecorBirdBath)) {
        children.add(Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
                key: const ValueKey('decor_bird_bath'),
                painter: BirdBathPainter(scene.w, scene.h)),
          ),
        ));
      }
      for (final id in kBandX.keys) {
        if (scene != null && widget.decor.contains(id)) {
          children.add(Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                  key: ValueKey('decor_$id'),
                  painter: BandDecorPainter(id, scene.w, scene.h)),
            ),
          ));
        }
      }
      // 時間帯の色味(試作)。絵と切り抜きの上、鳥の下。鳥は色を変えない(かわいさ最優先)。
      final tint = widget.layers.timeTint
          ? timeTintAt((widget.hourClock ?? hourNow)())
          : null;
      if (scene != null && tint != null) {
        children.add(Positioned.fill(
          child: IgnorePointer(
            // 乗算(暗く・色を寄せる)。止まった1枚で、動かない(描き直しは時刻の帯が変わるときだけ)。
            child: CustomPaint(
                key: const ValueKey('scene_time_tint'),
                painter: _TintPainter(tint)),
          ),
        ));
      }
      if (scene != null) {
        children.add(Positioned.fill(child: _nearLayer(_creatures(scene, w, dpr))));
      }
      // 案B: 前景の葉(1層)。四隅と下の縁だけ。動かない1枚(鳥の止まれる場所には掛けない)。
      if (scene != null && widget.layers.windowGarden) {
        children.add(Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
                key: const ValueKey('scene_window_front'),
                painter: WindowFrontPainter(scene.w, scene.h)),
          ),
        ));
      } else if (scene != null && _watercolor) {
        children.add(const Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
                key: ValueKey('scene_leaves'), painter: _LeafPainter()),
          ),
        ));
      }
      // 横は真ん中(タブレットで幅が 560 を超えるとき)。縦は絵の高さちょうど(広がらない)。
      return Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: SizedBox(
          width: w,
          height: h,
          // 情景ごと物理pxにそろえる(鳥の位置が物理pxの整数になる)。
          child: PixelSnap(
            child: ClipRect(child: Stack(children: children)),
          ),
        ),
      );
    });
  }

  /// 案B(背景だけ一段引く)を掛けるか。絵そのものを淡く描いてある土地([GardenSceneData.pale])には掛けない。
  bool get _watercolor => widget.layers.watercolor && !(widget.scene?.pale ?? false);

  /// 案B(試作): 背景だけ一段引く。フラグがオフなら何もしない。
  Widget _backdrop(Widget child) {
    if (!_watercolor) return child;
    return ColorFiltered(
      key: const ValueKey('scene_watercolor'),
      colorFilter: ColorFilter.matrix(watercolorMatrix()),
      child: child,
    );
  }

  /// 視差(試作): 近いもの(植えた物・鳥)だけ、ゆっくり数pxずれる。フラグがオフなら何もしない。
  Widget _nearLayer(Widget child) {
    if (!widget.layers.parallax) return child;
    return ValueListenableBuilder<double>(
      valueListenable: _par,
      child: child,
      builder: (_, dx, c) => Transform.translate(
          key: const ValueKey('scene_near'), offset: Offset(dx, 0), child: c),
    );
  }

  /// 植えた物の足元の接地影(issue #72)。切り抜きの底に、背景の地面の暗さへなじむ薄い楕円を1枚。
  /// 切り抜きは絵の中で焼き込まれた大きさ・位置のまま(描き直しは要らない)。押しても何も起きない。
  Widget _plantShadow(ScenePlant p, double k) {
    final sw = p.w * k * 0.62, sh = max(6.0, p.h * k * 0.045);
    return Positioned(
      key: ValueKey('scene_plant_shadow_${p.kind}'),
      left: (p.x0 + p.w / 2) * k - sw / 2,
      top: (p.y0 + p.h) * k - sh * 0.6,
      width: sw,
      height: sh,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.elliptical(sw / 2, sh / 2)),
            color: const Color(0xFF2A3A24).withValues(alpha: 0.28),
          ),
        ),
      ),
    );
  }

  /// 植えた物の切り抜き1枚。[k] は絵の1画素あたりの論理px(情景の幅 / 絵の幅。絵の [BoxFit.fill] と同じ)。
  /// 絵と同じく `FilterQuality.medium`。押しても何も起きない(鳥をつつく邪魔をしない)。
  Widget _plantLayer(ScenePlant p, double k) => Positioned(
        key: ValueKey('scene_plant_${p.kind}'),
        left: p.x0 * k,
        top: p.y0 * k,
        width: p.w * k,
        height: p.h * k,
        child: IgnorePointer(
          child: _sprouting(p, _seasoned(
            p,
            Image.asset(
              p.assetFor(widget.plantSeasons[p.kind]?.name),
              key: ValueKey('scene_plant_img_${p.kind}'),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )),
        ),
      );

  /// 植えたばかりの物は、足元からふわっと現れる([kSproutTime])。時計は鳥の移る動きと同じ
  /// ([SceneMotion]。毎秒30回まで・見えているあいだだけ)。
  Widget _sprouting(ScenePlant p, Widget child) {
    if (!widget.entrances) return child;
    return ListenableBuilder(
      listenable: _motion,
      child: child,
      builder: (_, c) {
        final v = _sprouts.contains(p.kind)
            ? 0.0
            : ((_motion.shown('plant:${p.kind}')?.dx ?? 100) / 100).clamp(0.0, 1.0);
        return Opacity(
          key: ValueKey('scene_plant_in_${p.kind}'),
          opacity: v,
          child: Transform.scale(
              scale: 0.9 + 0.1 * v, alignment: Alignment.bottomCenter, child: c),
        );
      },
    );
  }

  /// 案Bの植えた物に季節の姿(紅葉・休み・芽ぶきは色の行列、花・実は点)。`plantSeasons` が空なら何もしない。
  Widget _seasoned(ScenePlant p, Widget img) {
    final s = widget.plantSeasons[p.kind];
    // 季節の姿まで描いてある植物は、絵を替えるだけ([ScenePlant.states])。
    if (s == null || p.states.isNotEmpty) return img;
    final f = seasonColorFilter(p.kind, s);
    final tinted = f == null ? img : ColorFiltered(colorFilter: f, child: img);
    return Stack(fit: StackFit.expand, children: [
      tinted,
      CustomPaint(
          key: ValueKey('scene_plant_season_${p.kind}'),
          painter: PlantSeasonDotsPainter(p.kind, s)),
    ]);
  }

  /// 鳥・リス・タカ。置き場所を決め(動いた鳥だけ)、移る動きは [SceneMotion] で刻む。
  Widget _creatures(GardenSceneData scene, double w, double dpr) {
    final scale = sceneScale(scene, w, dpr);
    final rescaled = _lastScale != null && _lastScale != scale;
    _lastScale = scale;
    final perches = scene.perches;
    final keep = <String>{for (final p in scene.plants) 'plant:${p.kind}'};

    // ── リスとタカ(feeder_chain が「いる」と言うときだけ。絵の anchors の場所)──
    // ふだんは squirrel / hawk、驚かせているときは squirrel_near / hawk_near へ移る(設計 §5)。
    // 鳥より先に置く(鳥は、いまリス・タカがいる所には途中でも降りない)。
    final animals = <({String key, String anchor})>[];
    void animal(String name, bool present, bool near) {
      if (!present) return;
      final anchor = (near && scene.anchors.containsKey('${name}_near'))
          ? '${name}_near'
          : name;
      final a = scene.anchors[anchor];
      if (a == null) return; // この絵には居場所が無い(京都など)
      keep.add(name);
      final was = _animalAt[name];
      if (was != null && was != anchor && !rescaled) _animalFrom[name] = was;
      _animalAt[name] = anchor;
      final f = footPhysical(a.x, a.y, scale);
      _motion.place(name, Offset(f.x.toDouble(), f.y.toDouble()), instant: rescaled);
      animals.add((key: name, anchor: anchor));
    }

    animal('squirrel', widget.hasSquirrel, widget.scare == 'squirrel');
    animal('hawk', widget.hasRaptor, widget.scare == 'hawk');
    _animalAt.removeWhere((k, _) => !keep.contains(k));
    _animalFrom.removeWhere((k, _) => !keep.contains(k));

    // ── 鳥: 行き先を決め(純粋な関数。動いた鳥だけ選び直す)、絵の上の鳥は隣から隣へ跳んで追いつく ──
    // 庭を開いた時・土地が変わった時にもういる鳥は、その場に居る(飛んでくるのは、見ているあいだに来た鳥だけ)。
    final opening = _hops == null;
    final hops = _hops ??= PerchHops(scene);
    // 動けない間(見えていない・動きを減らす・幅が変わった)は、跳ばずにその場で行き先に置く(D6・D7)。
    final animate = _motion.gate.animate && !rescaled;
    final tapped = {..._reroll};
    _reroll.clear();
    SceneBird placed(PerchedBird b) {
      final s = SceneBird(b.id, b.depth, b.dots ?? kChibiFallback,
          _pos.putIfAbsent(b.id, () => _rng.nextDouble()),
          // その鳥が食べる植えた物の上を先に(見た目だけ。CEO 2026-12-13)。
          likes: b.likes ?? eatsPlantsOf(b.data),
          visits: b.visits,
          why: b.why);
      return widget.gather ? s.withTier(plantTierOf(scene, s)) : s;
    }

    final appeared = hops.update(
      scale: scale,
      birds: [for (final b in widget.birds) placed(b)],
      reroll: tapped,
      animalsAt: _animalPlaces(),
      bound: widget.bound,
      settle: !animate,
    );
    // つついても、同じ段の隣が空いていなければ跳ばずに向きだけ変える(設計 §4)。
    for (final id in tapped) {
      if (hops.settled(id)) _flip[id] = !(_flip[id] ?? false);
    }
    final birdKey = <String, String>{};
    var flown = 0;
    for (final b in widget.birds) {
      final at = hops.at[b.id];
      if (at == null) continue;
      final key = 'bird:${b.id}';
      keep.add(key);
      birdKey[b.id] = key;
      if (widget.entrances &&
          !opening &&
          animate &&
          appeared.contains(b.id) &&
          _motion.target(key) == null) {
        // 来た鳥は、左の空から飛んできて降りる(鳥の絵は右向き)。何羽もいれば少しずつずらす。
        final p = perches[at], f = footPhysical(p.x, p.y, scale);
        final sw = scene.w * scale, sh = scene.h * scale;
        _motion.place(key, Offset(-sw * 0.12, max(sh * 0.1, f.y - sh * 0.28)), instant: true);
        hops.flyIn(b.id);
        _motion.place(key, Offset(f.x.toDouble(), f.y.toDouble()),
            over: kFlyInTime, delay: kFlyInStagger * flown++);
        continue;
      }
      // 新しく来た鳥は、その場に現れる(跳んでこない)。
      _placeBird(hops, b.id, scale, instant: !animate || appeared.contains(b.id));
    }
    if (animate) _hopOn(hops, scale);
    _motion.forgetExcept(keep);
    _publish();

    // 鳥・リス・タカは、移る間だけ毎秒30回まで描き直す(絵は描き直さない)。
    return ListenableBuilder(
      listenable: Listenable.merge([_motion, _life]),
      builder: (context, _) {
        // 横に着地した近くの鳥は向きをそろえる(**居る場所の近さ**だけを見る。関係は作らない)。
        final aligned = alignedFlips({
          for (final b in widget.birds)
            if (hops.at[b.id] != null && perches[hops.at[b.id]!].g != null)
              b.id: (
                x: perches[hops.at[b.id]!].g!.x,
                y: perches[hops.at[b.id]!].g!.y,
                z: perches[hops.at[b.id]!].g!.z,
                tier: perches[hops.at[b.id]!].tier,
              )
        }, _flip);
        _nearPairs = companionPairs({
          for (final b in widget.birds)
            if (hops.at[b.id] != null && perches[hops.at[b.id]!].g != null)
              b.id: (
                x: perches[hops.at[b.id]!].g!.x,
                y: perches[hops.at[b.id]!].g!.y,
                z: perches[hops.at[b.id]!].g!.z,
                tier: perches[hops.at[b.id]!].tier,
              )
        }, {for (final b in widget.birds) b.id: b.bondTier});
        final layers = <({double d, List<Widget> ws})>[];
        for (final a in animals) {
          final foot = _motion.shown(a.key)!;
          final moving = _motion.isMoving(a.key);
          // 半分を過ぎたら行き先のドットの大きさ(鳥と同じ)。
          final anchorKey = (moving && _motion.progress(a.key) < 0.5)
              ? (_animalFrom[a.key] ?? a.anchor)
              : a.anchor;
          final at = scene.anchors[anchorKey]!;
          final size = kAnimalDots[a.key]!;
          final dotPx = perchDotPhysical(at.dot, scale);
          final bx = boxAt(foot.dx.round(), foot.dy.round(), size, dotPx);
          layers.add((
            d: at.d,
            ws: [
              Positioned(
                key: ValueKey('scene_${a.key}'),
                left: bx.left / dpr,
                top: bx.top / dpr,
                child: IgnorePointer(
                  child: ChibiImage('assets/sprites/animals/${a.key}.png',
                      key: ValueKey('scene_img_${a.key}'),
                      size: size,
                      dot: dotPx / dpr),
                ),
              ),
            ]
          ));
        }
        final boxes = <String, BirdBox>{};
        final restingBox = <String, bool>{};
        for (final b in widget.birds) {
          // 絵の上でいま居る場所(跳んでいる間は降りる先)。記録上の段の場所とは限らない(追いつく途中)。
          final at = hops.at[b.id];
          final key = birdKey[b.id];
          if (at == null || key == null) continue;
          final foot = _motion.shown(key);
          if (foot == null) continue;
          final p = _motion.progress(key);
          final moving = _motion.isMoving(key);
          // そぶり(跳んでいる間は無し)。飛び立っている間は描かない。
          final pose = moving ? LifePose.zero : (_poses[b.id] ?? LifePose.zero);
          if (pose == _hiddenPose) continue;
          // 半分を過ぎたら行き先のドットの大きさ。
          final hopFrom = hops.from[b.id];
          final shownAt = (p < 0.5 && moving && hopFrom != null) ? hopFrom : at;
          final perch = perches[shownAt];
          final size = b.dots ?? kChibiFallback;
          final dotPx = perchDotPhysical(perch.dot, scale);
          final bx = boxAt(foot.dx.round(), foot.dy.round(), size, dotPx);
          boxes[b.id] = bx;
          restingBox[b.id] = !moving;
          final ws = <Widget>[];
          // 影: 平らな面の上にとまっているときだけ(枝の上・跳んでいる間は描かない)。
          final rest = perches[at];
          if (widget.layers.ground && moving && rest.surface) {
            // 接地(試作): 跳んでいる間、着地点にうすい影を出し、近づくほど濃くする(影が落ちる場所の予告)。
            final tgt = _motion.target(key);
            if (tgt != null) {
              final sw = bx.width * 0.68, sh = bx.width * 0.18;
              ws.add(Positioned(
                key: ValueKey('shadow_land_${b.id}'),
                left: (tgt.dx + rest.shadowX * scale / 2 - sw / 2) / dpr,
                top: (tgt.dy + rest.shadowY * scale / 2 - sh / 2) / dpr,
                width: sw / dpr,
                height: sh / dpr,
                child: IgnorePointer(
                    child: Opacity(
                        opacity: (p * 0.8).clamp(0.0, 1.0),
                        child: const CustomPaint(painter: _ShadowPainter()))),
              ));
            }
          }
          if (!moving && rest.surface) {
            // 幅 = 鳥の絵の幅 × 0.68、高さ = × 0.18。影の向きの半分だけずらす(設計 §4)。
            final sw = bx.width * 0.68, sh = bx.width * 0.18;
            final cx = foot.dx + rest.shadowX * scale / 2;
            final cy = foot.dy + rest.shadowY * scale / 2;
            ws.add(Positioned(
              key: ValueKey('shadow_${b.id}'),
              left: (cx - sw / 2) / dpr,
              top: (cy - sh / 2) / dpr,
              width: sw / dpr,
              height: sh / dpr,
              child: IgnorePointer(
                  child: CustomPaint(
                      painter: _ShadowPainter(core: widget.layers.ground))),
            ));
          }
          // 空気の色は、絵の上でいま居る場所の段で(追いつく途中も、見えている場所どおり)。
          ws.add(_bird(b, bx, dpr, scene, perch.tier,
              pose: pose, flipBase: aligned[b.id] ?? (_flip[b.id] ?? false)));
          // 相方(見た目だけ。来訪者ではない)。常連さんのすぐ横。
          final tv = _twinView;
          if (tv != null && tv.id == b.id && !moving) {
            ws.add(
              _twinBird(
                b,
                bx,
                dpr,
                scene,
                perch.tier,
                tv,
                flipBase: aligned[b.id] ?? (_flip[b.id] ?? false),
              ),
            );
          }
          layers.add((d: perch.d, ws: ws));
        }
        // 相方が並べる常連さん: 段3以上・止まっている・横に空きがある(他の鳥と重ならない・絵の外に出ない)。
        final spots = <String, int>{};
        for (final b in widget.birds) {
          if (b.bondTier < kTwinMinTier || !(restingBox[b.id] ?? false)) continue;
          final side = _twinSide(b.id, boxes, w * dpr);
          if (side != null) spots[b.id] = side;
        }
        _twinSpots = spots;
        // 遠い鳥から描く(手前の鳥が上に来る)。
        layers.sort((x, y) => y.d.compareTo(x.d));
        return Stack(
          clipBehavior: Clip.none,
          children: [for (final l in layers) ...l.ws],
        );
      },
    );
  }

  /// 相方が来る側(-1 左・1 右)。常連さんの横(触れる位置から [kTwinGapDots] ドット先まで)が、
  /// 他の鳥と重ならず絵の幅に収まるほう。両方空いていれば右。無ければ null(場面は起きない)。
  int? _twinSide(String id, Map<String, BirdBox> boxes, double width) {
    final me = boxes[id];
    if (me == null) return null;
    bool free(int side) {
      final reach = me.width + kTwinGapDots * me.dot;
      final l = side > 0 ? me.right : me.left - reach;
      final r = side > 0 ? me.right + reach : me.left;
      if (l < 0 || r > width) return false;
      for (final e in boxes.entries) {
        if (e.key == id) continue;
        final o = e.value;
        if (o.left < r && o.right > l && o.top < me.bottom && o.bottom > me.top) {
          return false;
        }
      }
      return true;
    }

    if (free(1)) return 1;
    if (free(-1)) return -1;
    return null;
  }

  /// 相方1羽。常連さんと**同じちびドット**を、位置・上下だけ変えて置く(新しい絵は作らない。名前も付かない)。
  /// 鳥の列には入らないので、タップ・台帳・図鑑には何も届かない。
  Widget _twinBird(
    PerchedBird b,
    BirdBox bx,
    double dpr,
    GardenSceneData scene,
    String tier,
    ({String id, int side, LifePose twin, int gap}) v, {
    bool flipBase = false,
  }) {
    final dot = bx.dot / dpr;
    final air = airTintStrength(tier);
    final tint = air > 0 ? scene.air.withValues(alpha: air) : null;
    final size = b.dots ?? kChibiFallback;
    final art = _birdArt(b, size, dot, tint, const ValueKey('twin_img'));
    final off = v.side * (bx.width + v.gap * bx.dot) + v.twin.dx * bx.dot;
    return Positioned(
      key: const ValueKey('twin_bird'),
      left: (bx.left + off) / dpr,
      top: (bx.top + v.twin.dy * bx.dot) / dpr,
      child: IgnorePointer(
        child: Transform.flip(flipX: flipBase, child: art),
      ),
    );
  }

  /// 鳥の絵(ちびドット。無い種は、その鳥の色をした小鳥のかたち)。
  Widget _birdArt(
    PerchedBird b,
    ChibiSize size,
    double dot,
    Color? tint,
    Key key,
  ) => b.chibi != null
      ? ChibiImage(b.chibi!, key: key, size: size, dot: dot, tint: tint)
      : SizedBox(
          key: key,
          width: size.w * dot,
          height: size.h * dot,
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(
              tint ?? Colors.transparent,
              BlendMode.srcATop,
            ),
            child: Center(child: BirdMark.forBird(b.data, size: size.h * dot)),
          ),
        );

  /// 鳥1羽。[tier] は絵の上でいま居る場所の段(空気の色に使う)。
  Widget _bird(PerchedBird b, BirdBox bx, double dpr, GardenSceneData scene, String tier,
      {LifePose pose = LifePose.zero, bool flipBase = false}) {
    final dot = bx.dot / dpr;
    final size = b.dots ?? kChibiFallback;
    // 奥行きは空気の色で(半透明にしない。B10)。
    final air = airTintStrength(tier);
    final tint = air > 0 ? scene.air.withValues(alpha: air) : null;
    final art = _birdArt(b, size, dot, tint, ValueKey('perch_img_${b.id}'));
    return Positioned(
      // そぶりのずれは**ドットの整数倍**(格子から外れない)。
      left: (bx.left + pose.dx * bx.dot) / dpr,
      top: (bx.top + pose.dy * bx.dot) / dpr,
      child: GestureDetector(
        // 試験から1羽ずつ拾えるようにする(重なっていないことを見るため)
        key: ValueKey('perch_${b.id}'),
        // つつくと、同じ段の**隣の**空いた場所へ跳ぶ。急かす仕掛けではなく、ただの反応。
        // 隣が空いていなければ、跳ばずに向きだけ変える(設計 §4)。
        // 「動きを減らす」のときは跳ねずに、その場で向きだけ変える(D5)。
        // 跳んで追いついている途中は、そのまま(もう動いている)。
        onTap: () => setState(() {
          if (_motion.gate.reduceMotion) {
            _flip[b.id] = !(_flip[b.id] ?? false);
          } else if (_hops?.settled(b.id) ?? false) {
            _pos[b.id] = _rng.nextDouble();
            _reroll.add(b.id);
          }
        }),
        child: Transform.flip(
          key: ValueKey('perch_flip_${b.id}'),
          flipX: flipBase != pose.flip,
          child: art,
        ),
      ),
    );
  }
}

/// そぶりの描き直しを頼む(値は [_TreeSceneState._poses] にある)。
class _LifeNotifier extends ChangeNotifier {
  void bump() => notifyListeners();
}

/// 試験用: そぶりで描き直した回数。
class TreeSceneLifeProbe {
  static int get redraws => _TreeSceneState.debugLifeRedraws;
}

/// 足元の影。ぼかした暗い楕円(絵には描き込まない。設計 §4)。
class _ShadowPainter extends CustomPainter {
  /// 接地の試作: 足の真下に、小さくて濃い芯を1つ足す(鳥が「そこに乗っている」見え方)。
  final bool core;
  const _ShadowPainter({this.core = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (core) {
      final r = Rect.fromCenter(
          center: size.center(Offset.zero),
          width: size.width * 0.45,
          height: size.height * 0.55);
      canvas.drawOval(
          r,
          Paint()
            ..color = const Color(0x66141A12)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * 0.12));
    }
    canvas.drawOval(
        Offset.zero & size,
        Paint()
          ..color = kSceneShadow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * 0.25));
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => old.core != core;
}


/// 時間帯の色味。絵の上に**乗算**で1枚(半透明の板ではなく、色を掛ける)。
class _TintPainter extends CustomPainter {
  final Color color;
  const _TintPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size,
        Paint()..color = color..blendMode = BlendMode.multiply);
  }

  @override
  bool shouldRepaint(_TintPainter old) => old.color != color;
}

/// 案B の前景の葉の濃さ。案B で「別世界」に見えたため 0.78 → 0.40 に弱めた(issue #72)。案Aは別の絵(`WindowFrontPainter`)。
const double kLeafAlphaB = 0.40;

/// 案B: 前景の葉(1層)。濃い緑のかたまりを、1ドット(論理 4px)の格子にそろえて塗る。
/// 動かない・ぼかさない。四隅と下の縁だけ([kForegroundLeaves])。
class _LeafPainter extends CustomPainter {
  const _LeafPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 4.0;
    final paint = Paint()..color = const Color(0xFF2F4A2B).withValues(alpha: kLeafAlphaB);
    for (final l in kForegroundLeaves) {
      final cx = l.cx * size.width, cy = l.cy * size.height;
      final rx = l.rx * size.width, ry = l.ry * size.height;
      for (var y = (cy - ry); y <= cy + ry; y += cell) {
        final dy = (y + cell / 2 - cy) / ry;
        if (dy.abs() > 1) continue;
        final half = rx * sqrt(1 - dy * dy);
        final x0 = ((cx - half) / cell).floor() * cell;
        final x1 = ((cx + half) / cell).ceil() * cell;
        canvas.drawRect(
            Rect.fromLTRB(x0, (y / cell).floor() * cell, x1,
                (y / cell).floor() * cell + cell),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LeafPainter old) => false;
}
