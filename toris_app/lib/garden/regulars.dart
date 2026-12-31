/// **庭の常連さん**と**庭守りステータス**(issue #74。CEO「積み上げがほしい」)。
///
/// 鳥が来るだけでなく、**会った日々が台帳に積もる**。タスクは出さない。
///  - **1種1羽の「常連さん」**: 名前(あとから変えられる・無くても記録は完全)・初めて会った日・会った日数・なかよしポイント。
///  - **なかよし5段階**(3/10/25/50/100): 上がったとき**驚きで**羽根を1枚置いていく。予告はしない。
///  - **庭守り**: 全部のなかよしポイント+開いた日数の**減らない合計**。5つの称号(50/150/400/1000/2500)。
///
/// 守ること(交渉不能の5原則):
///  1. **受動的**: 開いた日・会えた日だけが積もる。急かす表示・期限・連続日数は無い。
///     ポイントは**1日1種4点まで**で、通い詰めても進みは速くならない。
///  2. **罰しない**: ポイントは**減らない**。休んでも・庭が痩せても・嵐でも減らない。取り逃しも無い。
///  3. **声と来訪は無料**: 段階も称号も**鳥の声・来訪・ラジオ・目覚ましを一切ゲートしない**。報酬は表現(称号の看板)だけ。
///  4. **生態に誠実**: 来訪の確率・到来の仕組みに**1ビットも触れない**。実際の野鳥は見た目だけでは個体を見分けられない。
///     ここでは「その種の姿を一羽の常連さんに託して記録している」と**図鑑に明記する**。嘘の個体識別は言わない。
///     羽根・記念日は**実際に記録された日**だけ(でっち上げない。前の版の記録から移したものは日付を持たない)。
///  5. **かわいさ優先**: 見せ方は図鑑の中の数行と、おかえりの一行だけ。庭に進捗を常駐させない。
///
/// 端末ローカルの保存(セーブコードには入れない — Python 側の SAVE_KEYS を変えずに済ませる)。
library;

import 'dart:convert';
import 'dart:math' as math;

import '../i18n.dart';

/// なかよしの段の閾値(ポイント)。上の段は 1〜5。
const List<int> kBondTiers = [3, 10, 25, 50, 100];

/// その日、その種にはじめて会えた(庭にいた)とき。
const int kBondFirstOfDay = 2;

/// その日、2回目以降に来てくれたとき(1回ごと)。
const int kBondRepeat = 1;

/// その日、そばに来てくれた(儀式で手前まで来た)とき(1日1回)。
const int kBondClose = 1;

/// **1日・1種あたりの上限。** 通い詰めても速くならない。
const int kBondDailyCap = 4;

/// 庭守りの称号の閾値(庭守りポイント)。
/// 6段目(4000)は issue #112 で足した。既存の5段は動かさない。
const List<int> kKeeperTiers = [50, 150, 400, 1000, 2500, 4000];

/// 会った日数の節目(「◯日目に会えた」の記録)。
const List<int> kBondDayMarks = [10, 50, 100];

/// 名前を聞くのは**最初の3種だけ**(それ以降は図鑑からいつでも)。
const int kNameAskLimit = 3;

/// 名前の長さの上限。
const int kRegularNameMax = 12;

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// ポイントから段(0〜5)。
int bondTierOf(int points) => kBondTiers.where((t) => points >= t).length;

/// 次の段までの残り。最上段なら null。
int? bondToNext(int points) {
  for (final t in kBondTiers) {
    if (points < t) return t - points;
  }
  return null;
}

/// 庭守りポイントから称号の段(0〜6)。
int keeperTierOf(int points) => kKeeperTiers.where((t) => points >= t).length;

/// 置いていった羽根。[day] が空なら、この機能が入る前の記録から移したもの(日付は分からない)。
class Feather {
  final int tier;
  final String day;
  const Feather(this.tier, this.day);
}

/// 起きた出来事(おかえりの一行・出会いの一行の元)。[mark] があれば節目、無ければ段が上がった。
class BondEvent {
  final String bird;
  final int tier;
  final String? mark;
  const BondEvent(this.bird, this.tier, {this.mark});
}

