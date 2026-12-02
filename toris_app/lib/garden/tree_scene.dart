/// 庭の情景 — **アメリカの裏庭**。
///
/// コンセプト: 植生をつくって鳥を呼び、その鳥で朝を迎える。その舞台が
/// 「餌台を置いていそうな裏庭」だと一目で分かること
/// (CEO 2026-08-16「アメリカの庭のバックヤードの Feeder をおいていそうな感じ」)。
///
/// 奥から手前へ:
///   空 → 家の端 → 木(3層の枝)→ 餌台 → 植えたもの → 芝生
///
/// フェンスは**置かない**(CEO 2026-08-16「フェンス要らない」)。
/// 植えたものは**チップと同じアイコンをそのまま**置く(同「なんかアイコンと
/// 同じとかでいい」)。形と色を描き分ける版は作ったが、要らないと判断された。
///
/// **鳥は木の枝に止まり、枝を移って近づいてくる。** 枝の3層はそのまま
/// 「近さ」(b1 が手前)で、会った回数で決まる(`radio.py` の _obs_to_depth)。
/// つつくと跳ねるのもそのまま(CEO「ぴょんぴょん飛ぶのはいい感じ」)。
///
/// **餌台・リス・タカは選択とそのまま連動する**(`feeder_chain`)。
/// 開放型を置けば 🐿️ が餌台の下に現れ、リスが 🦅 を呼ぶ。
/// かご型に替えれば両方消える。文字で説明せず、絵で見せる。
/// **動物と植物は絵文字**。塗りで描くと、小さいと潰れ、大きいと鳥と紛れた。
///
/// ## 枝の鳥は**ちびドット**(2026-11-29 ドット絵の戦略 C・仕様 §1-2・§3-7)
/// 1ドット = round(2 × 端末の倍率) **物理px**(Pixel 6a は5px)。拡大は整数倍・最近傍だけ。
/// 位置もドットの格子にそろえ、情景ごと物理pxにそろえて描く([PixelSnap])。
/// **奥行きは大きさで出さない**(整数倍が崩れるため)。位置(枝の高さ・枝の太さ)と
/// **空気の色**(奥10%・中5%・手前0%、空の地平の色に寄せる)で出す。**半透明にしない**。
/// 席は**鳥ごとの絵の幅で**割る(大きい鳥は1.2倍・1.4倍の枠)。
///
/// ## 電池の約束(2026-12-02、仕様 §1-3・§1-4・D5〜D8)
/// 鳥・リス・タカが移る動きは [SceneMotion] が刻む(**毎秒30回まで**、鳥はドットの格子のまま)。
/// 動くのは **アプリが前面・庭のタブが選ばれている・庭の絵が画面に見えている** 間だけ。
/// 見えていない間・「動きを減らす」のときは、移る物をその場で行き先に置く(描き直しを頼まない)。
/// 「動きを減らす」のときにつつくと、跳ねずに**その場で向きだけ変える**(D5)。
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../ui/bird_mark.dart';
import 'chibi.dart';
import 'scene_motion.dart';

class TreeSpec {
  final double branchTop; // 枝の高さ(情景の高さに対する%)
  final double halfWidth; // 枝の張り出し(幅に対する%、幹から左右へ)
  final double trunkW; // 幹の太さ(px)
  final double branchH; // 枝の厚み(px)
  final double canopy; // 樹冠の径(px)
  final double opacity;
  final String depth;
  const TreeSpec(this.branchTop, this.halfWidth, this.trunkW, this.branchH,
      this.canopy, this.opacity, this.depth);
}

