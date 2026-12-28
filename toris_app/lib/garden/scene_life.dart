/// 庭のちびドットの**生命感**(issue #47、設計
/// `docs/team/proposals/2026-12-27_出会いの再設計と鳥の生命感_設計.md`)。
///
/// **新しい絵は描かない。** いまある静止画1枚を、**1ドット単位のずれ**だけで動かす
/// (とまる=呼吸、つつく、羽づくろい、見まわす、歌う、幹をのぼる、ホバリング、
/// 驚いて飛び立つ→戻る)。ずれは必ずドットの整数倍なので、ドットの格子から外れない
/// (`chibi.dart` の決まり: 最近傍の整数倍・回転なし)。
///
/// ## 種らしさ
/// 種ごとに**5つの移動アーキタイプ**のどれかと、少数のパラメータ(動きの間隔・つつく/歌う/
/// 見まわす/羽づくろいの重み)を持つ。アーキタイプは**分類(属・科)として確かな動きだけ**
/// (キツツキ類は幹にとまる、ハチドリは空中で止まる、サギ・カワセミは水辺、ほか地面で採食する鳥)。
/// 「この種はこう歩く」と**データの裏づけの無い個別の主張はしない**(原則4。2026-09-22 の
/// `HopStyle` と同じ考え方)。置き場所(生態的に正しいゾーン)は `PerchHops` がそのまま決める。
/// ここは**その場で**のそぶりだけ。
///
/// ## 電池
/// 時計は [TreeScene] が持つ。**[MotionGate] が「動いてよい」のときだけ**、約8回/秒で回し、
/// 姿勢(ずれ)が変わった鳥がいたときだけ描き直す([SceneMotion.tick] の毎秒30回の上限より十分少ない)。
/// 見えていない・「動きを減らす」ときは時計を止め、姿勢は全部ゼロ(元の位置)。
library;

import 'dart:math' show max, min, pi, sin;

/// 移動アーキタイプ。
enum LifeArchetype { ground, perch, trunk, hover, water }

/// 1種ぶんのパラメータ。重みは相対(合計で割って使う)。
class LifeParams {
  final LifeArchetype archetype;

  /// 1つのそぶりの枠の長さ(秒)。短いほど忙しい。
  final double slot;

  /// そぶりの重み: つつく・羽づくろい・見まわす・歌う・ホップ/のぼり・じっと。
  final double peck, preen, look, sing, move, rest;

  /// 驚いたときに飛び立っている長さ(秒)。警戒心(`wariness`)が高いほど長い。
  final double flushSeconds;

  const LifeParams(this.archetype,
      {this.slot = 4.0,
      this.peck = 1,
      this.preen = 1,
      this.look = 1,
      this.sing = 1,
      this.move = 0,
      this.rest = 2,
      this.flushSeconds = 2.0});
}

/// アーキタイプの表(43種のうち、確かな分類だけ。ほかは [LifeArchetype.perch])。
const Map<String, LifeArchetype> kArchetypeOf = {
  // 幹にとまる(キツツキ類)
  'downy_woodpecker': LifeArchetype.trunk,
  'pileated_woodpecker': LifeArchetype.trunk,
  'red_bellied_woodpecker': LifeArchetype.trunk,
  'kogera': LifeArchetype.trunk,
  // 空中で止まる(ハチドリ)
  'ruby_throated_hummingbird': LifeArchetype.hover,
  // 水辺(サギ・カワセミ)
  'aosagi': LifeArchetype.water,
  'kawasemi': LifeArchetype.water,
  // 地面で採食する
  'american_robin': LifeArchetype.ground,
  'brown_thrasher': LifeArchetype.ground,
  'mourning_dove': LifeArchetype.ground,
  'kijibato': LifeArchetype.ground,
  'hakusekirei': LifeArchetype.ground,
  'hibari': LifeArchetype.ground,
  'song_sparrow': LifeArchetype.ground,
  'suzume': LifeArchetype.ground,
  'aoji': LifeArchetype.ground,
  'shirohara': LifeArchetype.ground,
};