/// 寄り添いの記録(issue #101)。**実際に起きた日**と、2種(種ID。a < b の順)。
/// 名前は**記録しない**。見るときの現在の名前を使う(名前はあとから変えられるので、
/// 昔の名前を残すと「いまの呼び名と違う」嘘になる)。
class CompanionRecord {
  final String day;
  final String a;
  final String b;
  const CompanionRecord(this.day, this.a, this.b);
}

/// 「そばに同じ種の鳥がもう1羽来て、並んで休んでいた」の記録(issue #122)。**実際に起きた日**と、常連さんの種(種ID)。
/// 相方は**名前も個体も持たない**(種IDは常連さんのもの1つだけ)。来訪・なかよし・節目・庭守り・たねには数えない。
class TwinRecord {
  final String day;
  final String id;
  const TwinRecord(this.day, this.id);
}

/// 「30日以上ぶりに会えた」日の記録(issue #138)。**保存が始まってから実際に起きた日**と、常連さんの種、日数(その日の事実)。
/// 過去の再会は履歴が無く、作らない。
class ReunionRecord {
  final String day;
  final String id;
  final int days;
  const ReunionRecord(this.day, this.id, this.days);
}

/// 1種1羽の常連さん。
class Regular {
  String? name;

  /// **はじめて名前を付けた日**(issue #134)。`yyyy-MM-dd`=実際に付けた日(最初の1回だけ・改名や付け直しで変えない)。
  /// '' = 記録を始める前から名前があった(日付は分からない・作らない)。null = まだ一度も付けていない。
  String? namedDay;

  /// この庭で**呼ばれてきた名前**(旧い「名前3つ」から移したもの・増える一方)。
  /// 記録として残すだけで、表示の主ではない。件数・達成率にはしない(issue #110)。
  final List<String> formerNames = [];
  String? firstDay;
  int points = 0;
  final List<Feather> feathers = [];

  /// 節目 → 記録した日(空は「前の版の記録から移した」)。鍵: `days10` / `days50` / `days100` / `year1`。
  final Map<String, String> marks = {};

  // その日の勘定(1日の上限のため)。
  String? ptsDay;
  int todayPts = 0;
  String? dayDone;
  String? closeDone;

  int get tier => bondTierOf(points);
}

/// 常連さんの台帳。**増える一方**(ポイントも羽根も節目も減らさない)。
class RegularBook {
  final Map<String, Regular> regs = {};

  /// 名前を聞いた種(最初の3種まで)。聞いたことは、名づけなくても数える(しつこく聞かない)。
  final Set<String> asked = {};

  /// 直近に起きた出来事。UI が読んで [takeEvents] で空にする。
  final List<BondEvent> fresh = [];

  /// 寄り添いの記録(日付つきのものだけ。増える一方)。
  final List<CompanionRecord> scenes = [];

  /// 相方が並んで休んだ記録(日付つきのものだけ。増える一方。相方は台帳に載らない。issue #122)。
  final List<TwinRecord> twins = [];

  /// 30日以上ぶりに会えた日の記録(今後起きた分だけ。増える一方。issue #138)。
  final List<ReunionRecord> reunions = [];

  bool get isEmpty =>
      regs.isEmpty && asked.isEmpty && scenes.isEmpty && twins.isEmpty && reunions.isEmpty;

  /// 旧い「名前3つ」を移し終えたか(issue #110)。一度きり。
  bool legacyNamesMerged = false;

  /// **旧い「名前3つ」を1羽の常連さんに寄せる**(issue #110)。何度呼んでも同じ結果(冪等)。
  ///  - 常連さんに名前が**無い**種: 最初の名前を常連さんの名前にし、残りは「呼ばれてきた名前」へ。
  ///  - 常連さんに名前が**ある**種: 旧い名前は全部「呼ばれてきた名前」へ(常連さんの名前は変えない)。
  /// どの名前も消さない。なかよし・来訪・登録の記録には触れない。移した名前の数を返す。
  int mergeLegacyNames(Map<String, List<String>> nicknames) {
    if (legacyNamesMerged) return 0;
    var moved = 0;
    for (final e in nicknames.entries) {
      final names = [
        for (final n in e.value)
          if (n.trim().isNotEmpty) n.trim()
      ];
      if (names.isEmpty) continue;
      final r = _of(e.key);
      var rest = names;
      if (r.name == null) {
        r.name = names.first;
        rest = names.skip(1).toList();
        moved++;
      }
      for (final n in rest) {
        if (n == r.name || r.formerNames.contains(n)) continue;
        r.formerNames.add(n);
        moved++;
      }
    }
    legacyNamesMerged = true;
    return moved;
  }

