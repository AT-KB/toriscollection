/// 長期の記録(issue #75): **初鳴き・初花暦**・**多様性指数**・**回数クラブ**・**種タイムカプセル**。
///
/// 考え方(異分野調査の結論): 長期の報酬は「失う怖さ」ではなく、「同じ場所を長く見た人だけの記録」。
/// 守ること(交渉不能の5原則):
///  - **実際にあったことだけ**を書く。この機能が入る前のことは書かない(日付をでっち上げない・偽の集計をしない)。
///  - **減らない・失効しない**。連続日数・期限切れ・リセット・枯れる罰・100%への圧は無い。
///  - **来訪の確率・到来の仕組み・たねには1ビットも触れない**。記録は「見せ方」だけ。
///  - 庭の画面に常駐しない・課題として出さない・赤い印を付けない。図鑑の中の「庭のこよみ」で、見たい人だけが見る。
///
/// 端末ローカルの保存(セーブコードには入れない=Python 側の SAVE_KEYS は不変)。
/// 設計・計算根拠は `docs/team/proposals/2027-01-04_長期の記録リワード_こよみと多様性とカプセルと回数クラブ_設計.md`。
library;

import 'dart:convert';
import 'dart:math';

import 'package:toris_core/toris_core.dart' as core;

import 'attachment.dart' show dayKeyOf;
import 'garden_state.dart';
import 'plant_season.dart';

// ── 植物の季節(#71 とのつなぎ目)────────────────────────────────

/// 植物のその月の姿のうち、暦に書くもの。
enum PlantMoment { bloom, fruit }

/// [plantId] の [month] の姿のうち、暦に書くもの(花・実)。**#71 の季節表(`kPlantPhenology`)を引くだけ。表は二重に持たない。**
///
/// 何も書かない場合(null):
///  - [enabled] が false(= `PLANT_SEASONS` がオフ。季節の絵を見せていないので、咲いた姿も記録しない)。
///  - 表に無い植物(松など)。
///  - 月の根拠が「おおよそ」(`sure: false`)のもの。**出典で確かめていない月を、実際にあった日として暦に書かない。**
///  - 蕾・緑・紅葉・休み(暦に書くのは花と実だけ)。
PlantMoment? plantMomentOf(
  String plantId,
  int month, {
  bool enabled = kPlantSeasons,
}) {
  if (!enabled) return null;
  final p = kPlantPhenology[plantId];
  if (p == null || !p.sure) return null;
  return switch (p.at(month)) {
    SeasonState.bloom => PlantMoment.bloom,
    SeasonState.fruit || SeasonState.fruitBare => PlantMoment.fruit,
    _ => null,
  };
}

/// 植物のその月が「花」「実」かを返す窓。**つなぎ目はここ1か所だけ**(既定は [plantMomentOf] =
/// #71 の季節表。試験は差し替える)。
///
/// 記録は**実際の今日の月**([LongRecordGarden.recordLongToday] の `now.month`)で引く。開発用の月の固定
/// (`PLANT_SEASON_MONTH`)は見た目を確かめるためのもので、暦には効かない(偽の日を書かない)。
/// 過去の分は書かない(この関数が呼ばれるのは「いま開いた日」だけ)。
PlantMoment? Function(String plantId, int month) plantMomentLookup =
    (plantId, month) => plantMomentOf(plantId, month);

// ── 回数クラブの節目 ─────────────────────────────────────────────

/// 種ごとの来訪回数の節目。
const List<int> kSpeciesClubs = [10, 50, 100];

/// 庭全体の来訪回数の節目。
const List<int> kGardenClubs = [10, 50, 100, 300, 1000];

/// 回数クラブの鍵。庭全体は `*|n`、種は `鳥ID|n`。
String clubKey(String who, int n) => '$who|$n';

// ── カプセル ─────────────────────────────────────────────────────

/// 封をしておける数(保存の大きさを抑える。開いたものを「しまう」と空く)。
const int kCapsuleCap = 12;

/// 手紙の長さの上限(文字)。
const int kCapsuleTextMax = 200;

/// 開く日は、封をした日から最大この日数先まで。
const int kCapsuleMaxDays = 365 * 3;

