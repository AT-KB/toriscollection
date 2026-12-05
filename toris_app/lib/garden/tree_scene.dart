/// 庭の情景 — **先に描いた1枚の絵**と、その上の**ちびドットの鳥**
/// (設計 `2026-12-02_庭の絵をアプリに入れる_設計.md`。CEO 12/02「理解した 続けて 実装ベースで」)。
///
/// - 絵は土地ごとに1枚(京都 = 里山、シャーロット = 裏庭。`garden_scene.dart`)。
///   **朝昼夜・季節で変えない。** 画面の幅いっぱい(左右の余白なし・角丸なし)、高さは幅 × h / w。
///   タブレットでは幅を 560 論理px までにして真ん中に置く。読み込み中は絵の平均色で埋める。
/// - 植えたものは**情景に置かない**(1枚の写実の絵に絵文字を置くと、そこだけ浮く。設計 §3)。
///   下の「植えたもの」の一覧には今までどおり出る。
/// - 鳥は一覧の場所(足の点)に、くっきり置く([placeBirds])。近さの3段(b1 手前・b2 中・b3 奥)は
///   `depthOf` と儀式の `branch` のまま。1ドット = max(1, round(`dot` × 情景の物理px幅 / `w`))
///   物理px。位置も物理pxにそろえる([PixelSnap])。**近さで大きさが変わる**(設計 §4)。
/// - 空気の色: b3 は絵の霞の色に10%、b2 は5%、b1 は0%寄せる。**半透明にしない**(B10)。
/// - 影: 平らな面(`surface`)の上の鳥だけ、足元にぼかした暗い楕円。枝の上は描かない。
/// - 描く順は遠い鳥(`d` が大きい)から。
///
/// **鳥は場所を移って近づいてくる。** つつくと同じ段の別の空いた場所へ跳ぶ
/// (CEO「ぴょんぴょん飛ぶのはいい感じ」)。**1羽が動いても、ほかは動かない。**
///
/// **リスとタカは `feeder_chain` が「いる」と言うときだけ**、絵の `anchors` の場所に出す
/// (シャーロット。鳥と同じちびドット `assets/sprites/animals/`)。驚かせている間は鳥のいる木に寄る。
///
/// ## 電池の約束(仕様 §1-3・§1-4・D5〜D8)
/// 鳥・リス・タカが移る動きは [SceneMotion] が刻む(**毎秒30回まで**、700ms、少し弧を描く)。
/// 動くのは **アプリが前面・庭のタブが選ばれている・庭の絵が画面に見えている** 間だけ。
/// 見えていない間・「動きを減らす」のときは、移る物をその場で行き先に置く(描き直しを頼まない)。
/// 「動きを減らす」のときにつつくと、跳ねずに**その場で向きだけ変える**(D5)。
///
/// ## 試作(案B「近づくと逃げる・じっとしていると寄ってくる」。デバッグの版だけ)
/// [TreeScene.approach] があるときだけ動く(本番の版では庭の画面が渡さないので null = 今と同じ)。
///  - 鳥をつつく・絵に触れる(**タップだけ**。スクロールは数えない)を知らせる。
///  - いまの段は [ApproachController.tierOf](止めている間は渡された段のまま)。
///  - 寄ってきた鳥・なじみの鳥は、画面の真ん中のほうを向き(左右の反転だけ)、後ろがやわらかく光る。
///  - 下がった鳥から、ときどきその鳥の色の小さな羽が落ちる(触れない・数えない・残らない)。
///  - 元に戻したら([ApproachController.epoch] が変わったら)、全員を跳ばずにその場で置く。
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../ui/bird_mark.dart';
import 'approach.dart';
import 'approach_proto.dart';
import 'chibi.dart';
import 'garden_scene.dart';
import 'scene_motion.dart';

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
  const PerchedBird(
      {required this.id,
      required this.english,
      required this.depth,
      this.data,
      this.chibi,
      this.dots});
}

/// 影の色(#141A12 の35%)。
const Color kSceneShadow = Color(0x59141A12);