  /// 寄り添いが**実際に起きた**ことを書く。別の種の2羽・どちらもなかよし段3以上・日付が正しいときだけ。
  /// 同じ2種の組み合わせは**1日1件**(2回目以降は書かない)。書いたら true。
  bool noteScene(String x, String y, String day) {
    if (x == y || !_ymd.hasMatch(day)) return false;
    if (tierOf(x) < 3 || tierOf(y) < 3) return false;
    final a = x.compareTo(y) < 0 ? x : y;
    final b = x.compareTo(y) < 0 ? y : x;
    if (scenes.any((s) => s.day == day && s.a == a && s.b == b)) return false;
    scenes.add(CompanionRecord(day, a, b));
    return true;
  }

  /// 相方が並んで休んだことが**実際に起きた**ことを書く。常連さんがなかよし段3以上・日付が正しいときだけ。
  /// 同じ種は**1日1件**。相方そのものは何も書かない(名前・個体・数)。書いたら true。
  bool noteTwin(String id, String day) {
    if (!_ymd.hasMatch(day) || tierOf(id) < 3) return false;
    if (twins.any((t) => t.day == day && t.id == id)) return false;
    twins.add(TwinRecord(day, id));
    return true;
  }

  /// 久しぶりに会えたことが**実際に起きた**ことを書く。常連さん・日付が正しい・日数が1以上のときだけ。
  /// 同じ日・同じ鳥は1件(開き直しても増えない)。書いたら true。
  bool noteReunion(String id, String day, int days) {
    if (!_ymd.hasMatch(day) || days < 1 || !regs.containsKey(id)) return false;
    if (reunions.any((r) => r.day == day && r.id == id)) return false;
    reunions.add(ReunionRecord(day, id, days));
    return true;
  }

  Regular _of(String bird) => regs.putIfAbsent(bird, Regular.new);

  Regular? of(String bird) => regs[bird];

  int pointsOf(String bird) => regs[bird]?.points ?? 0;
  int tierOf(String bird) => regs[bird]?.tier ?? 0;
  String? nameOf(String bird) => regs[bird]?.name;

  List<BondEvent> takeEvents() {
    final out = List<BondEvent>.from(fresh);
    fresh.clear();
    return out;
  }

  void _gain(String bird, Regular r, String day, int n) {
    if (r.ptsDay != day) {
      r.ptsDay = day;
      r.todayPts = 0;
    }
    final g = math.min(n, kBondDailyCap - r.todayPts);
    if (g <= 0) return;
    final before = r.tier;
    r.points += g;
    r.todayPts += g;
    for (var t = before + 1; t <= r.tier; t++) {
      if (r.feathers.any((f) => f.tier == t)) continue;
      r.feathers.add(Feather(t, day));
      fresh.add(BondEvent(bird, t));
    }
  }

  /// その日の1回目に会えた(庭にいた)。1日1回だけ効く。
  void noteDay(String bird, String day) {
    final r = _of(bird);
    if (r.dayDone == day) return;
    r.dayDone = day;
    _gain(bird, r, day, kBondFirstOfDay);
  }

  /// その日、**もう会えていた**あとに、また来てくれた。
  void noteRepeat(String bird, String day) {
    final r = _of(bird);
    if (r.dayDone != day) {
      noteDay(bird, day);
      return;
    }
    _gain(bird, r, day, kBondRepeat);
  }

  /// そばに来てくれた。1日1回。
  void noteClose(String bird, String day) {
    final r = _of(bird);
    if (r.closeDone == day) return;
    r.closeDone = day;
    _gain(bird, r, day, kBondClose);
  }

