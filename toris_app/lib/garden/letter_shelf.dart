/// 週の手紙の「しまっておく棚」(issue #128)。届いた手紙を、**届いた文面のまま**とっておく。
///
/// 守ること:
///  - **作り直さない。** 保存されていない過去の週は、今の記録から再構成しない(当時届いた手紙と
///    違う文面を「あの週の手紙」として出すことになるため)。保存が始まる前の週は、入口にも一覧にも出ない。
///  - **書き換えない。** 手紙になるのは**終わった週**(月〜日)だけ。同じ週は1通だけで、
///    あとから記録・名前が変わっても、しまった文面は変わらない(`keep` は既にあれば何もしない)。
///  - **消さない。** 上限も失効も無い(週1通・短い文章)。消える記録は「罰しない」に反する。
///  - 赤い印・未読・通数・連続週数・通知は無い。一覧は各手紙の対象週の日付だけ。
///
/// 端末ローカルの保存(セーブコードには入れない。Python 側の SAVE_KEYS を変えずに済ませる)。
/// 旧セーブには無いだけで、無ければ空の棚から始まる(ほかの記録には触れない)。
library;

import 'dart:convert';

import 'attachment.dart' show dayKeyOf, weekStartOf;
import 'garden_state.dart';

final RegExp _ymdKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// しまった手紙1通。[week] は対象週の月曜(YYYY-MM-DD)。[lines] は届いた文面(段落ごと)。
class SavedLetter {
  final String week;
  final List<String> lines;
  const SavedLetter(this.week, this.lines);

  DateTime get start {
    final p = week.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  DateTime get end => DateTime(start.year, start.month, start.day + 6);
}

class LetterShelf {
  final Map<String, SavedLetter> _byWeek = {};

  bool get isEmpty => _byWeek.isEmpty;
  bool has(String week) => _byWeek.containsKey(week);
  SavedLetter? of(String week) => _byWeek[week];

  /// しまう。その週が既にあれば**何もしない**(冪等・書き換えなし)。しまったら true。
  bool keep(String week, List<String> lines) {
    if (!_ymdKey.hasMatch(week) || lines.isEmpty || _byWeek.containsKey(week)) return false;
    _byWeek[week] = SavedLetter(week, List.unmodifiable(lines));
    return true;
  }

  /// [now] の週より前に**終わった週のうち、直近の1週より前**の手紙(新しい順)。
  /// 直近の1週は、庭の「お手紙」入口がもう出している。
  List<SavedLetter> past(DateTime now) {
    final latest = dayKeyOf(weekStartOf(now).subtract(const Duration(days: 7)));
    return [
      for (final l in _byWeek.values)
        if (l.week.compareTo(latest) < 0) l
    ]..sort((a, b) => b.week.compareTo(a.week));
  }

  String toJsonString() => jsonEncode({
        'v': 1,
        'letters': [
          for (final k in (_byWeek.keys.toList()..sort()))
            {'w': k, 'p': _byWeek[k]!.lines}
        ],
      });

  /// 読めないものは静かに捨てる(落ちない)。
  static LetterShelf fromJsonString(String? raw) {
    final s = LetterShelf();
    if (raw == null) return s;
    try {
      final m = jsonDecode(raw);
      final ls = m is Map ? m['letters'] : null;
      if (ls is List) {
        for (final e in ls) {
          if (e is! Map) continue;
          final w = e['w'], p = e['p'];
          if (w is String && p is List) {
            s.keep(w, [for (final x in p) if (x is String) x]);
          }
        }
      }
    } catch (_) {
      // 読めなければ空から始める(しまった手紙が無いだけ)。
    }
    return s;
  }
}

/// 庭画面・こよみの入口の表示条件(1か所)。**しまってある過去の手紙があるときだけ**。
bool hasPastLetters(Garden g, [DateTime? now]) =>
    g.letters.past(now ?? DateTime.now()).isNotEmpty;