/// 奥 → 手前。木は1本で、枝が3段。
/// 枝の張り出し(halfWidth)は**滞在の上限4羽が重ならない幅**が要る。
/// 木を右に寄せたときに奥の枝を狭くしすぎ、4羽で重なって試験に落ちた。
/// 変えるときは `test/tree_scene_test.dart` を必ず走らせること。
///
/// 2026-11-29 奥 26%→31%・中 30%→32%(仕様 §3-7)。ちびドットは奥でも小さくしないので、
/// 儀式の始まり(全員が奥の枝)に大きい鳥4羽が並んでも、庭の幅320で重ならない幅
/// (奥: 2×(99.2−7)=184.4論理px ≥ 京都の幅の広い4種 94ドット≒179論理px)。
/// 上ほど短い木の形(31 < 32 < 34)は保つ。opacity は木の絵の濃さで、鳥には使わない。
const List<TreeSpec> kTreeSpecs = [
  TreeSpec(30, 31, 14, 6, 78, 0.70, 'b3'), // 奥の枝
  TreeSpec(44, 32, 19, 9, 102, 0.86, 'b2'),
  TreeSpec(58, 34, 26, 12, 130, 1.00, 'b1'), // 手前の枝
];

/// 幹の位置(幅に対する%)。左に餌台、**右端はタカの席**として空ける。
/// 右に寄せすぎると、右上のタカが奥の枝と重なって「大きい鳥」にしか
/// 見えなくなる(実際にそうなった)。
const double kTrunkX = 55.0;

/// 情景の高さ(px)。裏庭にしたぶん、以前(195)より高い。
const double kSceneHeight = 260;

/// 地面の上端(情景の高さに対する%)。ここから下が芝生。
const double kGroundTop = 76.0;

const Color _kSky = Color(0xFFE3EFF4);
const Color _kSkyLow = Color(0xFFF2F6E8);
const Color _kLawn = Color(0xFF8FB56A);
const Color _kLawnDark = Color(0xFF83AA61);
const Color _kHouse = Color(0xFFE9E2D5);
const Color _kRoof = Color(0xFF9A7F6A);
const Color _kLeaf = Color(0xFF9CBF8A);
const Color _kBranch = Color(0xFF7A6A55);

/// 空の地平の色(空のグラデーションの下端)。奥行きの「空気の色」はこれに寄せる。
/// いまは昼の色だけ(本物の太陽 B が入ったら、そのときの地平の色を渡す)。
const Color kSkyHorizon = _kSkyLow;

/// 枝にとまっている鳥。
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

class TreeScene extends StatefulWidget {
  final List<PerchedBird> birds;

  /// 植えたもののアイコン(`plants.json` の icon)。芝から**少し立ち上げて**置く。
  final List<String> plants;

  /// 置いている餌台。`feeder_open` / `feeder_cage` / null。
  final String? feeder;

  /// 餌台に来ている動物が居るか(リスを描く)。
  final bool hasSquirrel;

  /// 猛禽が居るか(空にタカを描く)。
  final bool hasRaptor;

  /// この土地でいちばん絵の幅が広い4種の幅の合計(ドット)。
  /// この4羽が1本の枝に並んでも重ならないように、ドットの大きさを決める
  /// (ふつうの幅の端末では効かない。とても狭い画面のときだけ、1ドットを小さくする)。
  final int reserveDots;

  /// いま驚かされているか。'squirrel' / 'hawk' / null。
  ///
  /// CEO 2026-08-18「リスや鷹が木に近づいて、鳥が逃げていくアクション」。
  /// **鳥が下がるのは儀式側の仕事**(`Ritual._hop`)で、ここは
  /// 「近づいてくる絵」だけを受け持つ。両方をここでやると、絵と記録が
  /// ずれる(絵では逃げているのに数字は近づいたまま、になりうる)。
  final String? scare;

  const TreeScene({
    super.key,
    required this.birds,
    this.scare,
    this.plants = const [],
    this.feeder,
    this.hasSquirrel = false,
    this.hasRaptor = false,
    this.reserveDots = 0,
  });

  @override
  State<TreeScene> createState() => _TreeSceneState();
}