/// その鳥のパラメータ。[data] は `birds.json` の1種(警戒心 `wariness` だけ読む)。
///
/// [bondTier] は常連さんの**なかよし段**(0〜5。`regulars.dart` の台帳の値をそのまま。issue #83)。
/// 段が高い常連さんは、**そぶりの割合だけ**落ち着く(休む・羽づくろいが増え、つつく・ホップ・歌うが
/// 少し減る)。**来訪・滞在・退去の確率・置き場所には一切触れない**(core も `PerchHops` も読まない)。
/// 0〜2段は今までと全く同じ(段の無い鳥・前の版の絵と同じ動き)。
LifeParams lifeParamsFor(String id, Map<String, dynamic>? data, {int bondTier = 0}) {
  final base = _baseParams(id, data);
  final calm = calmOf(bondTier);
  if (calm <= 0 ||
      base.archetype == LifeArchetype.hover ||
      base.archetype == LifeArchetype.water) {
    return base; // 空中で止まる鳥・水辺の鳥は、もともと落ち着いている/休めない形なので変えない
  }
  return LifeParams(base.archetype,
      slot: base.slot,
      peck: base.peck * (1 - 0.3 * calm),
      preen: base.preen * (1 + 1.0 * calm),
      look: base.look,
      sing: base.sing * (1 - 0.3 * calm),
      move: base.move * (1 - 0.4 * calm),
      rest: base.rest * (1 + 1.0 * calm),
      flushSeconds: base.flushSeconds);
}

/// 「長くいる」の落ち着き(0〜1)。なかよし段 3→1/3、4→2/3、5→1。0〜2段は 0。
double calmOf(int bondTier) => (bondTier - 2).clamp(0, 3) / 3.0;

LifeParams _baseParams(String id, Map<String, dynamic>? data) {
  final a = kArchetypeOf[id] ?? LifeArchetype.perch;
  final w = ((data?['wariness'] as num?) ?? 0.45).toDouble().clamp(0.0, 1.0);
  // 警戒心が高い鳥ほど、見まわす・飛び立っている時間が長く、つつくのは少ない(数字は見た目だけ)。
  final flush = 1.6 + 2.0 * w;
  switch (a) {
    case LifeArchetype.ground:
      return LifeParams(a,
          slot: 3.2, peck: 3, preen: 1, look: 1 + 2 * w, sing: 0.7, move: 2.2,
          rest: 1, flushSeconds: flush);
    case LifeArchetype.perch:
      return LifeParams(a,
          slot: 4.4, peck: 0.6, preen: 1.4, look: 1 + 2 * w, sing: 2, move: 0,
          rest: 2.2, flushSeconds: flush);
    case LifeArchetype.trunk:
      return LifeParams(a,
          slot: 3.6, peck: 3, preen: 0.4, look: 1 + w, sing: 0.5, move: 2.4,
          rest: 0.8, flushSeconds: flush);
    case LifeArchetype.hover:
      return LifeParams(a,
          slot: 5.0, peck: 0, preen: 0, look: 0.5, sing: 0, move: 0,
          rest: 0, flushSeconds: flush);
    case LifeArchetype.water:
      return LifeParams(a,
          slot: 6.5, peck: 0.8, preen: 0.5, look: 1 + w, sing: 0, move: 0,
          rest: 6, flushSeconds: flush);
  }
}

/// ある瞬間の姿勢。**ドット単位**(dx 右が正、dy 下が正)。
class LifePose {
  final int dx;
  final int dy;

  /// 向きを反転して見せるか(見まわす)。
  final bool flip;
  const LifePose({this.dx = 0, this.dy = 0, this.flip = false});

  static const LifePose zero = LifePose();

  @override
  bool operator ==(Object other) =>
      other is LifePose && other.dx == dx && other.dy == dy && other.flip == flip;
  @override
  int get hashCode => Object.hash(dx, dy, flip);
  @override
  String toString() => 'LifePose($dx,$dy${flip ? ',flip' : ''})';
}

/// 決まった乱数(同じ入力なら同じ値。試験のため。0〜1)。
double _h(int a, int b) {
  var x = (a * 73856093) ^ (b * 19349663) ^ 0x5bd1e995;
  x = (x ^ (x >> 13)) * 0x5bd1e995 & 0x7fffffff;
  x = x ^ (x >> 15);
  return (x & 0xffff) / 65536.0;
}

int _seedOf(String id) {
  var s = 17;
  for (final c in id.codeUnits) {
    s = (s * 31 + c) & 0x7fffffff;
  }
  return s;
}

enum _Act { rest, peck, preen, look, sing, move }