class TreeScene extends StatefulWidget {
  final List<PerchedBird> birds;

  /// 土地の絵と場所の一覧。null(読み込み中・まだ無い)なら、絵の無い箱だけ。
  final GardenSceneData? scene;

  /// 餌台に来ている動物が居るか(リスを描く)。`feeder_chain` の結果そのもの。
  final bool hasSquirrel;

  /// 猛禽が居るか(タカを描く)。`feeder_chain` の結果そのもの。
  final bool hasRaptor;

  /// その土地でいちばん大きい鳥の枠(置き場所の先読みに使う。[landBound])。
  final ChibiSize bound;

  /// いま驚かされているか。'squirrel' / 'hawk' / null。
  ///
  /// CEO 2026-08-18「リスや鷹が木に近づいて、鳥が逃げていくアクション」。
  /// **鳥が下がるのは儀式側の仕事**(`Ritual._hop`)で、ここは
  /// 「近づいてくる絵」だけを受け持つ。両方をここでやると、絵と記録が
  /// ずれる(絵では逃げているのに数字は近づいたまま、になりうる)。
  final String? scare;

  /// 試作(案B)の時計と決まり。**null なら今と同じ**(本番の版はいつも null)。
  final ApproachController? approach;

  const TreeScene({
    super.key,
    required this.birds,
    this.scene,
    this.scare,
    this.hasSquirrel = false,
    this.hasRaptor = false,
    this.bound = kChibiFallback,
    this.approach,
  });

  @override
  State<TreeScene> createState() => _TreeSceneState();
}

class _TreeSceneState extends State<TreeScene> with WidgetsBindingObserver {
  /// 鳥ごとの、場所を選ぶゆらぎ(0〜1)。つつくと引き直す。
  final Map<String, double> _pos = {};

  /// いま置いている場所(鳥ID → 一覧の番号)。**動いた鳥だけ選び直す**ために覚えておく。
  Map<String, int> _placed = {};

  /// つつかれて、別の場所を選び直す鳥。
  final Set<String> _reroll = {};

  /// 跳んでいる鳥の、跳ぶ前の場所(半分までは前のドットの大きさで描く)。
  final Map<String, int> _hopFrom = {};

  /// リス・タカがいまいる anchor の名前と、移る前の anchor。
  final Map<String, String> _animalAt = {};
  final Map<String, String> _animalFrom = {};

  /// 「動きを減らす」のときに、つついて向きを変えた鳥(左右を反転して描く)。
  final Map<String, bool> _flip = {};
  final Random _rng = Random();

  /// 鳥・リス・タカの移動(毎秒30回まで。見えていない間は動かさない)。
  final SceneMotion _motion = SceneMotion();

  /// 前に描いたときの縮尺(幅が変わったら、動かさずに置き直す)。
  double? _lastScale;

  /// 庭の絵が入っているスクロール(画面から外れたら止めるため)。
  ScrollPosition? _scroll;

  // ── 試作(案B)。[TreeScene.approach] が無ければ使わない(空のまま)──

  /// 最後に見た「元に戻した回数」。変わったら全員を跳ばずにその場で置く。
  int? _seenEpoch;

  /// こちら(画面の真ん中)を向いている鳥。
  final Set<String> _attend = {};