class _TreeSceneState extends State<TreeScene> with WidgetsBindingObserver {
  /// 鳥ごとの、席の中でのゆらぎ(0〜1)。つつくと引き直す。
  final Map<String, double> _pos = {};

  /// 「動きを減らす」のときに、つついて向きを変えた鳥(左右を反転して描く)。
  final Map<String, bool> _flip = {};
  final Random _rng = Random();

  /// 鳥・リス・タカの移動(毎秒30回まで。見えていない間は動かさない)。
  final SceneMotion _motion = SceneMotion();

  /// 庭の絵が入っているスクロール(画面から外れたら止めるため)。
  ScrollPosition? _scroll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnScreen());
  }

  void _setGate(MotionGate g) {
    if (_motion.updateGate(g) && mounted) setState(() {});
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
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final children = <Widget>[
        // 裏庭そのもの(空・家・木・餌台・芝生・リス・タカ)
        Positioned.fill(
          child: CustomPaint(
            painter: _BackyardPainter(
              feeder: widget.feeder,
              hasSquirrel: widget.hasSquirrel,
              hasRaptor: widget.hasRaptor,
            ),
          ),
        ),
      ];

      // 植えたものを、地面にアイコンのまま並べる。
      // **重ならない間隔**で置く(鳥と同じ理由。詰めると何が生えているか
      // 分からなくなる)。手前・奥に振って、平らに見えないようにする。
      if (widget.plants.isNotEmpty) {
        const iconSize = 30.0;
        final ground = kGroundTop / 100 * kSceneHeight;
        final from = widget.feeder != null ? w * 0.30 : w * 0.20;
        // 絵文字は指定より横に広い。右端で切れないよう余白を多めに取る。
        final to = w - iconSize * 1.4;
        final span = (to - from - iconSize).clamp(0.0, w);
        final step = widget.plants.length == 1
            ? 0.0
            : span / (widget.plants.length - 1);
        for (var i = 0; i < widget.plants.length; i++) {
          // **茎で少し持ち上げる**(CEO 2026-08-20「今地面に置いている感じに
          // なっていて、少しだけ高さほしい」)。絵文字だけだと芝に転がって
          // 見えて、植わっている感じにならなかった。
          //
          // 長さは一定にしない。同じ丈で並ぶと生垣のように見える。
          // ⚠️ **芝より濃く、長めに。** 最初 3px・11〜21px・芝と同系色で
          // 描いたら、実機では**まったく見えなかった**(2026-08-20)。
          // 茎は芝の上に重なるので、明度差が無いと存在しないのと同じ。
          final stem = 20.0 + (i % 3) * 7.0;
          // 足元は今までと同じ場所。**伸びた分だけ上に置き直す**ので、
          // 並びの奥行き(手前・奥の振り分け)は変わらない。
          final base = ground +
              (kSceneHeight - ground) * (i.isEven ? 0.10 : 0.46) -
              iconSize * 0.2;
          children.add(Positioned(
            left: from + step * i,
            top: base - stem,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.plants[i],
                    style: const TextStyle(fontSize: iconSize)),
                Container(
                  width: 4,
                  height: stem,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3F6B2E),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ));
        }
      }

      // リスとタカは**絵文字**で置く(CEO 2026-08-16「リス 鷹は絵文字のを
      // 庭に入れれないか」)。塗りで描いた版もあったが、小さくすると潰れ、
      // 大きくすると枝の鳥と紛れた。絵文字なら小さくても何か分かる。
      // 驚かせている間は**木に寄る**。終われば元の場所へ戻る。
      // 動きは [SceneMotion](毎秒30回まで。見えていない間は飛んで置く)。
      final scared = widget.scare;
      final animals = <Widget Function()>[];
      final keep = <String>{};
      if (widget.feeder != null && widget.hasSquirrel) {
        final near = scared == 'squirrel';
        keep.add('squirrel');
        _motion.place(
            'squirrel',
            Offset(near ? w * 0.42 : w * 0.20,
                kGroundTop / 100 * kSceneHeight - (near ? 34 : 6)));
        animals.add(() {
          final at = _motion.shown('squirrel')!;
          return Positioned(
            key: const ValueKey('scene_squirrel'),
            left: at.dx,
            top: at.dy,
            child: Text('🐿️', style: TextStyle(fontSize: near ? 34 : 26)),
          );
        });
      }
      if (widget.hasRaptor) {
        // 空の右上。枝の届かないところ(重なると「大きい鳥」に見える)。
        // 位置は右端からの距離で持つ(前と同じ置き方)。
        final near = scared == 'hawk';
        keep.add('hawk');
        _motion.place(
            'hawk',
            Offset(near ? w * 0.34 : w * 0.05,
                near ? kSceneHeight * 0.20 : kSceneHeight * 0.06));
        animals.add(() {
          final at = _motion.shown('hawk')!;
          return Positioned(
            key: const ValueKey('scene_hawk'),
            right: at.dx,
            top: at.dy,
            child: Text('🦅', style: TextStyle(fontSize: near ? 40 : 24)),
          );
        });
      }

      // 鳥を枝に置く。
      //
      // **同じ枝の鳥は重ねない。** 以前は位置を鳥ごとの乱数で決めていたため、
      // たまたま近い値を引くと2羽が重なって、どちらも読めなくなっていた
      // (実機で Blue Jay と Song Sparrow が重なった)。
      // 枝の使える幅を**ドットで**割って席にする([layoutPerches])。
      //
      // ⚠️ **席は枝ごとではなく、全羽で1列に配る**(2026-11-03)。
      // 前は「その枝に何羽いるか」で席を割っていたので、1羽が枝を移ると
      // **移った先と元の枝の鳥まで横にずれた**。1羽が跳ぶたびに2〜3羽が
      // 動いて見え、CEO の「全部同じタイミングで動いている」の正体だった。
      // 全羽の並びで席を決めれば、跳んだ1羽しか動かない(席が違うので重ならない)。
      final layout = layoutPerches(
        width: w,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        reserveDots: widget.reserveDots,
        birds: [
          for (final b in widget.birds)
            PerchInput(b.id, b.depth, b.dots ?? kChibiFallback,
                _pos.putIfAbsent(b.id, () => _rng.nextDouble())),
        ],
      );
      final dot = layout.dot;

      final perched = <Widget Function()>[];
      for (final b in widget.birds) {
        final spot = layout.spots[b.id]!;
        // 行き先(ドット)。移る間はドットの格子のまま、毎秒30回まで刻む。
        final key = 'bird:${b.id}';
        keep.add(key);
        _motion.place(key, Offset(spot.x.toDouble(), spot.y.toDouble()));
        // 奥行きは空気の色で(半透明にしない。B14)。
        final air = airTintStrength(b.depth);
        final tint = air > 0 ? kSkyHorizon.withValues(alpha: air) : null;
        final art = b.chibi != null
            ? ChibiImage(b.chibi!,
                key: ValueKey('perch_img_${b.id}'),
                size: spot.dots,
                dot: dot,
                tint: tint)
            // 絵が無い種は、その鳥の色をした小鳥のかたちで代える。
            // (以前は Flutter のマスコットが出ていた)
            : SizedBox(
                key: ValueKey('perch_img_${b.id}'),
                width: spot.dots.w * dot,
                height: spot.dots.h * dot,
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                      tint ?? Colors.transparent, BlendMode.srcATop),
                  child: Center(
                      child: BirdMark.forBird(b.data, size: spot.dots.h * dot)),
                ),
              );

        perched.add(() {
          final at = _motion.shown(key)!;
          return Positioned(
            top: at.dy * dot,
            left: at.dx * dot,
            child: GestureDetector(
              // 試験から1羽ずつ拾えるようにする(重なっていないことを見るため)
              key: ValueKey('perch_${b.id}'),
              // つついて跳ねさせる。急かす仕掛けではなく、ただの反応。
              // 「動きを減らす」のときは跳ねずに、その場で向きだけ変える(D5)。
              onTap: () => setState(() {
                if (_motion.gate.reduceMotion) {
                  _flip[b.id] = !(_flip[b.id] ?? false);
                } else {
                  _pos[b.id] = _rng.nextDouble();
                }
              }),
              child: Transform.flip(
                key: ValueKey('perch_flip_${b.id}'),
                flipX: _flip[b.id] ?? false,
                child: art,
              ),
            ),
          );
        });
      }
      _motion.forgetExcept(keep);

      // リス・タカ・鳥は、移る間だけ毎秒30回まで描き直す(ほかの絵は描き直さない)。
      children.add(Positioned.fill(
        child: ListenableBuilder(
          listenable: _motion,
          builder: (context, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              for (final a in animals) a(),
              for (final p in perched) p(),
            ],
          ),
        ),
      ));

      return SizedBox(
        height: kSceneHeight,
        // 情景ごと物理pxにそろえる(庭の原点 20論理px は Pixel 6a で 52.5物理px と半端)。
        child: PixelSnap(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(children: children),
          ),
        ),
      );
    });
  }
}