_Act _actOf(LifeParams p, int seed, int slotIndex, bool canSing) {
  final ws = <_Act, double>{
    _Act.rest: p.rest,
    _Act.peck: p.peck,
    _Act.preen: p.preen,
    _Act.look: p.look,
    _Act.sing: canSing ? p.sing : 0,
    _Act.move: p.move,
  };
  final total = ws.values.fold<double>(0, (a, b) => a + b);
  if (total <= 0) return _Act.rest;
  var r = _h(seed, slotIndex) * total;
  for (final e in ws.entries) {
    if (r < e.value) return e.key;
    r -= e.value;
  }
  return _Act.rest;
}

/// 時刻 [t](秒)の姿勢。純粋な関数(同じ入力なら同じ姿勢)。
///
/// [singing] が true のあいだ(いま声が鳴っていて、その鳥が近いとき)は、
/// **みんなが同じ拍で**体をはずませる(同時に鳴くとき、動きもそろう)。
/// 鳴いていないときの「歌う」は、くちばしを上げて1ドット背のびするだけの静かな形。
LifePose lifePose(String id, LifeParams p, double t, {bool singing = false}) {
  if (t < 0) t = 0;
  final seed = _seedOf(id);

  // 空中で止まる鳥: 休まずに小さく震える(1ドットの上下 + ゆっくりした横ゆれ)。
  if (p.archetype == LifeArchetype.hover) {
    final tt = t + _h(seed, 1) * 10;
    final dy = const [0, -1, 0, 1][(tt * 9).floor() % 4];
    final dx = sin(2 * pi * tt / 6.0) > 0.6 ? 1 : (sin(2 * pi * tt / 6.0) < -0.6 ? -1 : 0);
    return LifePose(dx: dx, dy: dy);
  }

  // 声が鳴っている間は、みんなの拍で(1ドット上がって戻る。約3.3回/秒)。
  if (singing && p.sing > 0) {
    final beat = (t * 3.3).floor();
    return LifePose(dy: (t * 3.3 - beat) < 0.45 ? -1 : 0);
  }

  // 位相を鳥ごとにずらす(同じ庭の鳥が同じ拍にならない)。
  final off = _h(seed, 2) * p.slot;
  final tt = t + off;
  final slotIndex = (tt / p.slot).floor();
  final u = tt - slotIndex * p.slot; // 枠のなかの秒
  final act = _actOf(p, seed, slotIndex, true);

  // ふだんの呼吸: 3.4秒に1回、0.45秒だけ1ドット沈む(とまっているだけの形)。
  final breathing = ((tt % 3.4) < 0.45) ? 1 : 0;

  switch (act) {
    case _Act.rest:
      return LifePose(dy: breathing);
    case _Act.peck:
      // 2回つつく(頭を下げる=1〜2ドット沈む)。0.2秒ずつ。幹では速く3回。
      final fast = p.archetype == LifeArchetype.trunk;
      final period = fast ? 0.22 : 0.5;
      final n = fast ? 4 : 2;
      if (u < period * n) {
        final k = (u / period) - (u / period).floorToDouble();
        if (k < 0.45) {
          return LifePose(dy: p.archetype == LifeArchetype.ground ? 2 : 1);
        }
      }
      return LifePose(dy: breathing);
    case _Act.preen:
      // 羽づくろい/水浴び相当: 0.55秒、左右に1ドットずつ細かく震える。
      if (u < 0.6) return LifePose(dx: ((u * 16).floor() % 2 == 0) ? 1 : -1);
      return LifePose(dy: breathing);
    case _Act.look:
      // 見まわす・首かしげ相当: 向きを反転して1.2秒。
      if (u > 0.3 && u < 1.5) return LifePose(flip: true, dy: breathing);
      return LifePose(dy: breathing);
    case _Act.sing:
      // 声が鳴っていないときの「歌う」: くちばしを上げる(1ドット背のび)を1.4秒。
      if (u < 1.4) return const LifePose(dy: -1);
      return LifePose(dy: breathing);
    case _Act.move:
      if (p.archetype == LifeArchetype.trunk) {
        // 幹をのぼる: 0.5秒ごとに1ドットのぼって(上へ)、枠の終わりで戻る。
        final steps = min(3, (u / 0.5).floor());
        return LifePose(dy: u < p.slot - 0.4 ? -steps : 0);
      }
      // 地面のホップ: 0.18秒で弧(2ドット上)→ 横に2ドット進んで止まり、枠の終わりで戻る。
      final dir = _h(seed, slotIndex + 99) < 0.5 ? -1 : 1;
      if (u < 0.18) return LifePose(dx: dir, dy: -2);
      if (u < p.slot - 0.4) return LifePose(dx: dir * 2, dy: breathing);
      if (u < p.slot - 0.22) return LifePose(dx: dir, dy: -2);
      return LifePose(dy: breathing);
  }
}