  /// 初めて会った日を覚える(既にあれば変えない)。
  void noteFirst(String bird, String? day) {
    if (day == null || !_ymd.hasMatch(day)) return;
    final r = _of(bird);
    r.firstDay ??= day;
  }

  /// 会った日数の節目(10/50/100日)。**実際にその日を迎えたとき**だけ書く。
  void checkMarks(String bird, int days, String today) {
    final r = regs[bird];
    if (r == null) return;
    for (final m in kBondDayMarks) {
      final k = 'days$m';
      if (days >= m && !r.marks.containsKey(k)) {
        r.marks[k] = today;
        fresh.add(BondEvent(bird, r.tier, mark: k));
      }
    }
    // 「初めて会ってから1年」(year1)は新しく保存しない(#120)。1年は、はじめて会った日から数えた365日として
    // 図鑑のカード(elapsed_marks.dart)に一本化した。既存の保存値は消さず、日付が無い個体では従来どおり見せる。
  }

  /// 名前をつける・変える(空なら外す。記録は残る)。12文字まで。
  /// [today] があれば、**一度も名前が無かった**個体にはじめて名前を付けたとき1回だけ命名日を書く(#134)。
  /// 記録を始める前から名前があった個体は、改名・外す・付け直しのどれでも日付を作らない('' のまま)。
  void setName(String bird, String? name, {String? today}) {
    final n = (name ?? '').trim();
    final r = _of(bird);
    if (r.namedDay == null) {
      if (r.name != null || r.formerNames.isNotEmpty) {
        r.namedDay = ''; // 以前から名前があった(日付は分からない)
      } else if (n.isNotEmpty && today != null && _ymd.hasMatch(today)) {
        r.namedDay = today;
      }
    }
    r.name = n.isEmpty ? null : (n.length > kRegularNameMax ? n.substring(0, kRegularNameMax) : n);
  }

  /// 名前を聞く価値があるか(最初の3種・まだ聞いていない・名前が無い)。
  bool shouldAskName(String bird) =>
      asked.length < kNameAskLimit && !asked.contains(bird) && (regs[bird]?.name == null);

  void markAsked(String bird) => asked.add(bird);

  /// **前の版の記録から常連さんを起こす。** 何度呼んでも同じ(増やすだけで、減らさない)。
  ///  - ポイント: 会った日1日につき最低2点(その日はじめて会えた分)+近くで会った回数(日数まで)。
  ///    実際に積んだ分の**下限**で、でっち上げない。
  ///  - 羽根: 届いている段のぶん(日付は分からないので空)。節目も同じ。
  ///  - 初めて会った日: 記録にあるときだけ。
  ///  - 名前を聞くのは新しい種だけ。いままでに会った種には聞かない。
  void reconcile({
    required Map<String, int> birdDays,
    required Map<String, int> observed,
    required Map<String, String> firstMetDay,
    Map<String, String> lastMetDay = const {},
  }) {
    for (final e in birdDays.entries) {
      final days = e.value;
      if (days <= 0) continue;
      final b = e.key;
      final r = _of(b);
      final floor = kBondFirstOfDay * days + math.min<int>(observed[b] ?? 0, days);
      if (r.points < floor) r.points = floor;
      for (var t = 1; t <= r.tier; t++) {
        if (!r.feathers.any((f) => f.tier == t)) r.feathers.add(Feather(t, ''));
      }
      for (final m in kBondDayMarks) {
        if (days >= m) r.marks.putIfAbsent('days$m', () => '');
      }
      noteFirst(b, firstMetDay[b]);
      // 今日すでに数えた日は、二重に数えない(同じ日の2回目以降は +1 から)。
      final l = lastMetDay[b];
      if (l != null && _ymd.hasMatch(l) && r.dayDone == null) r.dayDone = l;
      asked.add(b);
    }
  }

  /// 庭守りポイント = 全部のなかよしポイント + 開いた日数。**減らない**。
  int keeperPoints(int openDays) =>
      regs.values.fold<int>(0, (a, r) => a + r.points) + (openDays < 0 ? 0 : openDays);