/// その枝の、鳥が止まれる区間(幹の左側・右側)。絵と鳥の配置で同じものを使う。
List<List<double>> branchSegments(TreeSpec t, double w) {
  final trunk = kTrunkX / 100 * w;
  final reach = t.halfWidth / 100 * w;
  final half = t.trunkW / 2;
  return [
    [trunk - reach, trunk - half],
    [trunk + half, trunk + reach],
  ];
}

/// 並べ方の計算に渡す1羽。
class PerchInput {
  final String id;
  final String depth;

  /// 絵の大きさ(ドット)。
  final ChibiSize dots;

  /// 席の中でのゆらぎ(0〜1)。つつくと引き直す。
  final double jitter;
  const PerchInput(this.id, this.depth, this.dots, this.jitter);
}

/// 1羽の置き場所。**ドット単位**で、情景の左上から。
class PerchSpot {
  final int x;
  final int y;
  final ChibiSize dots;
  const PerchSpot(this.x, this.y, this.dots);
}

class PerchLayout {
  /// 1ドットの物理px(ふつうは round(2 × 端末の倍率))。
  final int dotPhysical;

  /// 1ドットの論理px。
  final double dot;
  final Map<String, PerchSpot> spots;
  const PerchLayout(this.dotPhysical, this.dot, this.spots);
}