/// 驚いて飛び立ったときの形。[sinceFlush](秒)は驚いてからの経過、[away](秒)は飛んでいる長さ。
///
/// 0〜0.35秒: 上へ(1ドットずつ、最大5ドット)→ 見えなくなる([hidden])。
/// [away] を過ぎたら**戻る**: 上から3ドットぶん降りて着地し、1ドット沈んで止まる。
/// **罰にしない**。数秒で戻り、図鑑も会った日数も何も変わらない(原則2)。
({LifePose pose, bool hidden}) flushPose(double sinceFlush, double away) {
  if (sinceFlush < 0) return (pose: LifePose.zero, hidden: false);
  if (sinceFlush < 0.35) {
    final k = (sinceFlush / 0.35 * 5).ceil().clamp(1, 5);
    return (pose: LifePose(dy: -k), hidden: false);
  }
  if (sinceFlush < away) return (pose: LifePose.zero, hidden: true);
  final r = sinceFlush - away; // 戻ってからの秒
  if (r < 0.36) {
    final k = 3 - (r / 0.12).floor(); // 3,2,1
    return (pose: LifePose(dy: -max(0, k)), hidden: false);
  }
  if (r < 0.6) return (pose: const LifePose(dy: 1), hidden: false); // 着地で1ドット沈む
  return (pose: LifePose.zero, hidden: false);
}

/// 驚きを**終えた**か([flushPose] が [LifePose.zero] に戻って以後ずっとそのまま)。
bool flushDone(double sinceFlush, double away) => sinceFlush >= away + 0.6;

/// 向きをそろえる(**実際に起きていることだけ**)。同じ段で、庭の中で [near] m 以内の
/// 場所にいる2羽は、IDの小さいほうの向きに合わせる(横に着地したら同じ向き)。
/// 関係(誰と誰が仲良し)は作らない — **居る場所の近さ**だけを見る(原則4)。
/// 位置が分からない鳥は何もしない。
Map<String, bool> alignedFlips(
  Map<String, ({double x, double y, double z, String tier})> at,
  Map<String, bool> base, {
  double near = 1.6,
}) {
  final ids = at.keys.toList()..sort();
  final out = {for (final id in ids) id: base[id] ?? false};
  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      final a = at[ids[i]]!, b = at[ids[j]]!;
      if (a.tier != b.tier) continue;
      final dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
      if (dx * dx + dy * dy + dz * dz > near * near) continue;
      out[ids[j]] = out[ids[i]]!;
    }
  }
  return out;
}

// ── 寄り添い(issue #101。#83 の案C)─────────────────────────────────
//
// 近くにいる**別の種の常連さん2羽**が、向きをそろえて、**交互に**小さく鳴く短い場面。
// 実際に庭に来ている2羽だけを使う。同じ種の2羽目は作らない(1種1羽の台帳と食い違う)。
// 「つがい」「夫婦」とは言わない(関係は作らない。居る場所の近さと、なかよし段だけを見る)。
// 来訪・滞在・退去・登録の確率には触れない(見た目の時計だけ)。

/// 寄り添いに出られる、なかよし段の下限。
const int kCompanionMinTier = 3;

/// 場面を考える枠(秒)。**1枠に最大1回**(庭全体で。クールダウン = 枠の長さ)。
const double kCompanionSlot = 120.0;

/// 枠ごとに起きる確率。期待は約400秒(開いたままで)に1回。個々のそぶりの「歌う」(約16秒に1回)の約25分の1。
const double kCompanionChance = 0.30;

/// 場面の長さ(秒)。1羽ずつ約1.4秒、交互に。
const double kCompanionLength = 3.2;

/// 2羽目が応える時刻(秒)。この時刻に「実際に起きた」として記録する(1羽目だけで消えたら記録しない)。
const double kCompanionAnswerAt = 1.6;