  /// 庭守りの称号に届いた日(段 → 日付)。**日付が '' のものは、記録を始める前にもう届いていた**(日付は作らない)。
  final Map<int, String> keeperDays = {};

  /// 記録を始めたか。始める前に届いていた段は '' で残す。
  bool keeperRecorded = false;

  /// 開いた日に呼ぶ。新しく届いた段にだけ今日の日付を書く(過去分の日付は作らない・冪等)。
  void checkKeeper(int openDays, String today) {
    final tier = keeperTierOf(keeperPoints(openDays));
    for (var t = 1; t <= tier; t++) {
      keeperDays.putIfAbsent(t, () => keeperRecorded ? today : '');
    }
    keeperRecorded = true;
  }

  int get featherCount => regs.values.fold<int>(0, (a, r) => a + r.feathers.length);

  // ── 保存 ──
  String toJsonString() => jsonEncode({
        'asked': asked.toList()..sort(),
        if (legacyNamesMerged) 'nm': true,
        if (keeperRecorded) 'kd': {for (final e in keeperDays.entries) '${e.key}': e.value},
        if (scenes.isNotEmpty)
          'sc': [
            for (final c in scenes) [c.day, c.a, c.b]
          ],
        if (twins.isNotEmpty)
          'tw': [
            for (final t in twins) [t.day, t.id]
          ],
        if (reunions.isNotEmpty)
          'ru': [
            for (final r in reunions) [r.day, r.id, r.days]
          ],
        'regs': {
          for (final e in regs.entries)
            e.key: {
              if (e.value.name != null) 'n': e.value.name,
              if (e.value.formerNames.isNotEmpty) 'fn': e.value.formerNames,
              if (e.value.namedDay != null) 'nd': e.value.namedDay,
              if (e.value.firstDay != null) 'f': e.value.firstDay,
              'p': e.value.points,
              'fe': [
                for (final f in e.value.feathers) [f.tier, f.day]
              ],
              'm': e.value.marks,
              if (e.value.ptsDay != null) 'pd': e.value.ptsDay,
              'tp': e.value.todayPts,
              if (e.value.dayDone != null) 'dd': e.value.dayDone,
              if (e.value.closeDone != null) 'cd': e.value.closeDone,
            }
        },
      });