/// 封をした日の庭のスナップショット(実際の数字だけ)。
class CapsuleSnap {
  final int met; // 会った鳥の種数
  final int visits; // 数えている来訪の回数(この機能が入ってから)
  final int diversity; // 多様性指数(0〜100)
  const CapsuleSnap(this.met, this.visits, this.diversity);

  Map<String, dynamic> toJson() => {'m': met, 'v': visits, 'd': diversity};
}

class Capsule {
  final int id;
  final String sealedDay; // YYYY-MM-DD
  final String openDay; // YYYY-MM-DD(この日から開けられる。過ぎても、いつ開いてもよい)
  final String text;
  final CapsuleSnap snap;
  String? openedDay;

  Capsule(
    this.id,
    this.sealedDay,
    this.openDay,
    this.text,
    this.snap, {
    this.openedDay,
  });

  /// [today](YYYY-MM-DD)に開けるか。日付の文字列は並べると大小になる。
  bool canOpen(String today) => today.compareTo(openDay) >= 0;

  Map<String, dynamic> toJson() => {
    'i': id,
    's': sealedDay,
    'o': openDay,
    't': text,
    'n': snap.toJson(),
    if (openedDay != null) 'p': openedDay,
  };
}

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

int _yearOf(String day) => int.parse(day.substring(0, 4));

// ── 多様性指数 ───────────────────────────────────────────────────

/// 「満開」の節目(0〜1)。**これ以上は数字を見せない**(100%を目指す圧を作らない)。
const double kFullBloomAt = 0.85;

/// 多様性指数の計算結果。
class Diversity {
  /// その土地で会った鳥の種数。
  final int met;

  /// その土地を好む鳥の種数(=その庭が呼びうる種の数。`core.landBirds`)。
  final int pool;
  const Diversity(this.met, this.pool);

  /// 0〜1。**種の数だけ**で決まる。同じ鳥が何回来ても変わらない。
  double get ratio => pool == 0 ? 0 : min(1.0, met / pool);

  /// 0〜100(切り捨て)。
  int get percent => (ratio * 100).floor();

  /// 満開の節目に届いたか。届いたら、数字ではなく「満開」を見せる。
  bool get fullBloom => pool > 0 && ratio >= kFullBloomAt;
}

/// 庭 [g] のいまの土地の多様性。**会った種の数 ÷ その土地を好む種の数**(会った = 図鑑に載った)。
/// 来訪の回数は入れない(総数ではなく多様さ)。会った種は減らないので、指数も減らない。
Diversity diversityOf(Garden g) {
  final land = core.landBirds(g.biomeId, g.data.birds);
  var met = 0;
  for (final b in land) {
    if (g.discovered.contains(b) || (g.observed[b] ?? 0) > 0) met++;
  }
  return Diversity(met, land.length);
}

/// 全体で会った鳥の種数(土地を問わない)。
int metSpecies(Garden g) => [
  for (final b in g.data.birds.keys)
    if (g.discovered.contains(b) || (g.observed[b] ?? 0) > 0) b,
].length;

// ── 本体 ─────────────────────────────────────────────────────────

class LongRecord {
  /// 年 → 鳥 → その年に初めて庭で声を聞いた日(来てくれた日・声が聞こえた日)。
  final Map<int, Map<String, String>> songFirst = {};

  /// 年 → 植物 → その年に初めて咲いているのを見た日。
  final Map<int, Map<String, String>> bloomFirst = {};

  /// 年 → 植物 → その年に初めて実っているのを見た日。
  final Map<int, Map<String, String>> fruitFirst = {};

  /// 鳥 → 数えた来訪の回数(この機能が入ってから。減らない)。
  final Map<String, int> visits = {};

  /// 回数クラブ: 鍵([clubKey]) → 届いた日。
  final Map<String, String> clubs = {};

  /// 土地 → 多様性が「満開」に届いた日。**一度届いたら残る**(戻さない)。
  final Map<String, String> fullBloom = {};

  /// 種タイムカプセル。
  final List<Capsule> capsules = [];

  bool get isEmpty =>
      songFirst.isEmpty &&
      bloomFirst.isEmpty &&
      fruitFirst.isEmpty &&
      visits.isEmpty &&
      fullBloom.isEmpty &&
      capsules.isEmpty;

  int get totalVisits => visits.values.fold(0, (a, b) => a + b);

  // ── 初鳴き・初花 ──