/// 近さの判定は [alignedFlips] と同じ(同じ段・[near] m 以内)。**別の種**で、どちらも [kCompanionMinTier] 以上。
/// 戻りは ID の昇順の組(a < b)を昇順に並べたもの。
List<(String, String)> companionPairs(
  Map<String, ({double x, double y, double z, String tier})> at,
  Map<String, int> bondTier, {
  double near = 1.6,
}) {
  final ids = at.keys.where((id) => (bondTier[id] ?? 0) >= kCompanionMinTier).toList()..sort();
  final out = <(String, String)>[];
  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      if (ids[i] == ids[j]) continue;
      final a = at[ids[i]]!, b = at[ids[j]]!;
      if (a.tier != b.tier) continue;
      final dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
      if (dx * dx + dy * dy + dz * dz > near * near) continue;
      out.add((ids[i], ids[j]));
    }
  }
  return out;
}

/// 枠 [slot] で場面を考えるか(確かな乱数。同じ枠なら同じ答え)。
bool companionSlotFires(int slot) => _h(slot, 7001) < kCompanionChance;

/// 枠のなかで場面が始まる秒(最初と終わりの余白を置く)。
double companionStartIn(int slot) =>
    8 + _h(slot, 7002) * (kCompanionSlot - 8 - kCompanionLength - 4);

/// 近い組のなかから1組を選ぶ(空なら null)。1羽目が先に鳴く。
((String, String), bool)? companionPick(int slot, List<(String, String)> pairs) {
  if (pairs.isEmpty) return null;
  final i = (_h(slot, 7003) * pairs.length).floor().clamp(0, pairs.length - 1);
  return (pairs[i], _h(slot, 7004) < 0.5);
}

/// 場面の [u] 秒目の姿勢。[first] は先に鳴くほう。鳴くのは交互(同時に鳴かない): くちばしを上げる(1ドット背のび)。
/// 鳴いていないほうは null(そぶりをそのまま)。
LifePose? companionPose(bool first, double u) {
  if (u < 0 || u >= kCompanionLength) return null;
  final mine = first ? u < 1.4 : (u >= kCompanionAnswerAt && u < kCompanionAnswerAt + 1.4);
  return mine ? const LifePose(dy: -1) : null;
}

// ── 寄り添いの相方(issue #122。同じ種の「常連さん+名前のない相方」)──────────────
//
// なかよし段3以上の常連さんが落ち着いて休んでいる(休む・羽づくろいの姿勢)ときだけ、
// **同じ種の鳥がもう1羽**、そのすぐそば(ほぼ触れる距離)に来て、並んで休む短い場面。
// 相方は**絵の上の飾りだけ**: 来訪者ではなく、登録・命名・台帳・図鑑・節目・称号・たねのどこにも入らない
// (`Garden.visiting` は種IDの一覧のまま。見える数と台帳は、相方を「数えない」ことで合わせる)。
// 新しいちびドットは作らない(常連さんと同じ絵を、移動・向き・上下だけで使う)。
// 「つがい」「夫婦」とは言わない。来訪・滞在・退去・登録の確率には触れない(見た目の時計だけ)。

/// 相方の場面に出られる、なかよし段の下限。
const int kTwinMinTier = 3;

/// 場面を考える枠(秒)。**1枠に最大1回**(庭全体で。クールダウン = 枠の長さ)。
const double kTwinSlot = 1200.0;

/// 枠ごとに起きる確率(期待は約80分に1回)。
const double kTwinChance = 0.25;

/// 開いている間(1つの庭の絵が出ている間)に起きる回数の上限。
const int kTwinMaxPerView = 2;

/// 場面の長さ(秒)。
const double kTwinLength = 40.0;

/// 「並んで休んでいた」と記録する時刻(秒)。ほぼ触れる距離になって、頭を寄せはじめた時点。
const double kTwinNoteAt = 11.0;

/// 相方が来るとき、常連さんから最初に空いている距離(ドット)。ここから1ドットずつ詰める。
const int kTwinGapDots = 3;

/// 相方が出られる姿勢の種類。幹にとまる・空中・水辺の鳥は、横に並べないので出ない。
bool twinArchetypeOk(LifeArchetype a) =>
    a == LifeArchetype.perch || a == LifeArchetype.ground;