  /// 落ちている羽(飾りの名前 → 羽)。
  final Map<String, _Feather> _feathers = {};
  int _featherSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _motion.updateGate(_motion.gate.copyWith(
        foreground: isForeground(WidgetsBinding.instance.lifecycleState)));
    widget.approach?.addListener(_onApproach);
    _syncApproachGate();
  }

  /// 試作に「見えているか・前面か」を知らせる(静けさは見えている間だけ進む)。
  void _syncApproachGate() => widget.approach?.setGate(_motion.gate);

  /// 試作で何か起きた(段が変わった・寄ってきた・光る)。作り直して見せる。
  void _onApproach() {
    if (mounted) setState(() {});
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
    _syncApproachGate();
    _precache();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnScreen());
  }

  @override
  void didUpdateWidget(TreeScene old) {
    super.didUpdateWidget(old);
    if (!identical(old.approach, widget.approach)) {
      old.approach?.removeListener(_onApproach);
      old.approach?.detachView();
      widget.approach?.addListener(_onApproach);
      _seenEpoch = null;
      _attend.clear();
      _feathers.clear();
      _motion.clearEffects();
      _syncApproachGate();
    }
    if (old.scene?.name != widget.scene?.name) {
      // 土地が変わった。前の絵の場所は使わない。
      _placed = {};
      _hopFrom.clear();
      _animalAt.clear();
      _animalFrom.clear();
      _precache();
    }
  }

  /// 最初に出るときに白く抜けないよう、絵を先に読み始める(設計 §3)。
  void _precache() {
    final s = widget.scene;
    if (s == null) return;
    precacheImage(AssetImage(s.imageAsset), context).catchError((_) {});
  }

  void _setGate(MotionGate g) {
    if (_motion.updateGate(g) && mounted) setState(() {});
    _syncApproachGate();
  }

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
    widget.approach?.removeListener(_onApproach);
    widget.approach?.detachView();
    _motion.dispose();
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
        if (scene != null)
          Positioned.fill(
            child: Image.asset(
              scene.imageAsset,
              key: const ValueKey('scene_image'),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        // 試作(案B): 絵の、鳥のいないところに触れた(タップだけ。スクロールは数えない)。
        if (scene != null && widget.approach != null)
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('scene_touch'),
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.approach?.touch(),
            ),
          ),
      ];
      if (scene != null) {
        children.add(Positioned.fill(child: _creatures(scene, w, dpr)));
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

  /// 鳥・リス・タカ。置き場所を決め(動いた鳥だけ)、移る動きは [SceneMotion] で刻む。
  /// その鳥の、いまの段。試作が無い・止めている間は渡された段のまま。
  String _tierOf(PerchedBird b) => widget.approach?.tierOf(b.id) ?? b.depth;

  /// 試作(案B)で起きたことを、見え方にする(置き場所を選び直す**前**に呼ぶ — 羽は元の場所から落ちる)。
  void _takeApproachEvents(
      ApproachController ap, GardenSceneData scene, double scale) {
    for (final e in ap.takeEvents()) {
      switch (e.kind) {
        case ApproachKind.retreat:
          _attend.remove(e.bird);
          if (e.feathers > 0 && ap.settings.feathers) {
            _dropFeathers(e.bird, e.feathers, scene, scale);
          }
        case ApproachKind.back:
        case ApproachKind.settle:
          _attend.remove(e.bird);
        case ApproachKind.comeCloser:
          // 跳び終わってから、こちらを向いて光る(「動きを減らす」では光らず、向きだけ)。
          _attend.add(e.bird);
          _motion.addEffect('glow:${e.bird}', _kGlow, delay: _motion.duration);
        case ApproachKind.glow:
          _attend.add(e.bird);
          _motion.addEffect('glow:${e.bird}', _kGlow);
      }
    }
  }

  static final Duration _kGlow =
      Duration(microseconds: (kGlowSeconds * 1e6).round());
  static final Duration _kFeather =
      Duration(microseconds: (kFeatherSeconds * 1e6).round());

  /// 下がった鳥の、いまの場所から羽を [count] 枚。**動いてよい間だけ**(「動きを減らす」では出ない)。
  void _dropFeathers(
      String id, int count, GardenSceneData scene, double scale) {
    final at = _placed[id];
    final foot = _motion.shown('bird:$id');
    if (at == null || foot == null) return;
    PerchedBird? bird;
    for (final b in widget.birds) {
      if (b.id == id) bird = b;
    }
    if (bird == null) return;
    final perch = scene.perches[at];
    final dot = perchDotPhysical(perch.dot, scale);
    final bx = boxAt(foot.dx.round(), foot.dy.round(),
        bird.dots ?? kChibiFallback, dot);
    final color = featherColor(bird.data);
    for (var i = 0; i < count; i++) {
      final key = 'feather:${_featherSeq++}';
      if (!_motion.addEffect(key, _kFeather)) continue;
      _feathers[key] = _Feather(
        origin: Offset(bx.left + bx.width * (i == 0 ? 0.42 : 0.62),
            bx.top + bx.height * 0.5),
        dot: dot,
        dots: i == 0 ? 2 : 1,
        color: color,
        phase: i * 1.9,
        drift: i == 0 ? -1 : 1,
        d: perch.d - 0.01,
      );
    }
  }

  Widget _creatures(GardenSceneData scene, double w, double dpr) {
    final scale = sceneScale(scene, w, dpr);
    final rescaled = _lastScale != null && _lastScale != scale;
    _lastScale = scale;
    final perches = scene.perches;

    // ── 試作(案B): 元に戻した → 全員を跳ばずにその場で。起きたことを見え方に ──
    final ap = widget.approach;
    var instantAll = false;
    if (ap != null) {
      if (ap.epoch != _seenEpoch) {
        instantAll = _seenEpoch != null;
        _seenEpoch = ap.epoch;
        _attend.clear();
        _feathers.clear();
        _motion.clearEffects();
      }
      _takeApproachEvents(ap, scene, scale);
      _feathers.removeWhere((k, _) => !_motion.hasEffect(k));
    }

    // ── 置き場所(純粋な関数。動いた鳥だけ選び直す)──
    final before = _placed;
    _placed = placeBirds(
      scene: scene,
      scale: scale,
      birds: [
        for (final b in widget.birds)
          SceneBird(b.id, _tierOf(b), b.dots ?? kChibiFallback,
              _pos.putIfAbsent(b.id, () => _rng.nextDouble())),
      ],
      previous: before,
      reroll: _reroll,
      bound: widget.bound,
    );
    _reroll.clear();

    final keep = <String>{};
    final birdFoot = <String, String>{};
    for (final b in widget.birds) {
      final at = _placed[b.id];
      if (at == null) continue;
      final key = 'bird:${b.id}';
      keep.add(key);
      birdFoot[b.id] = key;
      final prev = before[b.id];
      if (prev != null && prev != at && !rescaled && !instantAll) {
        _hopFrom[b.id] = prev;
      }
      final f = footPhysical(perches[at].x, perches[at].y, scale);
      final from = _motion.shown(key);
      final dist = from == null
          ? 0.0
          : (Offset(f.x.toDouble(), f.y.toDouble()) - from).distance;
      // 少し弧を描いて跳ぶ(跳ぶ距離の15%だけ上へふくらむ)。
      _motion.place(key, Offset(f.x.toDouble(), f.y.toDouble()),
          arc: dist * 0.15, instant: rescaled || instantAll);
    }
    if (instantAll) _hopFrom.clear();
    _hopFrom.removeWhere((id, _) => !_placed.containsKey(id));

    // ── リスとタカ(feeder_chain が「いる」と言うときだけ。絵の anchors の場所)──
    // ふだんは squirrel / hawk、驚かせているときは squirrel_near / hawk_near へ移る(設計 §5)。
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
    _motion.forgetExcept(keep);

    // 鳥・リス・タカは、移る間だけ毎秒30回まで描き直す(絵は描き直さない)。
    return ListenableBuilder(
      listenable: _motion,
      builder: (context, _) {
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
        for (final b in widget.birds) {
          final at = _placed[b.id];
          if (at == null) continue;
          final key = birdFoot[b.id]!;
          final foot = _motion.shown(key)!;
          final p = _motion.progress(key);
          final moving = _motion.isMoving(key);
          // 半分を過ぎたら行き先のドットの大きさ。
          final shownAt = (p < 0.5 && moving) ? (_hopFrom[b.id] ?? at) : at;
          final perch = perches[shownAt];
          final size = b.dots ?? kChibiFallback;
          final dotPx = perchDotPhysical(perch.dot, scale);
          final bx = boxAt(foot.dx.round(), foot.dy.round(), size, dotPx);
          final ws = <Widget>[];
          // 試作(案B): 寄ってきた・なじみの鳥の**後ろ**の、やわらかい光(鳥のドットはぼかさない)。
          final glow = _motion.effectProgress('glow:${b.id}');
          if (glow != null) {
            final diam = bx.width * 1.5;
            final cx = bx.left + bx.width / 2, cy = bx.top + bx.height / 2;
            ws.add(Positioned(
              key: ValueKey('glow_${b.id}'),
              left: (cx - diam / 2) / dpr,
              top: (cy - diam / 2) / dpr,
              width: diam / dpr,
              height: diam / dpr,
              child: IgnorePointer(
                  child: CustomPaint(painter: _GlowPainter(glow))),
            ));
          }
          // 影: 平らな面の上にとまっているときだけ(枝の上・跳んでいる間は描かない)。
          final rest = perches[at];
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
              child: const IgnorePointer(
                  child: CustomPaint(painter: _ShadowPainter())),
            ));
          }
          // こちら(画面の真ん中)を向く = 行き先が真ん中より右なら左向きに(試作。ふだんは今のまま)。
          final restFoot = footPhysical(rest.x, rest.y, scale);
          final flip = _attend.contains(b.id)
              ? restFoot.x > w * dpr / 2
              : (_flip[b.id] ?? false);
          ws.add(_bird(b, bx, dpr, scene, tier: _tierOf(b), flip: flip));
          layers.add((d: perch.d, ws: ws));
        }
        // 試作(案B): 下がった鳥の羽。揺れながら落ちて消える(触れない・数えない・残らない)。
        for (final e in _feathers.entries) {
          final fp = _motion.effectProgress(e.key);
          if (fp == null) continue;
          final f = e.value;
          final at = f.at(fp);
          layers.add((
            d: f.d,
            ws: [
              Positioned(
                key: ValueKey('scene_${e.key}'),
                left: at.dx / dpr,
                top: at.dy / dpr,
                width: f.dot / dpr,
                height: f.dot * f.dots / dpr,
                child: IgnorePointer(
                    child: CustomPaint(painter: _FeatherPainter(f.color))),
              ),
            ]
          ));
        }
        // 遠い鳥から描く(手前の鳥が上に来る)。
        layers.sort((x, y) => y.d.compareTo(x.d));
        return Stack(
          clipBehavior: Clip.none,
          children: [for (final l in layers) ...l.ws],
        );
      },
    );
  }

  /// 鳥1羽。[tier] はいまの段(空気の色に使う)、[flip] は左向きにするか。
  Widget _bird(PerchedBird b, BirdBox bx, double dpr, GardenSceneData scene,
      {required String tier, required bool flip}) {
    final dot = bx.dot / dpr;
    final size = b.dots ?? kChibiFallback;
    // 奥行きは空気の色で(半透明にしない。B10)。
    final air = airTintStrength(tier);
    final tint = air > 0 ? scene.air.withValues(alpha: air) : null;
    final art = b.chibi != null
        ? ChibiImage(b.chibi!,
            key: ValueKey('perch_img_${b.id}'),
            size: size,
            dot: dot,
            tint: tint)
        // 絵が無い種は、その鳥の色をした小鳥のかたちで代える。
        : SizedBox(
            key: ValueKey('perch_img_${b.id}'),
            width: size.w * dot,
            height: size.h * dot,
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                  tint ?? Colors.transparent, BlendMode.srcATop),
              child: Center(child: BirdMark.forBird(b.data, size: size.h * dot)),
            ),
          );
    return Positioned(
      left: bx.left / dpr,
      top: bx.top / dpr,
      child: GestureDetector(
        // 試験から1羽ずつ拾えるようにする(重なっていないことを見るため)
        key: ValueKey('perch_${b.id}'),
        // つつくと、同じ段の別の空いた場所へ跳ぶ。急かす仕掛けではなく、ただの反応。
        // 「動きを減らす」のときは跳ねずに、その場で向きだけ変える(D5)。
        // 試作(案B)があるときは、先に知らせる。段を移ったなら(つつきすぎて下がった等)
        // 横には跳ばず、作り直しでその段へ跳ぶ(「動きを減らす」ではその場で置く)。
        onTap: () {
          final ap = widget.approach;
          final r = ap?.poke(b.id);
          setState(() {
            if (r != null && r.pokedMoved) return;
            if (ap != null) _attend.remove(b.id);
            if (_motion.gate.reduceMotion) {
              _flip[b.id] = !(_flip[b.id] ?? false);
            } else {
              _pos[b.id] = _rng.nextDouble();
              _reroll.add(b.id);
            }
          });
        },
        child: Transform.flip(
          key: ValueKey('perch_flip_${b.id}'),
          flipX: flip,
          child: art,
        ),
      ),
    );
  }
}