  /// 鳥 [bird] の声を [day] に聞いた。その年に初めてなら書く(2回目以降は何もしない)。
  bool recordSong(String bird, String day) =>
      _firstOfYear(songFirst, bird, day);

  /// いま庭に植わっている [planted] のうち、[month] に咲いている・実っているものを書く。
  /// 返すのは新しく書いた件数。**季節の姿を窓([plantMomentLookup])が言わなければ何も書かない。**
  int recordPlants(Iterable<String> planted, String day, int month) {
    var n = 0;
    for (final p in planted) {
      switch (plantMomentLookup(p, month)) {
        case PlantMoment.bloom:
          if (_firstOfYear(bloomFirst, p, day)) n++;
        case PlantMoment.fruit:
          if (_firstOfYear(fruitFirst, p, day)) n++;
        case null:
          break;
      }
    }
    return n;
  }

  static bool _firstOfYear(
    Map<int, Map<String, String>> into,
    String id,
    String day,
  ) {
    if (!_ymd.hasMatch(day)) return false;
    final y = _yearOf(day);
    final m = into.putIfAbsent(y, () => {});
    if (m.containsKey(id)) return false;
    m[id] = day;
    return true;
  }

  /// 暦に載る年(新しい順)。
  List<int> get years {
    final s = <int>{
      ...songFirst.keys,
      ...bloomFirst.keys,
      ...fruitFirst.keys,
    }.toList()..sort((a, b) => b.compareTo(a));
    return s;
  }

  // ── 回数クラブ ──

  /// 鳥 [bird] が来てくれた(実際の来訪)。回数を1つ進め、新しく届いた節目の鍵を返す。
  List<String> recordVisit(String bird, String day) {
    visits[bird] = (visits[bird] ?? 0) + 1;
    final fresh = <String>[];
    for (final n in kSpeciesClubs) {
      if (visits[bird]! >= n) {
        final k = clubKey(bird, n);
        if (!clubs.containsKey(k)) {
          clubs[k] = day;
          fresh.add(k);
        }
      }
    }
    final total = totalVisits;
    for (final n in kGardenClubs) {
      if (total >= n) {
        final k = clubKey('*', n);
        if (!clubs.containsKey(k)) {
          clubs[k] = day;
          fresh.add(k);
        }
      }
    }
    return fresh;
  }

  /// 鳥 [bird] が届いた、いちばん大きい節目(無ければ null)。
  int? topClub(String bird) {
    int? top;
    for (final n in kSpeciesClubs) {
      if (clubs.containsKey(clubKey(bird, n))) top = n;
    }
    return top;
  }

  /// 庭全体で届いた節目(小さい順)。
  List<int> get gardenClubs => [
    for (final n in kGardenClubs)
      if (clubs.containsKey(clubKey('*', n))) n,
  ];

  // ── 多様性 ──

  /// いまの庭が満開に届いていれば、その日を書く(初めて届いたときだけ true)。
  bool checkFullBloom(Garden g, String day) {
    final d = diversityOf(g);
    if (!d.fullBloom || fullBloom.containsKey(g.biomeId)) return false;
    fullBloom[g.biomeId] = day;
    return true;
  }

  // ── カプセル ──

  /// 封をする。日付が今日より後・[kCapsuleMaxDays] 以内・手紙が空でない・枠に空きがあるときだけ。
  /// 失敗は理由を返す(`null` = 封をした)。
  String? seal(String text, DateTime today, DateTime open, CapsuleSnap snap) {
    final body = text.trim();
    if (body.isEmpty) return 'empty';
    if (capsules.length >= kCapsuleCap) return 'full';
    final t0 = DateTime(today.year, today.month, today.day);
    final o0 = DateTime(open.year, open.month, open.day);
    if (!o0.isAfter(t0)) return 'past';
    if (o0.difference(t0).inDays > kCapsuleMaxDays) return 'far';
    final clipped = body.runes.length > kCapsuleTextMax
        ? String.fromCharCodes(body.runes.take(kCapsuleTextMax))
        : body;
    final id = capsules.isEmpty ? 1 : capsules.map((c) => c.id).reduce(max) + 1;
    capsules.add(Capsule(id, dayKeyOf(t0), dayKeyOf(o0), clipped, snap));
    return null;
  }