/// その枝の、鳥が止まれる区間(幹の左側・右側)を**ドット**で。
/// 情景の左端を0として、ドットの格子に内側へ丸める。
List<(int, int)> branchDotSegments(TreeSpec t, double w, double dot) {
  const eps = 1e-9;
  return [
    for (final seg in branchSegments(t, w))
      ((seg[0] / dot - eps).ceil(), (seg[1] / dot + eps).floor()),
  ];
}

/// その枝に並べられる幅(ドット。幹の左右の合計)。
int branchDots(TreeSpec t, double w, double dot) => branchDotSegments(t, w, dot)
    .fold(0, (a, s) => a + max(0, s.$2 - s.$1));

/// 枝の鳥の並べ方。**純粋な関数**(試験から幅と倍率を変えて回す)。
///
/// 1. 1ドット = round(2 × 端末の倍率) 物理px。いちばん短い枝に
///    max([reserveDots], 来ている鳥の幅の合計) が並ばないとき(とても狭い画面)だけ、
///    1物理pxずつ小さくする(整数のまま)。
/// 2. 席は**全羽で1列**(ID 順)。席の長さは「その鳥の絵の幅 + 余りの等分」。
///    同じ枝の鳥は席が別なので重ならない。1羽が枝を移っても、ほかの鳥の席は変わらない。
/// 3. 足(絵のいちばん下の行)を枝の厚みの真ん中にそろえる。
PerchLayout layoutPerches({
  required double width,
  required double devicePixelRatio,
  required List<PerchInput> birds,
  int reserveDots = 0,
}) {
  final sorted = [...birds]..sort((a, b) => a.id.compareTo(b.id));
  final total = sorted.fold(0, (a, b) => a + b.dots.w);
  final need = max(reserveDots, total);
  var px = gardenDotPhysical(devicePixelRatio);
  int shortest(double dot) =>
      kTreeSpecs.map((t) => branchDots(t, width, dot)).reduce(min);
  while (px > 1 && shortest(px / devicePixelRatio) < need) {
    px -= 1;
  }
  final dot = px / devicePixelRatio;
  final n = sorted.length;
  final spots = <String, PerchSpot>{};
  for (final b in sorted) {
    final spec = kTreeSpecs.firstWhere((t) => t.depth == b.depth,
        orElse: () => kTreeSpecs.first);
    final segs = branchDotSegments(spec, width, dot);
    final len0 = max(0, segs[0].$2 - segs[0].$1);
    final len1 = max(0, segs[1].$2 - segs[1].$1);
    final slack = max(0, len0 + len1 - total);
    final each = slack ~/ n;
    var start = 0;
    for (final o in sorted) {
      if (o.id == b.id) break;
      start += o.dots.w + each;
    }
    final at = start + (b.jitter.clamp(0.0, 1.0) * each).round();
    var x = at < len0 ? segs[0].$1 + at : segs[1].$1 + (at - len0);
    // とても狭くて収まらないときでも、情景の外には出さない。
    x = x.clamp(0, max(0, (width / dot).floor() - b.dots.w));
    final feet =
        ((spec.branchTop / 100 * kSceneHeight + spec.branchH / 2) / dot).round();
    spots[b.id] = PerchSpot(x, feet - b.dots.h, b.dots);
  }
  return PerchLayout(px, dot, spots);
}