/// 羽の色 = その鳥の色(`birds.json` の `color`)。無ければ淡い灰。
Color featherColor(Map<String, dynamic>? data) {
  final c = '${data?['color'] ?? ''}';
  final h = c.startsWith('#') ? c.substring(1) : c;
  final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
  return v == null ? const Color(0xFFB8B4AA) : Color(0xFF000000 | v);
}

/// 落ちる羽1枚(試作)。位置は物理pxで、物理pxの整数にそろえる。
class _Feather {
  /// 落ち始めの左上(物理px)。
  final Offset origin;

  /// 1ドットの物理px(その場所の1ドット)。
  final int dot;

  /// 縦のドット数(1〜2)。
  final int dots;
  final Color color;

  /// 揺れのずれ(ラジアン)と、横へ流れる向き(−1 / 1)。
  final double phase;
  final double drift;

  /// 描く順(遠いものから)。
  final double d;

  const _Feather({
    required this.origin,
    required this.dot,
    required this.dots,
    required this.color,
    required this.phase,
    required this.drift,
    required this.d,
  });

  /// 進み具合 [p](0〜1)のときの左上。ゆっくり落ち始め、左右に揺れる。
  Offset at(double p) {
    final fall = dot * 12.0 * p * (0.55 + 0.45 * p);
    final sway = dot * 1.6 * sin(2 * pi * 1.25 * p + phase);
    return Offset((origin.dx + drift * dot * 2 * p + sway).roundToDouble(),
        (origin.dy + fall).roundToDouble());
  }
}