  /// 開ける。まだ日が来ていなければ null(**日が過ぎていれば、いつ開いてもよい。罰も期限も無い**)。
  Capsule? open(int id, String today) {
    for (final c in capsules) {
      if (c.id != id) continue;
      if (!c.canOpen(today)) return null;
      c.openedDay ??= today;
      return c;
    }
    return null;
  }

  /// しまう(取り消す)。封をしたものも、開いたものも、いつでも消せる。
  bool discard(int id) {
    final n = capsules.length;
    capsules.removeWhere((c) => c.id == id);
    return capsules.length != n;
  }

  // ── 保存 ──

  String toJsonString() => jsonEncode({
    'v': 1,
    'song': _yearsJson(songFirst),
    'bloom': _yearsJson(bloomFirst),
    'fruit': _yearsJson(fruitFirst),
    'visits': visits,
    'clubs': clubs,
    'full': fullBloom,
    'caps': [for (final c in capsules) c.toJson()],
  });

  static Map<String, dynamic> _yearsJson(Map<int, Map<String, String>> m) => {
    for (final e in m.entries) '${e.key}': e.value,
  };

  /// 読めないものは静かに捨てる(落ちない)。
  static LongRecord fromJsonString(String? raw) {
    final r = LongRecord();
    if (raw == null) return r;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return r;
      _readYears(m['song'], r.songFirst);
      _readYears(m['bloom'], r.bloomFirst);
      _readYears(m['fruit'], r.fruitFirst);
      final v = m['visits'];
      if (v is Map) {
        v.forEach((k, n) {
          if (n is num && n > 0) r.visits['$k'] = n.toInt();
        });
      }
      for (final (name, into) in [('clubs', r.clubs), ('full', r.fullBloom)]) {
        final x = m[name];
        if (x is Map) {
          x.forEach((k, d) {
            if (d is String && _ymd.hasMatch(d)) into['$k'] = d;
          });
        }
      }
      final caps = m['caps'];
      if (caps is List) {
        for (final c in caps) {
          if (c is! Map) continue;
          final id = c['i'], s = c['s'], o = c['o'], t = c['t'], n = c['n'];
          if (id is int &&
              s is String &&
              o is String &&
              t is String &&
              _ymd.hasMatch(s) &&
              _ymd.hasMatch(o)) {
            final sn = n is Map
                ? CapsuleSnap(
                    (n['m'] as num?)?.toInt() ?? 0,
                    (n['v'] as num?)?.toInt() ?? 0,
                    (n['d'] as num?)?.toInt() ?? 0,
                  )
                : const CapsuleSnap(0, 0, 0);
            final p = c['p'];
            r.capsules.add(
              Capsule(
                id,
                s,
                o,
                t,
                sn,
                openedDay: p is String && _ymd.hasMatch(p) ? p : null,
              ),
            );
          }
        }
      }
    } catch (_) {
      // 読めなければ空から始める(記録が無いだけ)。
    }
    return r;
  }

  static void _readYears(dynamic src, Map<int, Map<String, String>> into) {
    if (src is! Map) return;
    src.forEach((y, mm) {
      final year = int.tryParse('$y');
      if (year == null || mm is! Map) return;
      mm.forEach((id, d) {
        if (d is String && _ymd.hasMatch(d)) {
          into.putIfAbsent(year, () => {})['$id'] = d;
        }
      });
    });
  }
}

/// 庭の1日ぶんの記録(`Garden.catchUp` から呼ぶ)。**確率・来訪の結果には触れない。**
extension LongRecordGarden on Garden {
  /// 来てくれた鳥([arrivals])と声が聞こえた鳥([heardNow])を書く。
  void recordLongArrivals(
    Iterable<String> arrivals,
    Iterable<String> heardNow,
    String day,
  ) {
    for (final b in arrivals) {
      longRec.recordSong(b, day);
      longRec.recordVisit(b, day);
    }
    for (final b in heardNow) {
      longRec.recordSong(b, day);
    }
  }

  /// 開いたときの記録(植物の暦・満開)。
  void recordLongToday(DateTime now) {
    final day = dayKeyOf(now);
    longRec.recordPlants(planted, day, now.month);
    longRec.checkFullBloom(this, day);
  }

  /// カプセルに添える、いまの庭の数字。
  CapsuleSnap capsuleSnapNow() => CapsuleSnap(
    metSpecies(this),
    longRec.totalVisits,
    diversityOf(this).percent,
  );
}
