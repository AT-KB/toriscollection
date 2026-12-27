/// **たねポケット**(issue #64 リワード設計)。通貨は「たね」1種だけ。
///
/// 核は「鳥が種を運んでくる」(種子散布 — 生態的にも正しい)。植える → 鳥が来る →
/// 種が落ちる → また植える、が回る。
///
/// 守ること(交渉不能の5原則):
///  1. **急かさない**: たねは**開かなくても1日1個たまる**。使い道に期限は無い。スタミナ・時短課金・ガチャは作らない。
///  2. **罰しない**: たねは**消えない**(休んでも減らない)。連続日数は数えない・出さない。
///  3. **声と来訪は無料**: **植物を植えるのは、たねに関係なく常に無料**(issue #108)。たねを使うのは、
///     かざり・ポストカードの枠のような「なくても庭が回る物」だけ。鳥の声・来訪・ラジオ・目覚ましも
///     たねに関係なく鳴る。たねを買う道・見る道(広告)は、この版には無い。
///  4. **生態に誠実**: たねは、どの鳥が来るかには一切触れない(来訪の確率・乱数は1ビットも変えない)。
///  5. **かわいさ優先**: 見せ方は一行と小さな 🌱 だけ。画面を覆わない。
///
/// 端末ローカルの保存(セーブコードには入れない — Python 側の SAVE_KEYS を変えずに済ませる)。
library;

import 'dart:convert';

/// 毎日1個の自動たまりの上限(上限を超えるのは「毎日ぶん」だけ。贈りものは上限の外)。
const int kSeedCap = 7;

/// 初めて使う人(と、前の版から来た人)に渡すたね。
const int kSeedStart = 7;

/// 目覚ましで起きた朝の「朝露のたね」。
const int kSeedMorning = 1;

/// 週の手紙を**読んだ**ときのたね(1週に1回)。
const int kSeedLetter = 2;

/// 鳥に**初めて会った**ときのたね(1種に1回)。
const int kSeedFirstVisit = 1;

/// 記念の日(累計の開いた日数。連続ではない)。
const List<int> kMilestoneDays = [3, 7, 14, 30];

/// 庭のかざり「水場」(石の水盤)。**見た目だけ**で、鳥の来訪・退去・確率・登録には一切触れない(issue #67)。
/// 実際の水浴び場は鳥を呼びうるが、このゲームの来訪の式にはその根拠(データ)が無い。
/// 無いものを「呼べる」と言わない(原則4)。いまの「今日の庭アイテム」の bird_bath(6時間の加点)とは別物。
const String kDecorBirdBath = 'bird_bath_basin';

/// かざりの値段(買い切り。**一度置いたら無くならない**)。シミュレーションで決めた(issue #67 設計文書 §4)。
const Map<String, int> kDecorCost = {
  kDecorPebbles: 4,
  kDecorTuft: 5,
  kDecorFence: 6,
  kDecorBirdBath: 8,
};

/// 庭のかざり(issue #69)。どれも**見た目だけ**。庭の絵の下の縁(止まれる場所の無い帯)に、コードで描くドットで置く。
/// 来訪・退去・確率・図鑑には一切触れない(根拠になるデータが無いので、効くとは言わない = 原則4)。
const String kDecorPebbles = 'decor_pebbles';
const String kDecorTuft = 'decor_tuft';
const String kDecorFence = 'decor_fence';

/// ポストカードの枠(issue #69)。見た目だけ。**付け替え・外しは無料**。無し(`null`)が既定で、いつでも戻れる。
const String kFramePaper = 'frame_paper';
const String kFrameLeaf = 'frame_leaf';
const String kFrameDots = 'frame_dots';

/// 枠の値段(買い切り)。シミュレーションで決めた(issue #69 設計文書 §4)。
const Map<String, int> kFrameCost = {kFramePaper: 5, kFrameLeaf: 6, kFrameDots: 8};

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

