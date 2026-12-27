/// 30日以降の愛着(issue #61): **推し鳥**・**週の手紙**・**見つけたつながり**。
///
/// 守ること(交渉不能の5原則):
///  - **来訪の確率・到来の仕組みには1ビットも触れない。** 推しは「見せ方」だけを変える
///    (推しだから来やすい、は作らない)。
///  - **実際にあった記録だけ**。来た日・そばに来てくれた日・つながりを見つけた日は、起きたときに
///    端末へ書く。この機能が入る前のことは、日付をでっち上げない(手紙は空のまま黙る)。
///  - **罰しない・急かさない**。読まなくても、推しを選ばなくても、何も失わない。
///    連続日数・赤い印・未達の表示は無い。つながりは**数だけ**で、全体の何%かは言わない。
///  - 鳥同士の関係(寄り添い・追い払い)は、庭で実際に起きたと記録していないので、書かない。
///
/// 端末ローカルの保存(セーブコードには入れない。Python 側の SAVE_KEYS を変えずに済ませる)。
library;

import 'dart:convert';

import 'package:toris_core/toris_core.dart' as core;

import '../i18n.dart';
import 'garden_state.dart';

/// 来訪の記録の上限(古いものから捨てる)。手紙が見るのは直近の数週間だけ。
const int kLogCap = 600;

/// 記録の1件。[close] が false なら「庭に来てくれた」、true なら「そばに来てくれた」。
class LogEvent {
  final String day; // YYYY-MM-DD
  final String bird;
  final bool close;
  const LogEvent(this.day, this.bird, {this.close = false});

  Map<String, dynamic> toJson() => {'d': day, 'b': bird, if (close) 'c': 1};
}

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String dayKeyOf(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 庭の記録。来訪・そばに来てくれた日・見つけたつながり。**増える一方**(減らさない)。
class GardenLog {
  final List<LogEvent> events = [];

  /// 見つけたつながり → 見つけた日。鍵は `鳥|p:植物` か `鳥|i:虫`
  /// (鳥の「好きなもの」のうち、あなたの庭で実際につながったもの)。
  final Map<String, String> links = {};

  bool get isEmpty => events.isEmpty && links.isEmpty;

  /// 同じ日・同じ鳥・同じ種類は1件だけ。
  void _add(LogEvent e) {
    final dup = events.any((x) => x.day == e.day && x.bird == e.bird && x.close == e.close);
    if (dup) return;
    events.add(e);
    if (events.length > kLogCap) events.removeRange(0, events.length - kLogCap);
  }

  void addVisit(String bird, String day) => _add(LogEvent(day, bird));
  void addClose(String bird, String day) => _add(LogEvent(day, bird, close: true));

  /// 新しく見つかったつながりだけ書く。書いた鍵を返す。
  List<String> addLinks(Iterable<String> keys, String day) {
    final fresh = <String>[];
    for (final k in keys) {
      if (links.containsKey(k)) continue;
      links[k] = day;
      fresh.add(k);
    }
    return fresh;
  }

  String toJsonString() => jsonEncode({
        'events': [for (final e in events) e.toJson()],
        'links': links,
      });

  /// 読めないものは静かに捨てる(落ちない)。
  static GardenLog fromJsonString(String? raw) {
    final log = GardenLog();
    if (raw == null) return log;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return log;
      final ev = m['events'];
      if (ev is List) {
        for (final e in ev) {
          if (e is! Map) continue;
          final d = e['d'], b = e['b'];
          if (d is String && b is String && _ymd.hasMatch(d) && b.isNotEmpty) {
            log.events.add(LogEvent(d, b, close: e['c'] == 1));
          }
        }
        if (log.events.length > kLogCap) {
          log.events.removeRange(0, log.events.length - kLogCap);
        }
      }
      final ls = m['links'];
      if (ls is Map) {
        ls.forEach((k, v) {
          if (v is String && _ymd.hasMatch(v)) log.links['$k'] = v;
        });
      }
    } catch (_) {
      // 読めなければ空から始める(記録が無いだけ)。
    }
    return log;
  }
}

// ── つながり ───────────────────────────────────────────────────────

/// いまの庭で、[birdId] が**実際につながっている**もの(食べる植物・虫)の鍵。
/// 判定は `why_came.dart` と同じ食物網(`Garden.web`)だけ。無ければ空(でっち上げない)。
List<String> linkKeysFor(Garden g, String birdId) {
  final w = g.web;
  final out = <String>[];
  for (final l in w.birdLinks[birdId] ?? const <core.FoodLink>[]) {
    if (l.kind == 'plant' && g.planted.contains(l.id) && w.plants.containsKey(l.id)) {
      out.add('$birdId|p:${l.id}');
    } else if (l.kind == 'insect') {
      final eats = w.insectLinks[l.id];
      if (eats != null && eats.isNotEmpty) out.add('$birdId|i:${l.id}');
    }
  }
  return out;
}

/// いま庭にいる鳥(と、来てくれた鳥)について、見つかったつながりを書く。**新しく見つかった鍵**を返す。
List<String> recordLinks(Garden g, Iterable<String> birds, String day) {
  final keys = <String>[];
  for (final b in birds) {
    if (!g.data.birds.containsKey(b)) continue;
    keys.addAll(linkKeysFor(g, b));
  }
  return g.log.addLinks(keys, day);
}