/// 羽(その鳥の色の、1〜2ドット)。ぼかさない。
class _FeatherPainter extends CustomPainter {
  final Color color;
  const _FeatherPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FeatherPainter old) => old.color != color;
}

/// 鳥の後ろの、やわらかい光(試作)。ぼかした明るい丸。1.2秒で ふっと点いて消える。
/// **半透明の widget は使わない**(絵の色に重ねて描くだけ。鳥の不透明は崩さない。B10)。
class _GlowPainter extends CustomPainter {
  /// 0〜1。
  final double p;
  const _GlowPainter(this.p);

  static const Color _light = Color(0xFFFFF3C8);

  @override
  void paint(Canvas canvas, Size size) {
    final a = 0.7 * sin(pi * p.clamp(0.0, 1.0));
    if (a <= 0) return;
    // 丸は四角いっぱい(= 鳥の幅の1.5倍)。真ん中は鳥に隠れるので、鳥のまわりに
    // ふちがぼけた明るい輪が見える(中心から外へ、なだらかに消える)。
    final rect = Offset.zero & size;
    canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _light.withValues(alpha: a),
              _light.withValues(alpha: a * 0.8),
              _light.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.6, 1.0],
          ).createShader(rect));
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.p != p;
}

/// 足元の影。ぼかした暗い楕円(絵には描き込まない。設計 §4)。
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(
        Offset.zero & size,
        Paint()
          ..color = kSceneShadow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * 0.25));
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => false;
}