  /// 読めないものは静かに捨てる(落ちない)。読めなければ null(= まだ台帳が無い)。
  static RegularBook? fromJsonString(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final book = RegularBook();
      final a = m['asked'];
      if (a is List) book.asked.addAll(a.whereType<String>());
      book.legacyNamesMerged = m['nm'] == true;
      final kd = m['kd'];
      if (kd is Map) {
        book.keeperRecorded = true;
        kd.forEach((a, b) {
          final t = int.tryParse('$a');
          if (t != null && t >= 1 && t <= kKeeperTiers.length && b is String && (b.isEmpty || _ymd.hasMatch(b))) {
            book.keeperDays[t] = b;
          }
        });
      }
      final sc = m['sc'];
      if (sc is List) {
        for (final x in sc) {
          if (x is List &&
              x.length == 3 &&
              x[0] is String &&
              x[1] is String &&
              x[2] is String &&
              _ymd.hasMatch(x[0] as String) &&
              x[1] != x[2]) {
            final p = x[1] as String, q = x[2] as String;
            book.scenes.add(p.compareTo(q) < 0
                ? CompanionRecord(x[0] as String, p, q)
                : CompanionRecord(x[0] as String, q, p));
          }
        }
      }
      final tw = m['tw'];
      if (tw is List) {
        for (final x in tw) {
          if (x is List &&
              x.length == 2 &&
              x[0] is String &&
              x[1] is String &&
              _ymd.hasMatch(x[0] as String)) {
            book.twins.add(TwinRecord(x[0] as String, x[1] as String));
          }
        }
      }
      final ru = m['ru'];
      if (ru is List) {
        for (final x in ru) {
          if (x is List &&
              x.length == 3 &&
              x[0] is String &&
              x[1] is String &&
              x[2] is int &&
              (x[2] as int) >= 1 &&
              _ymd.hasMatch(x[0] as String)) {
            book.reunions.add(ReunionRecord(x[0] as String, x[1] as String, x[2] as int));
          }
        }
      }
      final rs = m['regs'];
      if (rs is Map) {
        rs.forEach((k, v) {
          if (v is! Map || k is! String) return;
          final r = Regular();
          final n = v['n'];
          if (n is String && n.trim().isNotEmpty) r.name = n;
          final nd = v['nd'];
          if (nd is String && (nd.isEmpty || _ymd.hasMatch(nd))) r.namedDay = nd;
          final fn = v['fn'];
          if (fn is List) {
            for (final x in fn) {
              if (x is String && x.trim().isNotEmpty && !r.formerNames.contains(x)) r.formerNames.add(x);
            }
          }
          final f = v['f'];
          if (f is String && _ymd.hasMatch(f)) r.firstDay = f;
          r.points = math.max(0, (v['p'] as num?)?.toInt() ?? 0);
          final fe = v['fe'];
          if (fe is List) {
            for (final x in fe) {
              if (x is List && x.length == 2 && x[0] is num && x[1] is String) {
                final t = (x[0] as num).toInt();
                if (t >= 1 && t <= kBondTiers.length) r.feathers.add(Feather(t, x[1] as String));
              }
            }
          }
          final mk = v['m'];
          if (mk is Map) {
            mk.forEach((a, b) {
              if (a is String && b is String) r.marks[a] = b;
            });
          }
          final pd = v['pd'];
          if (pd is String && _ymd.hasMatch(pd)) r.ptsDay = pd;
          r.todayPts = math.max(0, (v['tp'] as num?)?.toInt() ?? 0);
          final dd = v['dd'], cd = v['cd'];
          if (dd is String && _ymd.hasMatch(dd)) r.dayDone = dd;
          if (cd is String && _ymd.hasMatch(cd)) r.closeDone = cd;
          book.regs[k] = r;
        });
      }
      return book;
    } catch (_) {
      return null;
    }
  }
}

/// 図鑑の常連さんカードの「呼ばれてきた名前」(記録。件数や達成率にはしない)。
String formerNamesLine(List<String> names) => L10n.lang.value == Lang.ja
    ? 'この庭で呼ばれてきた名前: ${names.join('・')}'
    : 'Names this one has been called here: ${names.join(', ')}';

/// 常連さんカードの「名前を付けた日」(issue #134)。日付のあるときだけ出す。
String namedDayLine(String ymd) => _ja ? '名前を付けた日: ${_dayText(ymd)}' : 'Named on ${_dayText(ymd)}';

/// 命名日を見せてよいか: 名前が今あり、日付が実際の日のときだけ。
bool namedDayShown(Regular r) => r.name != null && r.namedDay != null && _ymd.hasMatch(r.namedDay!);

// ── 名前の候補 ─────────────────────────────────────────────────────

const List<String> _candJa = ['ピースケ', 'モモ', 'ソラ', 'ハル', 'ココ', 'マメ', 'チイ', 'ポポ'];
const List<String> _candEn = ['Pip', 'Momo', 'Sora', 'Haru', 'Coco', 'Mame', 'Chi', 'Popo'];

/// 1タップの候補名(3つ)。種ごとに決まった並び(開くたびに変わらない)。
List<String> nameCandidates(String birdId) {
  final list = L10n.lang.value == Lang.ja ? _candJa : _candEn;
  final seed = birdId.codeUnits.fold<int>(0, (a, c) => a + c);
  return [for (var i = 0; i < 3; i++) list[(seed + i) % list.length]];
}

// ── 文言(日本語・英語) ───────────────────────────────────────────

bool get _ja => L10n.lang.value == Lang.ja;

String bondTierName(int tier) {
  const ja = ['はじめまして', 'みおぼえ', 'なじみ', 'なかよし', 'しんゆう', 'ずっと友だち'];
  const en = ['Hello', 'Recognized', 'Familiar', 'Friends', 'Close friends', 'Lifelong friends'];
  final i = tier.clamp(0, 5);
  return _ja ? ja[i] : en[i];
}