/// 裏庭を描く。奥から手前へ順番に。
class _BackyardPainter extends CustomPainter {
  final String? feeder;
  final bool hasSquirrel;
  final bool hasRaptor;
  const _BackyardPainter({
    required this.feeder,
    required this.hasSquirrel,
    required this.hasRaptor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ground = kGroundTop / 100 * h;

    // ── 空 ──
    canvas.drawRect(
        Rect.fromLTWH(0, 0, w, ground),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_kSky, _kSkyLow],
          ).createShader(Rect.fromLTWH(0, 0, w, ground)));

    // ── 家の端(左) ──
    // 全部は描かない。**角だけ**見せて「自分の家の裏」だと伝える。
    final houseW = w * 0.15;
    final eaves = h * 0.08;
    canvas.drawRect(Rect.fromLTWH(0, eaves, houseW, ground - eaves),
        Paint()..color = _kHouse);
    canvas.drawRect(Rect.fromLTWH(0, eaves, houseW, h * 0.035),
        Paint()..color = _kRoof);
    final win =
        Rect.fromLTWH(houseW * 0.24, eaves + h * 0.09, houseW * 0.52, h * 0.12);
    canvas.drawRRect(RRect.fromRectAndRadius(win, const Radius.circular(2)),
        Paint()..color = const Color(0xFFC6D6DA));
    canvas.drawLine(
        Offset(win.center.dx, win.top),
        Offset(win.center.dx, win.bottom),
        Paint()
          ..color = _kHouse
          ..strokeWidth = 2);

    // ── 芝生 ──
    canvas.drawRect(
        Rect.fromLTWH(0, ground, w, h - ground), Paint()..color = _kLawn);
    for (var i = 0; i < 3; i++) {
      canvas.drawRect(
          Rect.fromLTWH(
              0, ground + (h - ground) * (i * 2 + 1) / 6, w, (h - ground) / 12),
          Paint()..color = _kLawnDark);
    }