DateTime? _parseDay(String? s) {
  if (s == null || !_ymd.hasMatch(s)) return null;
  return DateTime.tryParse(s);
}

String _dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// たねポケット。**増える・使うの2つだけ**。残高は負にならない。
class SeedPocket {
  int balance;

  /// 毎日ぶんを最後に数えた日。
  String? accrualDay;

  /// 一度芽吹いた植物の記録。**表示・支払いには使わない**(issue #108 以降、植物は常に無料)。
  /// 旧セーブとの互換のために保存だけ残す。
  final Set<String> grown = {};

  /// 初めて会ったときのたねを渡した鳥(二重に渡さない)。
  final Set<String> firstRewarded = {};

  /// 週の手紙のたねを渡した週(その週の月曜 `YYYY-MM-DD`)。
  final Set<String> letterWeeks = {};

  /// 朝露のたねを渡した最後の日(1日1回)。
  String? morningDay;

  /// 記念の日(`kMilestoneDays`)のうち、もう迎えたもの。
  final Set<int> milestones = {};

  /// 迎えた庭のかざり(`kDecorCost` の鍵。見た目だけ)。**買い切りで、減らない**。
  final Set<String> decor = {};

  /// いま**しまってある**かざり(持っているが庭には出さない)。しまっても持ち物は減らない。
  /// 保存は「しまったもの」だけ(前の版の保存 = 全部出ている、と読める)。
  final Set<String> decorStowed = {};

  /// 庭に出ているかざり(持っていて、しまっていないもの)。
  Set<String> get decorShown => {for (final d in decor) if (!decorStowed.contains(d)) d};

  /// かざり [id] を庭に出す/しまう。**無料・何度でも**。持っていないものは何も変えず false。
  bool setDecorShown(String id, bool shown) {
    if (!decor.contains(id)) return false;
    shown ? decorStowed.remove(id) : decorStowed.add(id);
    return true;
  }

  /// かざり [id] を迎える(迎えたら庭に出る)。足りない・知らない・もう持っている → 何も変えず false。
  bool buyDecor(String id) {
    final c = kDecorCost[id];
    if (c == null || decor.contains(id) || balance < c) return false;
    balance -= c;
    decor.add(id);
    decorStowed.remove(id);
    return true;
  }

  /// 迎えたポストカードの枠(`kFrameCost` の鍵)。**買い切りで、減らない**。
  final Set<String> frames = {};

  /// いま選んでいる枠。`null` = 枠なし(既定)。持っている枠か null のどちらかだけ。
  String? frame;

  /// 枠 [id] を迎える(迎えたら選ぶ。あとで無料で付け替えられる)。足りない・知らない・持っている → false。
  bool buyFrame(String id) {
    final c = kFrameCost[id];
    if (c == null || frames.contains(id) || balance < c) return false;
    balance -= c;
    frames.add(id);
    frame = id;
    return true;
  }

  /// 枠を付け替える/外す([id] が null = 外す)。**無料・何度でも**。持っていない枠は何も変えず false。
  bool selectFrame(String? id) {
    if (id != null && !frames.contains(id)) return false;
    frame = id;
    return true;
  }

  SeedPocket({this.balance = kSeedStart});

  /// 毎日のたまり。**日付の差だけ**足す(開いていなくても1日1個)。上限は [kSeedCap]
  /// (贈りもので上限を超えている人は、減らさず、毎日ぶんを足さないだけ)。
  /// 端末の時計が戻っても何も減らない。足した数を返す。
  int accrue(DateTime now) {
    final today = _dayKey(now);
    final last = _parseDay(accrualDay);
    accrualDay = today;
    if (last == null) return 0; // 最初の日。初期のたね([kSeedStart])がその日のぶん。
    final days = DateTime(now.year, now.month, now.day).difference(last).inDays;
    if (days <= 0) return 0;
    final room = kSeedCap - balance;
    if (room <= 0) return 0;
    final add = days < room ? days : room;
    balance += add;
    return add;
  }

