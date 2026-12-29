/// 庭の歩み(issue #93)。**実際に記録のある出来事だけ**を日付順に並べた、読むだけの年表。
///
/// 図鑑・常連さんの羽根・初花暦・植えた日に点在する記録を、1か所で時系列に読めるようにする。
/// 新しい記録は作らない・保存形式は変えない(**読み取り専用**。確率・来訪・登録・たねには触れない)。
///
/// 守ること(交渉不能の5原則・#87/#91 の規律):
///  - **日付のある記録だけ**を並べる。日付の無い記録(前の版から移したもの)に日付を作らない。
///    それらは並べず、「前の版の記録から」と1行だけ添える。
///  - **因果を言わない**(「この植物のおかげで来た」は書かない)。植えた日と鳥が会えた日は別の行に並ぶだけ。
///  - 連続日数・空白の強調・「あと○件」・期限・赤い印・通知は無い。空の期間は何も書かない。
///  - 新しい出来事が起きたときに、次に開いたとき自然に1行増える(常時処理は無い)。
library;

import '../i18n.dart';
import 'elapsed_marks.dart' show year1ShownByElapsed;
import 'garden_state.dart';
import 'species_milestone.dart';
import 'stopped_milestone.dart';
import 'regulars.dart' show bondTierName, keeperTitle, kKeeperTiers, markText;

enum WalkKind { firstMet, bond, mark, bloom, fruit, planted, companion, twin, keeper, reunion, species, stopped }

/// 年表の1行。[day] は必ず `yyyy-MM-dd`(日付の無いものはここに入らない)。
class WalkEntry {
  final String day;
  final WalkKind kind;
  final String id; // 鳥ID または植物ID
  final String? detail; // bond: 段(1〜5)、mark: 節目の鍵
  const WalkEntry(this.day, this.kind, this.id, [this.detail]);
}

/// 庭の歩み。[entries] は新しい日が先(同じ日は種類→IDの順で固定)。
class GardenWalk {
  final List<WalkEntry> entries;

  /// 日付の無い記録(前の版から移したもの)があるか。件数は言わない。
  final bool hasUndated;
  const GardenWalk(this.entries, this.hasUndated);
}

final RegExp _ymd = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 庭 [g] の歩みを組む。**読むだけ**(状態は変えない)。
///
/// [stoppedDays] はネイティブの「止めた朝」の日付一覧(任意。無ければ止めた朝の節目の行は出ない)。
GardenWalk gardenWalk(Garden g, {List<String> stoppedDays = const []}) {
  final out = <WalkEntry>[];
  var undated = false;

  // 種ごとの初めて会えた日。
  for (final b in g.birdDays.keys) {
    if ((g.birdDays[b] ?? 0) <= 0) continue;
    final d = g.firstMetDay[b];
    if (d != null && _ymd.hasMatch(d)) {
      out.add(WalkEntry(d, WalkKind.firstMet, b));
    } else {
      undated = true;
    }
  }

  // 常連さん: 段が上がった羽根・節目(日付のあるものだけ)。
  for (final e in g.book.regs.entries) {
    for (final f in e.value.feathers) {
      if (_ymd.hasMatch(f.day)) {
        out.add(WalkEntry(f.day, WalkKind.bond, e.key, '${f.tier}'));
      } else {
        undated = true;
      }
    }
    final hideYear1 = year1ShownByElapsed(e.value.firstDay, DateTime.now());
    for (final m in e.value.marks.entries) {
      if (hideYear1 && m.key == 'year1') continue; // 1年は365日の計算日に寄せる(保存値は残す。#120)
      if (_ymd.hasMatch(m.value)) {
        out.add(WalkEntry(m.value, WalkKind.mark, e.key, m.key));
      } else {
        undated = true;
      }
    }
  }

  // 寄り添い(実際に起きた日と2種だけ。名前は見るときの現在の名前)。
  for (final c in g.book.scenes) {
    if (_ymd.hasMatch(c.day)) out.add(WalkEntry(c.day, WalkKind.companion, c.a, c.b));
  }

  // 並んで休んだ(相方。実際に起きた日と常連さんの種だけ。相方は数えない。#122)。
  for (final t in g.book.twins) {
    if (_ymd.hasMatch(t.day)) out.add(WalkEntry(t.day, WalkKind.twin, t.id));
  }

  // 30日以上ぶりに会えた日(#138)。保存が始まってから実際に起きた分だけ。過去分は作らない。
  for (final r in g.book.reunions) {
    if (_ymd.hasMatch(r.day)) out.add(WalkEntry(r.day, WalkKind.reunion, r.id, '${r.days}'));
  }

  // 来てくれた種の節目(#140)。保存せず、種ごとの初めて会った日から導く(順序が証明できる分だけ)。
  for (final m in speciesMilestones(g)) {
    out.add(WalkEntry(m.day, WalkKind.species, 'species', '${m.n}'));
  }

  // 鳥の声で止めた朝の節目(#154)。保存せず、止めた日の集合の昇順 N 番目から導く。
  for (final m in stoppedMilestones(stoppedDays)) {
    out.add(WalkEntry(m.day, WalkKind.stopped, 'stopped', '${m.n}'));
  }

  // 庭守りの称号に届いた日(#114)。日付のある段だけ。'' (記録を始める前に届いていた段)・壊れた値は並べず、
  // 日付も作らない。「前の版の記録から」の注記は出さない(称号は図鑑にそのまま残っている)。
  for (final e in g.book.keeperDays.entries) {
    if (e.key >= 1 && e.key <= kKeeperTiers.length && _ymd.hasMatch(e.value)) {
      out.add(WalkEntry(e.value, WalkKind.keeper, 'keeper', '${e.key}'));
    }
  }

  // 初花・初実り暦(その年はじめて見た日)。
  for (final (map, kind) in [
    (g.longRec.bloomFirst, WalkKind.bloom),
    (g.longRec.fruitFirst, WalkKind.fruit),
  ]) {
    for (final y in map.values) {
      for (final e in y.entries) {
        out.add(WalkEntry(e.value, kind, e.key));
      }
    }
  }

  // 植えた植物とその日(いま植わっていて、植えた日の記録があるものだけ)。
  for (final p in g.planted) {
    final d = g.plantedOn[p];
    if (d != null && _ymd.hasMatch(d)) {
      out.add(WalkEntry(d, WalkKind.planted, p));
    } else {
      undated = true;
    }
  }

  out.sort((a, b) {
    final c = b.day.compareTo(a.day); // 新しい日が先
    if (c != 0) return c;
    final k = a.kind.index.compareTo(b.kind.index);
    if (k != 0) return k;
    final i = a.id.compareTo(b.id);
    return i != 0 ? i : (a.detail ?? '').compareTo(b.detail ?? '');
  });
  return GardenWalk(out, undated);
}