/// 時刻 [t] に、その常連さんが**休む・羽づくろい**の落ち着いた姿勢か([lifePose] と同じ枠・同じ乱数)。
bool twinCalmNow(String id, LifeParams p, double t) {
  if (!twinArchetypeOk(p.archetype)) return false;
  final seed = _seedOf(id);
  final tt = max(0.0, t) + _h(seed, 2) * p.slot;
  final act = _actOf(p, seed, (tt / p.slot).floor(), true);
  return act == _Act.rest || act == _Act.preen;
}

/// 枠 [slot] で場面を考えるか(確かな乱数。同じ枠なら同じ答え)。
bool twinSlotFires(int slot) => _h(slot, 8001) < kTwinChance;

/// 枠のなかで場面が始まる秒。
double twinStartIn(int slot) =>
    20 + _h(slot, 8002) * (kTwinSlot - 20 - kTwinLength - 20);

/// 候補(段3以上で空きのある常連さん。ID順)から1羽を選ぶ(空なら null)。
String? twinPick(int slot, List<String> ids) {
  if (ids.isEmpty) return null;
  final s = ids.toList()..sort();
  return s[(_h(slot, 8003) * s.length).floor().clamp(0, s.length - 1)];
}

/// 場面の [u] 秒目の姿勢。**dx は「相方のいる側」を正**とした向き(描くときに左右へ置き換える)。
///
/// 流れ(各段のあいだに静止の間): 0〜1.2 舞い降りる(上から)→ 1.2〜5 静止 → 5〜8 近づく(3→2→1→0ドット)
/// → 8〜11 静止 → 11〜15 頭を相手側へ小さく傾ける(1ドット寄る)→ 15〜19 静止
/// → 19〜27 ゆっくりした往復(相方・常連さんが交互に、頭を相手の首まわりへ。1.2秒ずつ)→ 27〜30 静止
/// → 30〜34 常連さんが少し沈んで頭を預ける → 34〜38 ゆっくり離れる(0→3ドット)→ 38〜40 飛び立つ。
/// 声は鳴らさない・ずっと跳ねない。
({LifePose mine, LifePose twin, int gap, bool visible}) twinPose(double u) {
  const hide = LifePose(dx: 9999);
  if (u < 0 || u >= kTwinLength) {
    return (mine: LifePose.zero, twin: hide, gap: kTwinGapDots, visible: false);
  }
  var mine = LifePose.zero;
  var twin = LifePose.zero;
  var gap = kTwinGapDots;
  if (u < 1.2) {
    twin = LifePose(
      dy: -(4 - (u / 0.3).floor()).clamp(0, 4),
    ); // 4,3,2,1 ドット上から降りる
  } else if (u < 5) {
    // 着地で1ドット沈んで、じっと
    twin = u < 1.6 ? const LifePose(dy: 1) : LifePose.zero;
  } else if (u < 8) {
    gap = u < 6.0 ? 3 : (u < 7.0 ? 2 : 1);
    if (u >= 7.5) gap = 0;
  } else if (u < 11) {
    gap = 0;
  } else if (u < 15) {
    gap = 0;
    mine = const LifePose(dx: 1);
    twin = const LifePose(dx: 1);
  } else if (u < 19) {
    gap = 0;
    mine = const LifePose(dx: 1);
    twin = const LifePose(dx: 1);
  } else if (u < 27) {
    gap = 0;
    // 1.2秒ずつ交互に、相手の首まわりへ(1ドット下げて寄せる)。2.4秒に1往復。
    final k = ((u - 19) / 1.2).floor();
    final lean = const LifePose(dx: 1, dy: 1);
    const base = LifePose(dx: 1);
    if (k.isEven) {
      twin = lean;
      mine = base;
    } else {
      mine = lean;
      twin = base;
    }
  } else if (u < 30) {
    gap = 0;
    mine = const LifePose(dx: 1);
    twin = const LifePose(dx: 1);
  } else if (u < 34) {
    gap = 0;
    mine = const LifePose(dx: 1, dy: 1); // 少し沈んで、頭を預ける
    twin = const LifePose(dx: 1);
  } else if (u < 38) {
    gap = u < 35.2 ? 0 : (u < 36.0 ? 1 : (u < 37.0 ? 2 : 3));
  } else {
    gap = kTwinGapDots;
    final k = ((u - 38) / 0.4).floor() + 1; // 1..5 ドット上へ
    twin = LifePose(dy: -k.clamp(1, 5));
    if (u >= 39.2) return (mine: mine, twin: hide, gap: gap, visible: false);
  }
  return (mine: mine, twin: twin, gap: gap, visible: true);
}