  /// 贈りもの。上限の外。
  void gift(int n) {
    if (n > 0) balance += n;
  }

  /// 植物を植えたことの**記録だけ**(issue #108)。表示にも支払いにも使わない。
  /// 植えるのにたねは要らない。保存形式(`g`)は前の版との互換のために残してあり、読み書きだけする。
  void noteGrown(String plantId) => grown.add(plantId);

  /// 目覚ましで起きた朝の「朝露のたね」。**1日1回**。時刻・スヌーズ・睡眠では変えない。渡したら true。
  bool grantMorning(DateTime now) {
    final today = _dayKey(now);
    if (morningDay == today) return false;
    morningDay = today;
    gift(kSeedMorning);
    return true;
  }

  /// 初めて会った鳥ぶん([birds] のうち、まだ渡していない鳥)。渡した数を返す。
  int grantFirstVisits(Iterable<String> birds) {
    var n = 0;
    for (final b in birds) {
      if (firstRewarded.add(b)) {
        gift(kSeedFirstVisit);
        n += kSeedFirstVisit;
      }
    }
    return n;
  }

  /// 先週の手紙(その週の月曜 [weekStart])を読んだとき。**1週に1回**。渡したら true。
  bool grantLetter(DateTime weekStart) {
    if (!letterWeeks.add(_dayKey(weekStart))) return false;
    gift(kSeedLetter);
    return true;
  }

  /// 累計の開いた日数 [openDays] で新しく迎えた記念の日(3/7/14/30)。連続ではない。
  List<int> newMilestones(int openDays) {
    final out = <int>[];
    for (final m in kMilestoneDays) {
      if (openDays >= m && milestones.add(m)) out.add(m);
    }
    return out;
  }

  String toJsonString() => jsonEncode({
        'b': balance,
        if (accrualDay != null) 'a': accrualDay,
        'g': grown.toList()..sort(),
        'f': firstRewarded.toList()..sort(),
        'l': letterWeeks.toList()..sort(),
        if (morningDay != null) 'm': morningDay,
        'ms': milestones.toList()..sort(),
        if (decor.isNotEmpty) 'd': decor.toList()..sort(),
        if (decorStowed.isNotEmpty) 'ds': decorStowed.toList()..sort(),
        if (frames.isNotEmpty) 'fr': frames.toList()..sort(),
        if (frame != null) 'fs': frame,
      });

  /// 読めないものは静かに既定へ(落ちない・たねは減らさない)。
  static SeedPocket? fromJsonString(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final b = m['b'];
      final p = SeedPocket(balance: b is num && b >= 0 ? b.toInt() : kSeedStart);
      final a = m['a'];
      if (a is String && _ymd.hasMatch(a)) p.accrualDay = a;
      final md = m['m'];
      if (md is String && _ymd.hasMatch(md)) p.morningDay = md;
      void fill(Set<String> into, Object? v, [bool Function(String)? ok]) {
        if (v is List) {
          for (final x in v) {
            if (x is String && x.isNotEmpty && (ok == null || ok(x))) into.add(x);
          }
        }
      }

      fill(p.grown, m['g']);
      fill(p.firstRewarded, m['f']);
      fill(p.letterWeeks, m['l'], _ymd.hasMatch);
      fill(p.decor, m['d'], kDecorCost.containsKey);
      fill(p.decorStowed, m['ds'], p.decor.contains);
      fill(p.frames, m['fr'], kFrameCost.containsKey);
      final fs = m['fs'];
      if (fs is String && p.frames.contains(fs)) p.frame = fs;
      final ms = m['ms'];
      if (ms is List) {
        for (final x in ms) {
          if (x is num && kMilestoneDays.contains(x.toInt())) p.milestones.add(x.toInt());
        }
      }
      return p;
    } catch (_) {
      return null;
    }
  }
}