// ── 文言(日本語・英語)────────────────────────────────────────────

bool get _ja => L10n.lang.value == Lang.ja;

String walkEntryTitle() => _ja ? '🧭 庭の歩み' : '🧭 Your garden’s walk';
String walkEntrySub() => _ja
    ? '会えた日・羽根・初花・植えた日・寄り添い・庭守りの称号を、日付順に。見たいときだけ。'
    : 'First meetings, feathers, first blooms, planting days, companions and keeper titles, in date order. Only when you want to look.';
String walkTitle() => _ja ? '庭の歩み' : 'Garden walk';
String walkNote() => _ja
    ? 'ここにあるのは、記録に日付が残っていることだけです。いつ何があったかを並べているだけで、何が何のおかげかは言いません。'
    : 'Only things with a recorded date are listed. This just lines up what happened and when — it never says what caused what.';
String walkEmpty() => _ja
    ? 'まだ並べるものはありません。庭で何かあったときに、自然に1行増えます。'
    : 'Nothing to list yet. A line is added by itself when something happens in the garden.';
String walkUndatedNote() => _ja
    ? '前の版の記録から移したものには、日付がありません。ここには並べていません(図鑑にはそのまま残っています)。'
    : 'Records carried over from an earlier version have no date, so they are not listed here (they are still in your dex).';

String walkLine(WalkEntry e, Garden g) {
  final bird = nameOf(g.data.birds[e.id], e.id);
  final plant = '${g.data.plants[e.id]?['icon'] ?? '🌱'} ${nameOf(g.data.plants[e.id], e.id)}';
  switch (e.kind) {
    case WalkKind.firstMet:
      return _ja ? '$bird に初めて会えました' : 'Met $bird for the first time';
    case WalkKind.bond:
      final tier = bondTierName(int.tryParse(e.detail ?? '') ?? 0);
      final n = g.book.nameOf(e.id);
      final who = (n == null || n.isEmpty) ? bird : individualLabel(bird, n);
      return _ja ? '$who と「$tier」になりました(羽根を1枚)' : '$who — now "$tier" (one feather)';
    case WalkKind.mark:
      return '$bird: ${markText(e.detail ?? '')}';
    case WalkKind.companion:
      final other = e.detail ?? '';
      String who(String id) {
        final n = g.book.nameOf(id);
        final sp = nameOf(g.data.birds[id], id);
        return (n == null || n.isEmpty) ? sp : individualLabel(sp, n);
      }
      return _ja
          ? '${who(e.id)} と ${who(other)} が、近くで交互に背のびして、応え合うそぶりを見せました'
          : '${who(e.id)} and ${who(other)} stretched up in turn nearby, as if answering each other';
    case WalkKind.twin:
      // 画面で起きたことだけ。名前も関係も付けない(「夫婦」「つがい」と言わない)。声は足さない。
      final n = g.book.nameOf(e.id);
      final who = (n == null || n.isEmpty) ? bird : individualLabel(bird, n);
      return _ja
          ? '$who のそばに、同じ種の鳥がもう1羽来て、並んで休んでいました'
          : 'Another bird of the same species came by $who, and they rested side by side';
    case WalkKind.bloom:
      return _ja ? '$plant(花)をその年はじめて見ました' : 'First saw $plant (bloom) this year';
    case WalkKind.fruit:
      return _ja ? '$plant(実)をその年はじめて見ました' : 'First saw $plant (fruit) this year';
    case WalkKind.planted:
      return _ja ? '$plant を植えました' : 'Planted $plant';
    case WalkKind.reunion:
      // 事実(間隔)だけ。理由・感情は言わない。文言は #136 の一文と同じ。
      return reunionText(g.labelFor(e.id), int.tryParse(e.detail ?? '') ?? 0);
    case WalkKind.species:
      return speciesMilestoneText(int.tryParse(e.detail ?? '') ?? 0, ja: _ja);
    case WalkKind.stopped:
      return stoppedMilestoneText(int.tryParse(e.detail ?? '') ?? 0, ja: _ja);
    case WalkKind.keeper:
      // 称号名と事実だけ。残り・次・達成率は言わない。
      final t = keeperTitle(int.tryParse(e.detail ?? '') ?? 0);
      return _ja ? '「$t」になりました' : 'Became “$t”';
  }
}