    // ── 木(奥の枝から手前へ) ──
    final trunkX = kTrunkX / 100 * w;
    for (final t in kTreeSpecs) {
      final topPx = t.branchTop / 100 * h;
      canvas.drawCircle(Offset(trunkX, topPx - t.canopy * 0.30), t.canopy / 2,
          Paint()..color = _kLeaf.withValues(alpha: t.opacity * 0.9));
      for (final seg in branchSegments(t, w)) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(
                    seg[0], topPx, (seg[1] - seg[0]).clamp(0, w), t.branchH),
                Radius.circular(t.branchH / 2)),
            Paint()..color = _kBranch.withValues(alpha: t.opacity));
      }
      canvas.drawRect(
          Rect.fromLTWH(trunkX - t.trunkW / 2, topPx, t.trunkW, ground - topPx),
          Paint()..color = _kBranch.withValues(alpha: t.opacity));
    }

    // ── 餌台 ──
    final poleX = w * 0.17;
    if (feeder != null) {
      final poleTop = h * 0.44;
      canvas.drawRect(
          Rect.fromLTWH(poleX - 3, poleTop, 6, ground + h * 0.06 - poleTop),
          Paint()..color = const Color(0xFF6E6152));
      _paintFeeder(canvas, Offset(poleX, poleTop), h, feeder!);
    }
  }

  /// 餌台。開放型は皿、かご型は筒に金網。
  void _paintFeeder(Canvas canvas, Offset top, double h, String kind) {
    final roof = Paint()..color = const Color(0xFF6E5638);
    final s = h * 0.12;

    if (kind == 'feeder_cage') {
      // 筒 + 金網。リスは中身に届かない。
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(top.dx - s * 0.28, top.dy, s * 0.56, s * 1.10),
              Radius.circular(s * 0.16)),
          Paint()..color = const Color(0xFFCBAE7E));
      final mesh = Paint()
        ..color = const Color(0xFF5E5646)
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke;
      final cage = RRect.fromRectAndRadius(
          Rect.fromLTWH(
              top.dx - s * 0.52, top.dy - s * 0.08, s * 1.04, s * 1.26),
          Radius.circular(s * 0.20));
      canvas.drawRRect(cage, mesh);
      for (var i = 1; i < 4; i++) {
        final x = top.dx - s * 0.52 + s * 1.04 * i / 4;
        canvas.drawLine(
            Offset(x, top.dy - s * 0.08), Offset(x, top.dy + s * 1.18), mesh);
      }
      canvas.drawPath(
          Path()
            ..moveTo(top.dx - s * 0.62, top.dy - s * 0.08)
            ..lineTo(top.dx, top.dy - s * 0.52)
            ..lineTo(top.dx + s * 0.62, top.dy - s * 0.08)
            ..close(),
          roof);
    } else {
      // 開放型。皿に種が見えていて、誰でも来られる。
      canvas.drawRect(
          Rect.fromLTWH(
              top.dx - s * 0.62, top.dy + s * 0.42, s * 1.24, s * 0.32),
          Paint()..color = const Color(0xFF8B6F4E));
      canvas.drawRect(
          Rect.fromLTWH(
              top.dx - s * 0.50, top.dy + s * 0.26, s * 1.00, s * 0.18),
          Paint()..color = const Color(0xFFD8BE86)); // 種
      canvas.drawPath(
          Path()
            ..moveTo(top.dx - s * 0.72, top.dy + s * 0.22)
            ..lineTo(top.dx, top.dy - s * 0.30)
            ..lineTo(top.dx + s * 0.72, top.dy + s * 0.22)
            ..close(),
          roof);
    }
  }

  @override
  bool shouldRepaint(_BackyardPainter old) =>
      old.feeder != feeder ||
      old.hasSquirrel != hasSquirrel ||
      old.hasRaptor != hasRaptor;
}