/// 称号(0 = まだ無い)。
String keeperTitle(int tier) {
  const ja = ['', '見習い庭守り', '庭守り', '庭守り・銀の羽', '庭守り・金の羽', '庭の長老', '庭の語り部'];
  const en = ['', 'Garden apprentice', 'Garden keeper', 'Keeper · silver feather', 'Keeper · gold feather', 'Garden elder', 'Garden storyteller'];
  final i = tier.clamp(0, 6);
  return _ja ? ja[i] : en[i];
}

/// 図鑑に明記する、個体についての正直な一文。**嘘の個体識別を主張しない**。
String regularHonestyText() => _ja
    ? '実際の野鳥は、見た目だけでは一羽ずつを見分けられません。この庭では、その種の姿を「一羽の常連さん」に託して記録しています。名前はあなたがつけた呼び名で、同じ個体だと言い切るものではありません。'
    : 'In the wild, individual birds usually cannot be told apart by looks alone. In this garden, each species is entrusted to one "regular" so your days together can be recorded. A name is just your nickname — it does not claim the same individual returned.';

String regularPointsLine(int points, int tier) =>
    _ja ? 'なかよし: ${bondTierName(tier)} ($points)' : 'Bond: ${bondTierName(tier)} ($points)';

String regularFeathersLine(int n) => _ja ? '置いていった羽根: $n枚' : 'Feathers left behind: $n';

String markText(String key) {
  switch (key) {
    case 'days10':
      return _ja ? '会えた日が10日になった' : 'Met on 10 different days';
    case 'days50':
      return _ja ? '会えた日が50日になった' : 'Met on 50 different days';
    case 'days100':
      return _ja ? '会えた日が100日になった' : 'Met on 100 different days';
    case 'year1':
      return _ja ? '初めて会ってから1年' : 'One year since first meeting';
  }
  return key;
}

String markLine(String key, String day) {
  // 行頭の印も言語で分ける(英語の人に全角の中黒「・」を出さない。issue #179)。
  final bullet = _ja ? '・' : '· ';
  return day.isEmpty ? '$bullet${markText(key)}' : '$bullet${markText(key)}(${_dayText(day)})';
}

String _dayText(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return ymd;
  return _ja ? '$y年$m月$d日' : '$y-${p[1]}-${p[2]}';
}

/// おかえり・出会いの一行。**起きたことだけ**。
String bondEventText(String birdLabel, BondEvent e) {
  if (e.mark != null) {
    return _ja ? '🪶 $birdLabel: ${markText(e.mark!)}。' : '🪶 $birdLabel: ${markText(e.mark!)}.';
  }
  final tier = bondTierName(e.tier);
  return _ja
      ? '🪶 $birdLabelと「$tier」になりました。羽根を1枚、置いていきました。'
      : '🪶 You and $birdLabel are now "$tier". It left a feather behind.';
}

String keeperLine(int points, int tier) {
  final title = keeperTitle(tier);
  if (_ja) return title.isEmpty ? '庭守りポイント: $points' : '$title ・ 庭守りポイント $points';
  return title.isEmpty ? 'Keeper points: $points' : '$title · Keeper points $points';
}

String keeperNoteLine() => _ja
    ? '庭守りポイントは、なかよしポイントと開いた日数の合計で、減りません。称号は看板の飾りで、鳥の声や来訪には関係しません。'
    : 'Keeper points add up your bond points and the days you opened the garden. They never go down. A title is only a sign — it never affects birdsong or visits.';

String namePromptTitle() => _ja ? '名前をつけますか?' : 'Give it a name?';

String namePromptBody() => _ja
    ? 'この庭の常連さんです。1タップで決められます。あとからいつでも変えられます。'
    : 'It is your garden’s regular. Tap one to name it — you can change it any time.';

String nameOtherLabel() => _ja ? 'ほかの名前' : 'Another name';
String nameLaterLabel() => _ja ? 'あとで' : 'Later';
String nameChangeLabel() => _ja ? '名前を変える' : 'Rename';
String nameGiveLabel() => _ja ? '常連さんに名前をつける' : 'Name this regular';