/// 図鑑の「つながり」: 鳥 [birdId] について見つかったつながりの名前(植物 → 虫の順)。
List<String> foundLinkNames(Garden g, String birdId) {
  final plants = <String>[], insects = <String>[];
  for (final k in g.log.links.keys) {
    if (!k.startsWith('$birdId|')) continue;
    final rest = k.substring(birdId.length + 1);
    if (rest.startsWith('p:')) {
      final id = rest.substring(2);
      plants.add('${g.data.plants[id]?['icon'] ?? '🌱'} ${nameOf(g.data.plants[id], id)}');
    } else if (rest.startsWith('i:')) {
      final id = rest.substring(2);
      insects.add('🐛 ${nameOf(g.data.insects[id], id)}');
    }
  }
  return [...plants..sort(), ...insects..sort()];
}

/// 見つけたつながりの数(**数だけ**。全体の何%かは言わない)。
int linkCount(Garden g) => g.log.links.length;

// ── 推し鳥 ─────────────────────────────────────────────────────────

/// 推しにできるのは、**図鑑に載っている鳥**(会ったことのある鳥)だけ。
bool canFavorite(Garden g, String birdId) =>
    g.data.birds.containsKey(birdId) &&
    (g.discovered.contains(birdId) || (g.observed[birdId] ?? 0) > 0);

/// 推しの鳥が、いま庭にいるか。
bool favoriteHere(Garden g) => g.favorite != null && g.visiting.contains(g.favorite);

/// 推しが来てくれたときの一文。**実際の来訪**([arrivals] に推しがいるとき)だけ。無ければ null。
/// 会えた日数(`birdDays` の実数)が2日以上なら添える。
String? favoriteArrivalLine(Garden g, Iterable<String> arrivals) {
  final f = g.favorite;
  if (f == null || !arrivals.contains(f) || !g.data.birds.containsKey(f)) return null;
  return favoriteArrivalText(g.labelFor(f), g.birdDays[f] ?? 0);
}

// ── 週の手紙 ───────────────────────────────────────────────────────

/// 週は月曜はじまり。[d] を含む週の月曜(時刻なし)。
DateTime weekStartOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// 手紙の中身(記録から数えたものだけ)。
class WeekLetter {
  final DateTime start; // 月曜
  final DateTime end; // 日曜
  final List<String> visited; // 庭に来てくれた鳥(来た順・重複なし)
  final Map<String, int> close; // そばに来てくれた鳥 → その週の回数
  final List<String> newLinks; // その週に見つかったつながりの鍵

  const WeekLetter(this.start, this.end, this.visited, this.close, this.newLinks);

  bool get isEmpty => visited.isEmpty && close.isEmpty && newLinks.isEmpty;
}

/// [now] より前の、**いちばん最近の1週間(月曜〜日曜)**の手紙。記録が無ければ null
/// (空の手紙は作らない。「何も無かった」と責めもしない)。
WeekLetter? weekLetter(Garden g, DateTime now) {
  final end = weekStartOf(now).subtract(const Duration(days: 1));
  final start = DateTime(end.year, end.month, end.day - 6);
  final a = dayKeyOf(start), b = dayKeyOf(end);
  bool inWeek(String d) => d.compareTo(a) >= 0 && d.compareTo(b) <= 0;
  final visited = <String>[];
  final close = <String, int>{};
  for (final e in g.log.events) {
    if (!inWeek(e.day)) continue;
    if (e.close) {
      close[e.bird] = (close[e.bird] ?? 0) + 1;
    } else if (!visited.contains(e.bird)) {
      visited.add(e.bird);
    }
  }
  final fresh = [
    for (final e in g.log.links.entries)
      if (inWeek(e.value)) e.key
  ]..sort();
  final l = WeekLetter(start, end, visited, close, fresh);
  return l.isEmpty ? null : l;
}

/// 手紙に出す鳥の呼び名。**常連さん1羽の名前**(ほかの面と同じ。`Garden.labelFor`)。
String _birdName(Garden g, String id) => g.labelFor(id);

String _linkSentence(Garden g, String key) {
  final i = key.indexOf('|');
  final bird = key.substring(0, i), rest = key.substring(i + 1);
  final food = rest.substring(2);
  final foodName = rest.startsWith('p:')
      ? nameOf(g.data.plants[food], food)
      : nameOf(g.data.insects[food], food);
  return linkFoundText(nameOf(g.data.birds[bird], bird), foodName, insect: rest.startsWith('i:'));
}

/// 手紙の本文(段落ごと)。**記録にあることだけ**。
List<String> letterParagraphs(Garden g, WeekLetter l) {
  final out = <String>[
    letterOpening(letterDay(l.start), letterDay(l.end)),
  ];
  if (l.visited.isNotEmpty) {
    out.add(letterVisited([for (final b in l.visited) _birdName(g, b)]));
  }
  if (l.close.isNotEmpty) {
    out.add(letterClose([
      for (final e in l.close.entries) (_birdName(g, e.key), e.value)
    ]));
  }
  final f = g.favorite;
  if (f != null && (l.visited.contains(f) || l.close.containsKey(f))) {
    out.add(letterFavorite(_birdName(g, f)));
  }
  if (l.newLinks.isNotEmpty) {
    out.add(letterLinksHead());
    for (final k in l.newLinks.take(3)) {
      out.add('• ${_linkSentence(g, k)}');
    }
    if (l.newLinks.length > 3) out.add(letterMore(l.newLinks.length - 3));
  }
  out.add(letterClosing());
  return out;
}
