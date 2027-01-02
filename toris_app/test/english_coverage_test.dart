/// 「英語に日本語が漏れない試験」の列挙漏れを、人手の約束ではなく機械で落とす(issue #181)。
///
/// 仕組み(根拠は `docs/team/proposals/2026-12-31_英語に日本語が漏れない試験の列挙漏れを機械で防ぐ_設計.md`):
///  1. **目録** — `lib/**/*.dart` の最上位の宣言(行頭から始まる関数・getter・class)のうち、
///     本文に言語の分岐(`Lang.ja` / `_ja` / `ja` / `_lj(`)がある物を、この試験自身がソースから数える。
///  2. **突き合わせ** — 目録の全件が、(a) 下の [_probes](英語で実際の文字を見る)か、
///     (b) 下の [_exempt](**理由付き**の対象外)のどちらかに載っていなければ落ちる。
///     載っているのに目録に無い(消した・名前を変えた)物も落ちる(古い登録を残さない)。
///  3. **実文字** — (a) は英語で呼んで日本語の文字が1つも出ないこと、日本語では英語と別の文が出ること。
///
/// 新しい文言関数を足すと、ここに足すまで赤になる。対象外に足すときは理由を書く(黙って除外できない)。
/// `tools/migration_audit.py`(構文)の判定は緩めていない。役割はそのまま(audit=構文、試験=実文字)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:toris_app/alarm/alarm.dart' show alarmBirds;
import 'package:toris_app/alarm/alarm_page.dart';
import 'package:toris_app/alarm/morning_card.dart';
import 'package:toris_app/garden/regulars_ui.dart';
import 'package:toris_app/garden/season_sets_card.dart';
import 'package:toris_core/toris_core.dart' as core;
import 'package:toris_app/alarm/reliability.dart';
import 'package:toris_app/garden/plant_ledger.dart';
import 'package:toris_app/garden/postcard.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/season_sets.dart';
import 'package:toris_app/garden/why_came.dart';
import 'package:toris_app/garden/connection_garden.dart';
import 'package:toris_app/garden/elapsed_marks.dart';
import 'package:toris_app/garden/milestone_card.dart';
import 'package:toris_app/garden/walk_card.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/species_milestone.dart';
import 'package:toris_app/garden/stopped_milestone.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/arrival_beats.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/eco_report.dart';
import 'package:toris_app/garden/first_bird.dart';
import 'package:toris_app/garden/home_widget.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/garden/elapsed_card.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/week_letter_door.dart';
import 'package:toris_app/credits.dart' show BirdCredit, setCreditsForTest;
import 'package:toris_app/i18n.dart';
import 'package:toris_app/main.dart' show TorisApp;
import 'package:toris_app/radio/radio_engine.dart';
import 'package:toris_app/radio/radio_page.dart';
import 'package:toris_app/ui/lang_button.dart';

final _jp = RegExp(r'[぀-ゟ゠-ヿ一-鿿＀-￯]');

// ── 1. 目録: ソースから数える ─────────────────────────────────────────

final _marker = RegExp(r'Lang\.ja|\b_ja\b|\bja\b|\b_lj\(');
final _declStart = RegExp(r'^(?![\s/})@]|import |export |part |library )\S');

/// 'garden/regulars.dart#markLine' の形の鍵 → 宣言の本文。
Map<String, String> inventory() {
  final out = <String, String>{};
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final rel = f.path.replaceAll(r'\', '/').replaceFirst('lib/', '');
    final lines = f.readAsLinesSync();
    final starts = [for (var i = 0; i < lines.length; i++) if (_declStart.hasMatch(lines[i])) i, lines.length];
    for (var k = 0; k + 1 < starts.length; k++) {
      final body = lines.sublist(starts[k], starts[k + 1]);
      // コメントの行(/// など)は数えない。
      final code = body.where((l) => !l.trimLeft().startsWith('//')).join('\n');
      if (!_marker.hasMatch(code)) continue;
      final head = body.first;
      final cls = RegExp(r'^(?:abstract\s+)?(?:class|mixin|enum|extension)\s+(\w+)').firstMatch(head);
      final name = cls?.group(1) ??
          RegExp(r'\bget\s+(\w+)').firstMatch(head)?.group(1) ??
          RegExp(r'(\w+)\s*(?:<[^>]*>)?\s*\(').allMatches(head).first.group(1)!;
      out['$rel#$name'] = code;
    }
  }
  return out;
}

// ── 2-a. 実文字を見る(英語・日本語で呼ぶ) ─────────────────────────────

const _d = '2026-12-01';
final _t = DateTime(2026, 12, 1);

final _plantLedger = PlantLedger('nandina', _d, 3, [
  const LedgerBird('hiyodori', 'Brown-eared Bulbul', 'Pyonta', 'fruit', 4, _d),
  const LedgerBird('mejiro', 'Japanese White-eye', null, null, 1, null),
]);


Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

/// 庭の歩みの全12種類の行を、実際に作って返す(`walk_card_all_kinds_test.dart` と同じ組み方)。
List<String> _walkLines() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  final birds = data.birds.keys.toList()..sort();
  final plants = data.plants.keys.toList()..sort();
  final g = Garden(data, biomeId: 'kyoto');
  final a = birds[0], b = birds[1];
  for (var i = 0; i < 5; i++) {
    g.birdDays[birds[i]] = 1;
    g.firstMetDay[birds[i]] = '2026-11-${(i + 1).toString().padLeft(2, '0')}';
  }
  g.book.regs[a] = Regular()
    ..feathers.add(const Feather(2, '2026-12-02'))
    ..marks['days10'] = '2026-12-03';
  g.book.reunions.add(ReunionRecord('2026-12-10', a, 40));
  g.longRec.bloomFirst[2026] = {plants[0]: '2026-12-04'};
  g.longRec.fruitFirst[2026] = {plants[0]: '2026-12-05'};
  g.planted.add(plants[0]);
  g.plantedOn[plants[0]] = '2026-12-06';
  g.book.scenes.add(CompanionRecord('2026-12-07', a, b));
  g.book.twins.add(TwinRecord('2026-12-08', a));
  g.book.keeperDays[1] = '2026-12-09';
  final stopped = [for (var i = 0; i < 7; i++) DateTime.utc(2030, 1, 1).add(Duration(days: i)).toIso8601String().substring(0, 10)];
  final es = gardenWalk(g, stoppedDays: stopped).entries;
  final kinds = es.map((e) => e.kind).toSet();
  if (kinds.length != WalkKind.values.length) {
    throw StateError('歩みの全種類が出ていない(試験の組み方): ${WalkKind.values.toSet().difference(kinds)}');
  }
  return [for (final e in es) walkLine(e, g)];
}

// ── 2-a'. 庭の実状態が要る文言(issue #183) ─────────────────────────────
//
// 本物のデータ(assets/data)で Garden を作り、**実際に起こりうる状態**だけを最小限に組む:
// 植える(`g.plant`)・会う(`discovered`/`birdDays`)・いま庭にいる(`visiting`)。
// 確率・判定・保存形式には触れない(本体は読むだけ。組み立ては試験の中に閉じる)。
// 見るのは「文が日本語で漏れないか」だけ。食物網のつながりは `whyLink` が決めたものをそのまま使う。

GardenData _realData() => GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

class _WhyCase {
  final Garden g;
  final String bird;
  final String plant;
  const _WhyCase(this.g, this.bird, this.plant);
}

/// 実際の庭で「つながりがある」状態を、条件ごとに探して組む(植物1本を植えるだけ)。
/// [part] = 部位つきの直接つながり / [insect] = 虫を通すつながり。決定的(ID順で最初に見つかったもの)。
_WhyCase _whyCase(GardenData data, {required bool insect, bool? part}) {
  final plants = data.plants.keys.toList()..sort();
  for (final p in plants) {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    if (!g.plant(p)) continue;
    for (final b in birdsForPlant(g, p)..sort()) {
      final l = whyLink(g, b);
      if (l == null || l.viaInsect != insect) continue;
      if (!insect && part != null && (l.part != null) != part) continue;
      return _WhyCase(g, b, l.plantId);
    }
  }
  throw StateError('試験の組み方: つながりのある庭が見つからない(insect=$insect part=$part)');
}

List<_WhyCase> _whyCases(GardenData data) => [
      _whyCase(data, insect: false, part: true),
      _whyCase(data, insect: false, part: false),
      _whyCase(data, insect: true),
    ];

/// つながりが無い庭(何も植えていない)と、その庭の鳥。
_WhyCase _noLinkCase(GardenData data) {
  final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
  final birds = _birdsWithoutLink(g)..sort();
  return _WhyCase(g, birds.first, '');
}

List<String> _birdsWithoutLink(Garden g) => [for (final b in g.data.birds.keys) if (whyLink(g, b) == null) b];

List<String> _whyDexLines() {
  final data = _realData();
  final out = <String>[];
  for (final c in _whyCases(data)) {
    out.add(whyDexLine(c.g, c.bird)!); // いま庭にいない → 「いまの庭では〜」
    c.g.visiting.add(c.bird);
    out.add(whyDexLine(c.g, c.bird)!); // いま庭にいる → 「〜に来てくれました」
  }
  final n = _noLinkCase(data); // つながりなし → 「好きなもの」
  out.add(whyDexLine(n.g, n.bird) ?? '');
  return out;
}

List<String> _whySentences() {
  final data = _realData();
  return [
    for (final c in _whyCases(data)) ...[
      whySentence(c.g, c.bird, here: true)!,
      whySentence(c.g, c.bird, here: false)!,
    ],
  ];
}

List<String> _receiptSentences() => [for (final c in _whyCases(_realData())) receiptSentence(c.g, c.bird)!];

List<String> _receiptChains() => [for (final c in _whyCases(_realData())) receiptChain(c.g, c.bird)!];

List<String> _familiarLines() {
  final data = _realData();
  final birds = data.birds.keys.toList()..sort();
  final out = <String>[];
  // 知っている鳥が留守のうちに来ていた(1日目 / 2日以上)。魅力の一文は本物の description から。
  for (final days in [1, 3]) {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.discovered.add(birds[0]);
    g.birdDays[birds[0]] = days;
    out.add(familiarLine(g, [MetBird(birds[0], false)])!);
  }
  // 新種はいないが、いま庭に知っている鳥がいる(1羽 / 2羽)。
  for (final n in [1, 2]) {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    for (var i = 0; i < n; i++) {
      g.discovered.add(birds[i]);
      g.visiting.add(birds[i]);
    }
    out.add(familiarLine(g, const [])!);
  }
  return out;
}

List<String> _connSelectedLines() {
  final out = <String>[];
  final data = _realData();
  for (final c in _whyCases(data)) {
    c.g.discovered.add(c.bird);
    c.g.birdDays[c.bird] = 2;
    final cg = connectionGarden(c.g);
    if (cg.isEmpty) continue; // 虫を通すつながりは、つながりの庭の線(植物を直接食べる記録)には出ない
    out.add(connSelectedLine(c.g, cg, c.plant)); // 植物を選ぶ
    out.add(connSelectedLine(c.g, cg, c.bird)); // 鳥を選ぶ
  }
  if (out.length < 4) throw StateError('試験の組み方: つながりの庭の説明が出ていない');
  return out;
}

List<String> _ecoParagraphs() {
  final data = _realData();
  final out = <String>[];
  // ハイライトあり(来た鳥が植えた物とつながる) + 次の一手(まだ会っていない鳥が増える植物)。
  for (final c in _whyCases(data)) {
    final l = WeekLetter(DateTime(2026, 11, 23), DateTime(2026, 11, 29), [c.bird], const {}, const []);
    out.addAll(ecoParagraphs(c.g, l));
  }
  // ハイライト無し(何も植えていない)でも次の一手だけ出ることがある。
  final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
  out.addAll(ecoParagraphs(g, WeekLetter(DateTime(2026, 11, 23), DateTime(2026, 11, 29), const [], const {}, const [])));
  if (out.length < 4) throw StateError('試験の組み方: 生態レポートの段落が出ていない');
  return out;
}

List<String> _todayGuests() {
  final data = _realData();
  final birds = data.birds.keys.toList()..sort();
  final out = <String>[];
  final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
  final empty = todayGuestFor(g); // まだ誰も来ていない(ネイティブが自前の文を出す)
  out.addAll([empty.name, empty.line]);
  // 来た鳥・いる鳥を、全種で(魅力の一文は鳥ごとの description / description_en から)。
  for (final b in birds) {
    final g2 = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g2.discovered.add(b);
    g2.visiting.add(b);
    final t = todayGuestFor(g2);
    out.addAll([t.name, t.line]);
  }
  return out;
}

List<String> _setNotes() {
  final data = _realData();
  final g0 = Garden(data, biomeId: 'kyoto')..settleFeeders();
  final sets = seasonSets(g0);
  if (sets.isEmpty) throw StateError('試験の組み方: 季節セットが無い');
  final out = <String>[];
  for (final s in sets) {
    // 季節の中(その季節の真ん中の月)と外(半年ずらした月)。
    final inMonth = kSeasonMonths[s.season]![1];
    final outMonth = (inMonth + 5) % 12 + 1;
    for (final state in [0, 1, 2]) {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      final n = state == 0 ? 0 : (state == 1 ? 1 : s.birds.length);
      for (final b in s.birds.take(n)) {
        g.discovered.add(b);
      }
      for (final m in [inMonth, outMonth]) {
        out.add(setNote(g, s, DateTime(2026, m, 15)));
      }
    }
  }
  return out;
}

final Map<String, List<String> Function()> _probes = {
  // 庭の実状態が要る文言(issue #183)。本物のデータで実際に起こりうる庭を組んで見る。
  'garden/arrival_beats.dart#familiarLine': _familiarLines,
  'garden/connection_garden.dart#connSelectedLine': _connSelectedLines,
  'garden/eco_report.dart#ecoParagraphs': _ecoParagraphs,
  'garden/home_widget.dart#todayGuestFor': _todayGuests,
  'garden/season_sets.dart#setNote': _setNotes,
  'garden/why_came.dart#receiptChain': _receiptChains,
  'garden/why_came.dart#receiptSentence': _receiptSentences,
  'garden/why_came.dart#whyDexLine': _whyDexLines,
  'garden/why_came.dart#whySentence': _whySentences,
  // alarm/reliability.dart
  'alarm/reliability.dart#issueTitle': () => [for (final i in AlarmIssue.values) issueTitle(i)],
  'alarm/reliability.dart#issueBody': () => [for (final i in AlarmIssue.values) issueBody(i)],
  'alarm/reliability.dart#reliabilityNotes': () => reliabilityNotes(),
  // garden/connection_garden.dart
  'garden/connection_garden.dart#connEntryTitle': () => [connEntryTitle()],
  'garden/connection_garden.dart#connEntrySub': () => [connEntrySub()],
  'garden/connection_garden.dart#connTitle': () => [connTitle()],
  'garden/connection_garden.dart#connNote': () => [connNote()],
  'garden/connection_garden.dart#connEmpty': () => [connEmpty()],
  'garden/connection_garden.dart#connHint': () => [connHint()],
  // garden/elapsed_marks.dart
  'garden/elapsed_marks.dart#elapsedMarkText': () => [for (final n in [10, 50, 100, 365]) elapsedMarkText(n)],
  'garden/elapsed_marks.dart#elapsedCardEntryLabel': () => [elapsedCardEntryLabel()],
  'garden/elapsed_marks.dart#elapsedCardTitle': () => [elapsedCardTitle()],
  'garden/elapsed_marks.dart#elapsedCardLine': () => [elapsedCardLine('Hiyodori', 10)],
  'garden/elapsed_marks.dart#elapsedCardDateLine': () => [elapsedCardDateLine(_d)],
  'garden/elapsed_marks.dart#elapsedCardHonesty': () => [elapsedCardHonesty()],
  'garden/elapsed_marks.dart#elapsedCardNote': () => [elapsedCardNote()],
  // garden/garden_walk.dart
  'garden/garden_walk.dart#walkEntryTitle': () => [walkEntryTitle()],
  'garden/garden_walk.dart#walkEntrySub': () => [walkEntrySub()],
  'garden/garden_walk.dart#walkTitle': () => [walkTitle()],
  'garden/garden_walk.dart#walkNote': () => [walkNote()],
  'garden/garden_walk.dart#walkEmpty': () => [walkEmpty()],
  'garden/garden_walk.dart#walkUndatedNote': () => [walkUndatedNote()],
  'garden/garden_walk.dart#walkLine': () => _walkLines(),
  // garden/milestone_card.dart
  'garden/milestone_card.dart#featherCardTier': () => [for (var t = 0; t <= 5; t++) featherCardTier(t)],
  'garden/milestone_card.dart#featherCardLine': () => [for (var t = 0; t <= 5; t++) featherCardLine('Hiyodori', t)],
  'garden/milestone_card.dart#featherNoDateLine': () => [featherNoDateLine()],
  'garden/milestone_card.dart#milestoneCardEntryLabel': () => [milestoneCardEntryLabel()],
  'garden/milestone_card.dart#milestoneCardTitle': () => [milestoneCardTitle()],
  'garden/milestone_card.dart#milestoneCardNote': () => [milestoneCardNote()],
  // garden/plant_ledger.dart
  'garden/plant_ledger.dart#ledgerDateLine': () => [ledgerDateLine(_plantLedger), ledgerDateLine(PlantLedger('x', null, null, const []))],
  'garden/plant_ledger.dart#ledgerBirdLine': () => [for (final b in _plantLedger.birds) ledgerBirdLine(b)],
  // garden/postcard.dart
  'garden/postcard.dart#postcardDate': () => [postcardDate(_t)],
  'garden/postcard.dart#postcardShareText': () {
    final c = _whyCase(_realData(), insect: false, part: true);
    return [postcardShareText(c.g, c.bird)];
  },
  'garden/postcard.dart#walkCardShareText': () => [walkCardShareText()],
  // garden/regulars.dart
  'garden/regulars.dart#formerNamesLine': () => [formerNamesLine(['A', 'B'])],
  'garden/regulars.dart#namedDayLine': () => [namedDayLine(_d)],
  'garden/regulars.dart#nameCandidates': () => [...nameCandidates('hiyodori'), ...nameCandidates('mejiro')],
  'garden/regulars.dart#bondTierName': () => [for (var t = 0; t <= 5; t++) bondTierName(t)],
  'garden/regulars.dart#keeperTitle': () => [for (var t = 0; t <= 6; t++) keeperTitle(t)],
  'garden/regulars.dart#regularHonestyText': () => [regularHonestyText()],
  'garden/regulars.dart#regularPointsLine': () => [regularPointsLine(12, 2)],
  'garden/regulars.dart#regularFeathersLine': () => [regularFeathersLine(3)],
  'garden/regulars.dart#markText': () => [for (final k in ['days10', 'days50', 'days100', 'year1']) markText(k)],
  'garden/regulars.dart#markLine': () => [
        for (final k in ['days10', 'days50', 'days100', 'year1']) ...[markLine(k, ''), markLine(k, _d)],
      ],
  'garden/regulars.dart#bondEventText': () => [
        bondEventText('Hiyodori', const BondEvent('hiyodori', 3)),
        bondEventText('Hiyodori', const BondEvent('hiyodori', 3, mark: 'days10')),
      ],
  'garden/regulars.dart#keeperLine': () => [for (var t = 0; t <= 6; t++) keeperLine(100, t)],
  'garden/regulars.dart#keeperNoteLine': () => [keeperNoteLine()],
  'garden/regulars.dart#namePromptTitle': () => [namePromptTitle()],
  'garden/regulars.dart#namePromptBody': () => [namePromptBody()],
  'garden/regulars.dart#nameOtherLabel': () => [nameOtherLabel()],
  'garden/regulars.dart#nameLaterLabel': () => [nameLaterLabel()],
  'garden/regulars.dart#nameChangeLabel': () => [nameChangeLabel()],
  'garden/regulars.dart#nameGiveLabel': () => [nameGiveLabel()],
  // garden/season_sets.dart
  'garden/season_sets.dart#seasonWord': () => [for (final s in SeasonName.values) seasonWord(s)],
  'garden/season_sets.dart#setTitle': () => [for (final s in SeasonName.values) setTitle(SeasonSet(s, const ['a']))],
  'garden/season_sets.dart#setCount': () => [setCount(3)],
  // garden/species_milestone.dart / stopped_milestone.dart(`ja:` を引数で受ける形。英語側を見る)
  'garden/species_milestone.dart#speciesMilestoneText': () => [speciesMilestoneText(5, ja: L10n.lang.value == Lang.ja)],
  'garden/stopped_milestone.dart#stoppedMilestoneText': () => [stoppedMilestoneText(7, ja: L10n.lang.value == Lang.ja)],
  // garden/walk_card.dart
  'garden/walk_card.dart#walkCardEntryLabel': () => [walkCardEntryLabel()],
  'garden/walk_card.dart#walkCardTitle': () => [walkCardTitle()],
  'garden/walk_card.dart#walkCardHeading': () => [walkCardHeading()],
  'garden/walk_card.dart#walkCardOlderLabel': () => [walkCardOlderLabel()],
  'garden/walk_card.dart#walkCardNewerLabel': () => [walkCardNewerLabel()],
  'garden/walk_card.dart#walkCardNote': () => [walkCardNote()],
  // garden/why_came.dart
  'garden/why_came.dart#partWord': () => [for (final p in ['fruit', 'seed', 'nectar', 'bud']) partWord(p)!],
  // i18n.dart
  'i18n.dart#tameLine': () => [tameLine('●●○○○○', 1), tameLine('●○○○○○', 3)],
  'i18n.dart#individualLabel': () => [individualLabel('Eastern Bluebird', 'Pyonta')],
  'i18n.dart#nameSlotLabel': () => [for (var n = 1; n <= 3; n++) nameSlotLabel(n)],
  'i18n.dart#plantHintLine': () => [plantHintLine('Nandina'), plantHintLine('Nandina', insect: 'Aphid')],
  'i18n.dart#plantHintWait': () => [plantHintWait()],
  'i18n.dart#newBirdNoticeBody': () => [newBirdNoticeBody('Hiyodori')],
  'i18n.dart#dailyWrongLine': () => [dailyWrongLine('Hiyodori')],
  'i18n.dart#dailyDoneLine': () => [dailyDoneLine('Hiyodori', true), dailyDoneLine('Hiyodori', false)],
  'i18n.dart#dailyTotalLine': () => [dailyTotalLine(5)],
  'i18n.dart#familiarLevelLine': () => [familiarLevelLine(2)],
  'i18n.dart#badgeMomentLine': () => [for (final n in [10, 30, 100]) badgeMomentLine('Hiyodori', n, '🐦')],
  'i18n.dart#nextNameLine': () => [nextNameLine(1), nextNameLine(2)],
  'i18n.dart#familiarityLine': () => [familiarityLine(2, 5, null), familiarityLine(2, 5, 1), familiarityLine(2, 5, 3)],
  'i18n.dart#letterDay': () => [letterDay(_t)],
  'i18n.dart#letterOpening': () => [letterOpening('Mon', 'Sun')],
  'i18n.dart#letterVisited': () => [letterVisited(['Hiyodori', 'Mejiro'])],
  'i18n.dart#letterClose': () => [letterClose([('Hiyodori', 3), ('Mejiro', 1)])],
  'i18n.dart#letterFavorite': () => [letterFavorite('Hiyodori')],
  'i18n.dart#letterLinksHead': () => [letterLinksHead()],
  'i18n.dart#letterMore': () => [letterMore(3)],
  'i18n.dart#letterClosing': () => [letterClosing()],
  'i18n.dart#linkFoundText': () => [linkFoundText('Hiyodori', 'Nandina', insect: false), linkFoundText('Hiyodori', 'Aphid', insect: true)],
  'i18n.dart#favoriteArrivalText': () => [favoriteArrivalText('Hiyodori', 1), favoriteArrivalText('Hiyodori', 3)],
  'i18n.dart#plantedFirstText': () => [plantedFirstText('Nandina', 'Hiyodori')],
  'i18n.dart#reunionText': () => [reunionText('Hiyodori', 40)],
  'i18n.dart#linkTotalLine': () => [linkTotalLine(3)],
  'i18n.dart#linkBirdLine': () => [linkBirdLine(['Hiyodori', 'Mejiro'])],
  'i18n.dart#chorusText': () => [chorusText(3, 2, 4)],
  'i18n.dart#guideCountText': () => [guideCountText(5)],
  'i18n.dart#seedPocketText': () => [seedPocketText(3)],
  'i18n.dart#seedGainText': () => [seedGainText(1)],
  'i18n.dart#seedLetterText': () => [seedLetterText(2)],
  'i18n.dart#seedMorningText': () => [seedMorningText(1)],
  'i18n.dart#milestoneText': () => [for (final n in [10, 30, 100]) milestoneText(n)],
  'i18n.dart#calEntryTitle': () => [calEntryTitle()],
  'i18n.dart#calEntrySub': () => [calEntrySub()],
  'i18n.dart#calTitle': () => [calTitle()],
  'i18n.dart#calNote': () => [calNote()],
  'i18n.dart#calSongHead': () => [calSongHead()],
  'i18n.dart#calSongNote': () => [calSongNote()],
  'i18n.dart#calBloomHead': () => [calBloomHead()],
  'i18n.dart#calBloomNote': () => [calBloomNote()],
  'i18n.dart#calNothing': () => [calNothing()],
  'i18n.dart#calYear': () => [calYear(2026)],
  'i18n.dart#calDay': () => [calDay(_d)],
  'i18n.dart#calDayFull': () => [calDayFull(_d)],
  'i18n.dart#calBloomLabel': () => [calBloomLabel('Nandina')],
  'i18n.dart#calFruitLabel': () => [calFruitLabel('Nandina')],
  'i18n.dart#divHead': () => [divHead()],
  'i18n.dart#divBuilding': () => [divBuilding(3)],
  'i18n.dart#divFull': () => [divFull('Kyoto')],
  'i18n.dart#divFullOn': () => [divFullOn(_d)],
  'i18n.dart#divWhy': () => [divWhy()],
  'i18n.dart#clubHead': () => [clubHead()],
  'i18n.dart#clubNote': () => [clubNote()],
  'i18n.dart#clubGarden': () => [clubGarden(10)],
  'i18n.dart#clubSpecies': () => [clubSpecies('Hiyodori', 10)],
  'i18n.dart#clubOne': () => [clubOne(10)],
  'i18n.dart#capHead': () => [capHead()],
  'i18n.dart#capNote': () => [capNote()],
  'i18n.dart#capSealButton': () => [capSealButton()],
  'i18n.dart#capHint': () => [capHint()],
  'i18n.dart#capPickDate': () => [capPickDate()],
  'i18n.dart#capSealed': () => [capSealed(_d)],
  'i18n.dart#capReady': () => [capReady(_d)],
  'i18n.dart#capOpenedOn': () => [capOpenedOn(_d)],
  'i18n.dart#capSealedOn': () => [capSealedOn(_d)],
  'i18n.dart#capThen': () => [capThen(3, 5)],
  'i18n.dart#capNow': () => [capNow(3, 5)],
  'i18n.dart#capDiscard': () => [capDiscard()],
  'i18n.dart#capDiscardAsk': () => [capDiscardAsk()],
  'i18n.dart#capCancel': () => [capCancel()],
  'i18n.dart#capClose': () => [capClose()],
  'i18n.dart#capErr': () => [for (final w in ['empty', 'full', 'past', 'far', 'other']) capErr(w)],
  'i18n.dart#letterShelfEntryTitle': () => [letterShelfEntryTitle()],
  'i18n.dart#letterShelfEntrySub': () => [letterShelfEntrySub()],
  'i18n.dart#letterShelfTitle': () => [letterShelfTitle()],
  'i18n.dart#letterShelfNote': () => [letterShelfNote()],
};

// ── 2-b. 理由付きの対象外 ────────────────────────────────────────────
//
// 「試験が呼べない」を理由にするときは、**代わりに何が見ているか**まで書く。
// 理由が空・短い物は落ちる。ここは抜け道になりうるので、件数は設計文書と一致させる(下の試験)。

// ── 2-b. 実際に描いて、画面に出た文字を見る(widget test) ─────────────────
// 呼べない(非公開で Widget を返す)・部品の中にある文言を、**組んで描いた結果の `Text`** で見る。
// 庭は 2-a と同じく本物のデータ+実際に起こりうる操作だけで組む。文言を通すための状態は作らない。

/// 描かれた全 `Text` の文字(`data` か、無ければ `textSpan` の平文)。
/// 言語ボタン(`ui/lang_button.dart`)の中の `Text` は数えない(「日本語」は言語の自称で、どちらの言語でも同じ。
/// 対象外に理由つきで載せてある)。それ以外は全部見る。
List<String> _drawn(WidgetTester t) {
  final skip = find
      .descendant(of: find.byType(LangButton), matching: find.byType(Text))
      .evaluate()
      .map((e) => e.widget)
      .toSet();
  return [
    for (final w in t.widgetList<Text>(find.byType(Text)))
      if (!skip.contains(w)) w.data ?? w.textSpan?.toPlainText() ?? '',
  ];
}

/// 朝の1枚(きのうから来た鳥)。つながりのある鳥(一文あり)と、つながりの無い鳥(`visited.` の代わりの一文)の両方を、
/// 昨日の来訪として記録した庭で `showMorningCard` を開く(目覚ましを止める操作そのまま)。
Future<List<String>> _receiptRowsDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  final data = _realData();
  final c = _whyCase(data, insect: false, part: true);
  final g = c.g;
  final lone = core.landBirds('kyoto', data.birds).where((b) => whyLink(g, b) == null).toList()..sort();
  if (lone.isEmpty) throw StateError('試験の組み方: つながりの無い鳥が見つからない');
  g.log.addVisit(c.bird, '2026-12-01');
  g.log.addVisit(lone.first, '2026-12-01');
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => ElevatedButton(
        onPressed: () => showMorningCard(ctx, [alarmBirds.first.key], now: DateTime(2026, 12, 2, 6, 30), garden: g),
        child: const Text('open'),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  if (find.byKey(ValueKey('morning_receipt_${c.bird}')).evaluate().isEmpty ||
      find.byKey(ValueKey('morning_receipt_${lone.first}')).evaluate().isEmpty) {
    throw StateError('試験の組み方: 朝の来訪の行が描かれていない');
  }
  final out = _drawn(t);
  await t.pumpWidget(const SizedBox()); // 開いたままの1枚を片づける(次の言語で押せるように)
  return out;
}

/// 季節のセット。未着手・途中・そろった × 季節の中/外 を、会った鳥を記録するだけで作り、開いて描く。
Future<List<String>> _seasonSetsDrawn(WidgetTester t) async {
  final g = Garden(_realData(), biomeId: 'kyoto')..settleFeeders();
  final sets = seasonSets(g);
  final winter = sets.firstWhere((s) => s.season == SeasonName.winter);
  g.discovered.addAll(winter.birds); // そろった
  final other = sets.firstWhere((s) => s.season != SeasonName.winter);
  g.discovered.add(other.birds.first); // 途中
  await t.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: SeasonSetsCard(g: g, now: DateTime(2027, 1, 10))))));
  await t.tap(find.byType(ExpansionTile));
  await t.pumpAndSettle();
  if (find.byKey(const ValueKey('season_note_winter')).evaluate().isEmpty) throw StateError('試験の組み方: 季節のセットが開いていない');
  return _drawn(t);
}

/// 図鑑の「庭の常連さん」。名前なし/名前あり × 羽根・節目つきを、台帳に記録して描く。
Future<List<String>> _regularCardDrawn(WidgetTester t) async {
  final data = _realData();
  final out = <String>[];
  for (final named in [false, true]) {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final id = (data.birds.keys.toList()..sort()).first;
    g.book.regs[id] = Regular()
      ..points = 12
      ..firstDay = '2026-06-01'
      ..feathers.add(const Feather(1, '2026-12-25'))
      ..marks['days10'] = '2026-06-11';
    if (named) g.book.setName(id, 'Momo', today: '2026-12-28');
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RegularCard(g, id, () async {})))));
    await t.pumpAndSettle();
    if (find.byKey(ValueKey('regular_card_$id')).evaluate().isEmpty) throw StateError('試験の組み方: 常連さんのカードが描かれていない');
    out.addAll(_drawn(t));
  }
  return out;
}

/// 板(ダイアログ)を開く操作をして、描かれた文字を集める。開いたままの板は片づける。
/// [ready] が描かれていなければ組み方の誤りとして `StateError`(静かに通さない)。
Future<List<String>> _dialogDrawn(
  WidgetTester t,
  void Function(BuildContext) open,
  Finder ready,
  String what, {
  Future<void> Function()? more,
}) async {
  await t.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (ctx) => ElevatedButton(
          onPressed: () => open(ctx),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  if (ready.evaluate().isEmpty) throw StateError('試験の組み方: $what が描かれていない');
  final out = _drawn(t);
  if (more != null) {
    await more();
    out.addAll(_drawn(t));
  }
  await t.pumpWidget(const SizedBox());
  return out;
}

Future<void> _noShare(Uint8List png, String text) async {}

/// 節目ポストカードの板。段の選び(羽根2枚)・共有ボタン・注記までを描く。
Future<List<String>> _milestoneDialogDrawn(WidgetTester t) async {
  final c = _whyCase(_realData(), insect: false, part: true);
  c.g.discovered.add(c.bird);
  c.g.book.regs[c.bird] = Regular()
    ..points = 12
    ..feathers.addAll(const [Feather(1, ''), Feather(2, '2026-12-25')]);
  return _dialogDrawn(
    t,
    (ctx) =>
        showMilestoneCardSheet(ctx, c.g, c.bird, tier: 2, sharer: _noShare),
    find.byKey(const ValueKey('milestone_dialog')),
    '節目の板',
  );
}

/// 「はじめて会ってから◯日」の板。到達した節目(10・50日)を選べる状態で描く。
Future<List<String>> _elapsedDialogDrawn(WidgetTester t) async {
  final data = _realData();
  final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
  final id = (data.birds.keys.toList()..sort()).first;
  g.book.regs[id] = Regular()
    ..points = 3
    ..firstDay = '2026-01-01';
  return _dialogDrawn(
    t,
    (ctx) => showElapsedCardSheet(
      ctx,
      g,
      id,
      today: DateTime(2026, 3, 1),
      sharer: _noShare,
    ),
    find.byKey(const ValueKey('elapsed_dialog')),
    '経過日数の板',
  );
}

/// 庭の歩みの板。記録のある庭で開き、「もっと前」も押して「もっと新しい」まで描く。
Future<List<String>> _walkCardDialogDrawn(WidgetTester t) async {
  final data = _realData();
  final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
  final birds = data.birds.keys.toList()..sort();
  for (var i = 0; i < 8; i++) {
    g.birdDays[birds[i]] = 1;
    g.firstMetDay[birds[i]] = '2026-12-${(i + 1).toString().padLeft(2, '0')}';
  }
  return _dialogDrawn(
    t,
    (ctx) => showWalkCardSheet(ctx, g, sharer: _noShare),
    find.byKey(const ValueKey('walkcard_dialog')),
    '庭の歩みの板',
    more: () async {
      final older = find.byKey(const ValueKey('walkcard_older'));
      if (older.evaluate().isEmpty) throw StateError('試験の組み方: 「もっと前」が出ていない');
      await t.tap(older);
      await t.pumpAndSettle();
    },
  );
}

/// ポストカードの板。つながりのある鳥・庭にいる鳥で開く(共有は押さない)。
Future<List<String>> _postcardDialogDrawn(WidgetTester t) async {
  final c = _whyCase(_realData(), insect: false, part: true);
  c.g.discovered.add(c.bird);
  c.g.visiting.add(c.bird);
  return _dialogDrawn(
    t,
    (ctx) => showPostcardSheet(
      ctx,
      c.g,
      birdId: c.bird,
      sharer: _noShare,
      now: DateTime(2026, 12, 25),
    ),
    find.byType(AlertDialog),
    'ポストカードの板',
  );
}

/// 週の手紙。先週来た鳥のいる庭で、手紙を開く(たねが届く週の1回目)。
Future<List<String>> _weekLetterDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  final c = _whyCase(_realData(), insect: false, part: true);
  final g = c.g;
  g.log.addVisit(c.bird, '2026-12-22');
  final l = weekLetter(g, DateTime(2026, 12, 28));
  if (l == null) throw StateError('試験の組み方: 先週の手紙が作られない');
  return _dialogDrawn(
    t,
    (ctx) => showWeekLetter(ctx, g, l),
    find.byKey(const ValueKey('week_letter')),
    '週の手紙',
  );
}

/// 「つながりのある鳥」と「つながりの無い鳥」(どちらも実データ)を持つ庭。
({Garden g, String linked, String lone}) _popupCase() {
  SharedPreferences.setMockInitialValues({});
  final data = _realData();
  final c = _whyCase(data, insect: false, part: true);
  final lone =
      core
          .landBirds('kyoto', data.birds)
          .where((b) => whyLink(c.g, b) == null)
          .toList()
        ..sort();
  if (lone.isEmpty) throw StateError('試験の組み方: つながりの無い鳥が見つからない');
  return (g: c.g, linked: c.bird, lone: lone.first);
}

/// 植えた直後の最初の1羽の板。つながりあり/無し(植物から・虫から)。
Future<List<String>> _firstBirdDrawn(WidgetTester t) async {
  final c = _popupCase();
  final out = await _dialogDrawn(
    t,
    (ctx) => showFirstBirdPopup(ctx, c.g, c.linked, plant: 'Nandina'),
    find.byKey(const ValueKey('first_bird_popup')),
    '最初の1羽の板',
  );
  for (final via in [false, true]) {
    out.addAll(
      await _dialogDrawn(
        t,
        (ctx) => showFirstBirdPopup(
          ctx,
          c.g,
          c.lone,
          plant: 'Nandina',
          viaInsect: via,
        ),
        find.byKey(const ValueKey('first_bird_popup')),
        '最初の1羽の板(つながり無し)',
      ),
    );
  }
  return out;
}

/// 近くで出会えた板(1羽・複数羽)。
Future<List<String>> _metBirdDrawn(WidgetTester t) async {
  final c = _popupCase();
  final out = await _dialogDrawn(
    t,
    (ctx) => showMetBirdPopup(ctx, c.g, [MetBird(c.linked, true)]),
    find.byType(AlertDialog),
    '出会えた板(1羽)',
  );
  out.addAll(
    await _dialogDrawn(
      t,
      (ctx) => showMetBirdPopup(ctx, c.g, [
        MetBird(c.linked, true),
        MetBird(c.lone, false),
      ]),
      find.byType(AlertDialog),
      '出会えた板(複数)',
    ),
  );
  return out;
}

/// おかえりの板。「声→着地」の1コマ目と、タップで着地した2コマ目の両方を描く。
Future<List<String>> _welcomeBackDrawn(WidgetTester t) async {
  final c = _popupCase();
  final arrivals = [MetBird(c.linked, true), MetBird(c.lone, false)];
  final report = AwayReport(
    hoursAway: 50,
    arrivals: arrivals,
    departures: const ['Hiyodori'],
    lostPlants: const [],
    summary: 'Hiyodori came by',
    heard: 1,
    beat: planArrivalBeat(arrivals),
  );
  final key = ValueKey('arrival_reveal_${c.linked}');
  return _dialogDrawn(
    t,
    (ctx) => showWelcomeBackPopup(ctx, c.g, report),
    find.byKey(key),
    'おかえりの板',
    more: () async {
      await t.tap(find.byKey(key));
      await t.pumpAndSettle();
      if (find
          .byKey(const ValueKey('arrival_landed_frame'))
          .evaluate()
          .isEmpty) {
        throw StateError('試験の組み方: 着地の2コマ目に進んでいない');
      }
    },
  );
}

/// 図鑑(ガイド)の画面。会った鳥(近くで会えた)・声だけ・まだの鳥の札を開いて、行・外へのリンクまで描く。
Future<List<String>> _guideDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  final data = _realData();
  final c = _whyCase(data, insect: false, part: true);
  final g = c.g;
  g.discovered.add(c.bird);
  g.observed[c.bird] = 1;
  g.birdDays[c.bird] = 2;
  t.view.physicalSize = const Size(1080, 40000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
  await t.pumpAndSettle();
  final out = _drawn(t);
  final name = nameOf(data.birds[c.bird], c.bird);
  Future<void> open(Finder f) async {
    final tile = find.ancestor(
      of: f.first,
      matching: find.byType(ExpansionTile),
    );
    if (tile.evaluate().isEmpty) throw StateError('試験の組み方: 図鑑の札が見つからない');
    await t.tap(tile.first);
    await t.pumpAndSettle();
  }

  await open(find.text(name)); // 会えた鳥
  await open(find.text('???')); // まだの鳥
  if (find.textContaining('🖼️').evaluate().isEmpty) {
    throw StateError('試験の組み方: 外へのリンク(_OutLinks)が描かれていない');
  }
  if (find
      .text(L10n.lang.value == Lang.ja ? L10n.ja['Likes']! : 'LIKES')
      .evaluate()
      .isEmpty) {
    throw StateError('試験の組み方: 図鑑の行(_Row)が描かれていない');
  }
  out.addAll(_drawn(t));
  await t.pumpWidget(const SizedBox());
  return out;
}

/// 目覚ましの画面。ネイティブ(`toris/alarm`)の返事だけを差し替える(画面の作りは本物のまま)。
/// 鳴っている最中(止めるボタン・鳴いている鳥)・許可が足りない点検・止めた朝の回数・
/// 「セット」で正確なアラームが未許可のときの案内の板まで描く。
Future<List<String>> _alarmPageDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  const ch = MethodChannel('toris/alarm');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(ch, (call) async {
    switch (call.method) {
      case 'get':
        return {
          'enabled': true,
          'hour': 6,
          'minute': 30,
          'first': alarmBirds.first.key,
        };
      case 'canScheduleExact':
      case 'hasNotificationPermission':
      case 'batteryUnrestricted':
      case 'set':
        return false; // 許可が無い・正確なアラームが未許可
      case 'isRinging':
        return true;
      case 'ringingBirds':
        return [alarmBirds.first.key];
      case 'stoppedMornings':
        return {
          'count': 3,
          'first': '2026-12-01',
          'days': ['2026-12-01', '2026-12-02', '2026-12-03'],
        };
      case 'getPrelude':
        return 'none';
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(const MaterialApp(home: AlarmPage()));
  await t.pump();
  await t.pump(const Duration(seconds: 3)); // 鳴っているのを見つける見張り(2秒ごと)
  await t.pump(
    const Duration(milliseconds: 500),
  ); // 鳴いている鳥の名前は動き続けるので settle しない
  if (find.byIcon(Icons.stop_circle).evaluate().isEmpty) {
    throw StateError('試験の組み方: 鳴っている状態が描かれていない');
  }
  if (find.byIcon(Icons.warning_amber).evaluate().isEmpty) {
    throw StateError('試験の組み方: 許可の足りない札が描かれていない');
  }
  final out = _drawn(t);
  await t.ensureVisible(
    find.text(L10n.lang.value == Lang.ja ? L10n.ja['Set']! : 'Set'),
  );
  await t.tap(find.text(L10n.lang.value == Lang.ja ? L10n.ja['Set']! : 'Set'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  if (find.byType(AlertDialog).evaluate().isEmpty) {
    throw StateError('試験の組み方: 正確なアラームの案内の板が出ていない');
  }
  out.addAll(_drawn(t));
  await t.pumpWidget(const SizedBox()); // 見張りのタイマーを止める
  return out;
}


/// 庭の画面全体(`GardenPage`)。tutorial_flow_test と同じ組み(ネイティブの口だけ差し替え、画面は本物)で、
/// 開いたあとに庭の状態をいじって描き直し、状態ごとに描かれた Text を集める。
/// 覆う状態: ①はじめて(案内1段目) ②案内2段目(植える) ③案内3段目(鳥が来ている) ④案内の最終段
/// ⑤案内が終わった初日(鳥が来ている) ⑥2日目以降・図鑑が増えた庭(きょうの一羽・かざり・ポストカード)
/// ⑦案内が終わった空の庭(何も植えていない)。覆えていない状態は PR の報告に書く。
Future<List<String>> _gardenPageDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const adsChannel = 'plugins.flutter.io/google_mobile_ads';
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async => true);
  m.setMockMethodCallHandler(const MethodChannel('toris/new_bird'), (c) async => null);
  m.setMockMethodCallHandler(const MethodChannel('toris/alarm'), (c) async => null);
  m.setMockMessageHandler(adsChannel, (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
  addTearDown(() {
    for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
      m.setMockMethodCallHandler(MethodChannel(n), null);
    }
    m.setMockMessageHandler(adsChannel, null);
  });
  t.view.devicePixelRatio = 2.625;
  t.view.physicalSize = const Size(1080, 5250);
  addTearDown(t.view.reset);
  Garden? garden;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(
        home: GardenPage(
            random: Random(3),
            onChanged: (g) => garden = g,
            onOpenAlarm: () {},
            onOpenRadio: () {})));
    for (var i = 0; i < 100 && garden == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await t.pump();
    }
  });
  final g = garden;
  if (g == null) throw StateError('試験の組み方: 庭の画面が起動しなかった');
  Future<void> settle() async {
    t.element(find.byType(GardenPage)).markNeedsBuild();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  final out = <String>[];
  void grab(String state, {List<String> need = const []}) {
    final now = _drawn(t);
    for (final n in need) {
      if (!now.contains(n)) throw StateError('試験の組み方: 「$state」の状態が描かれていない($n)');
    }
    out.addAll(now);
  }

  String en(String k) => L10n.lang.value == Lang.ja ? L10n.ja[k]! : k;
  // ① はじめて(案内1段目)
  await settle();
  if (g.tutorialStep != 0) throw StateError('試験の組み方: 案内が0段目でない');
  grab('案内1段目', need: [en('Choose your land')]);
  // ② 案内2段目(土地を選んだ。植える)
  g.setBiome('kyoto');
  g.tutorialStep = 1;
  await settle();
  grab('案内2段目', need: [en('Plant two things')]);
  // ③ 案内3段目(2つ植えて、鳥が来ている)
  g.plant('camellia');
  g.plant('egonoki');
  g.tutorialStep = 2;
  // 最初の1羽は、植え終えたあとの画面が迎える。板(showFirstBirdPopup)は別の実文字試験が見る。
  if (g.welcomeFirstBird(Random(3)).birdId == null) throw StateError('試験の組み方: 最初の1羽が来ない');
  await settle();
  if (g.visiting.isEmpty) throw StateError('試験の組み方: 鳥が来ていない');
  grab('案内3段目', need: [en('Watch quietly')]);
  // ④ 案内の最終段
  g.tutorialStep = 3;
  await settle();
  grab('案内の最終段', need: [en('Start')]);
  // ⑤ 案内が終わった初日(鳥が来ている)
  g.tutorialStep = core.kTutorialSteps;
  g.startedDay = dayKeyOf(DateTime.now());
  await settle();
  grab('初日の庭');
  // ⑥ 2日目以降・図鑑が増えた庭
  g.startedDay = '2000-01-01';
  g.discovered.addAll(['mejiro', 'hiyodori', 'enaga', 'shijukara']);
  await settle();
  if (find.byKey(const ValueKey('decor_row')).evaluate().isEmpty) {
    throw StateError('試験の組み方: かざりの段が描かれていない');
  }
  grab('2日目以降の庭');
  // ⑦ 案内が終わった空の庭(何も植えていない・鳥もいない)
  for (final id in g.planted.toList()) {
    g.remove(id);
  }
  g.visiting.clear();
  await settle();
  grab('空の庭');
  await t.pumpWidget(const SizedBox()); // 見張りのタイマーを止める
  return out;
}

/// 音を鳴らさない偽のラジオエンジン(本物の RadioEngine を継いで、SoLoud・ネイティブ・保存に触る所だけ空にする)。
/// 画面が読む状態(ready・error・running・birds・biomeId・lineupStory・sleepEndsAt 等)は本物の型のまま。
class _SilentRadio extends RadioEngine {
  @override
  Future<void> restorePrefs() async {}
  @override
  Future<void> savePrefs() async {}
  @override
  Future<void> load({Map<String, int> observed = const {}, String? biomeId}) async {}
  @override
  Future<void> reload(String biome) async => biomeId = biome;
  @override
  Future<void> refreshObserved(Map<String, int> observed) async {}
  @override
  Future<void> retry() async {}
  @override
  Future<void> pollStopRequest(void Function() onChange) async {}
  @override
  void toggle(void Function() onChange) {
    if (!ready) return;
    running = !running;
    onChange();
  }

  @override
  void startSleep(int minutes, void Function() onChange) {
    running = true;
    sleepEndsAt = DateTime(2026, 12, 1, 23, 30);
    onChange();
  }

  @override
  void cancelSleep() => sleepEndsAt = null;
  @override
  void applyAmbience() {}
  @override
  void applyBirdVolume() {}
  @override
  int get voiceCount => 10;
  @override
  void dispose() {}
}

/// ラジオの画面(`RadioPage`)。差し込み口 `engineFactory` で偽のエンジンを渡し、画面は本物。
/// 覆う状態: ①読み込み中(押せない) ②読み込み失敗(Try again と案内) ③会った鳥がまだ0(シャーロット)
/// ④同・京都(土地の切り替えを押す) ⑤会った鳥が居て停止中(行・クレジット・群れ・顔ぶれの一文・音量つまみ)
/// ⑥鳴っている(Stop) ⑦睡眠モード(Until の札)。
/// 覆えていない状態: 実際の音(再生・音量・フェード)、通知の Stop、読み込み中の進行表示(画面に無い)。
Future<List<String>> _radioPageDrawn(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async => true);
  addTearDown(() => m.setMockMethodCallHandler(const MethodChannel('toris/radio'), null));
  setCreditsForTest({
    'northern_cardinal': const BirdCredit('Test Recordist', '', ''),
  });
  addTearDown(() => setCreditsForTest({}));
  t.view.devicePixelRatio = 1.0;
  t.view.physicalSize = const Size(800, 3000);
  addTearDown(t.view.reset);
  final birdsData = _j('birds');
  registerSpeciesNames(birdsData);
  final e = _SilentRadio();
  await t.pumpWidget(MaterialApp(
      home: RadioPage(engineFactory: () => e, observed: const {'northern_cardinal': 5})));
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  Future<void> settle() async {
    t.element(find.byType(RadioPage)).markNeedsBuild();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  final out = <String>[];
  void grab(String state, List<String> need) {
    final now = _drawn(t);
    for (final n in need) {
      if (!now.contains(n)) throw StateError('試験の組み方: 「$state」の状態が描かれていない($n)');
    }
    out.addAll(now);
  }

  String en(String k) => L10n.lang.value == Lang.ja ? L10n.ja[k]! : k;
  // ① 読み込み中(ready=false・error=null)
  e.ready = false;
  e.error = null;
  await settle();
  grab('読み込み中', [en('Listen')]);
  // ② 読み込み失敗
  e.error = 'StateError: test failure';
  await settle();
  grab('読み込み失敗', [en('Try again')]);
  // ③ 会った鳥が0(読み込めた・シャーロット)
  e.error = null;
  e.ready = true;
  e.birds.clear();
  await settle();
  grab('会った鳥0', [en('Listen')]);
  // ④ 同・京都(土地の切り替えを押す)
  await t.tap(find.text(en('Kyoto')));
  await settle();
  grab('会った鳥0(京都)', [en('Listen')]);
  // ⑤ 会った鳥が居て停止中(群れ・クレジット・顔ぶれの一文)
  await t.tap(find.text(en('Charlotte')));
  await settle();
  final ids = ['northern_cardinal', 'blue_jay', 'american_robin'];
  final rng = Random(1);
  e.birds
    ..clear()
    ..addAll([
      for (var i = 0; i < ids.length; i++)
        BirdVoice(BirdAsset(ids[i], '${birdsData[ids[i]]?['english'] ?? ids[i]}', ''),
            obsToDepth(i == 0 ? 20 : 2), rng,
            flock: i == 0 ? 3 : 1)
          ..singing = i == 0,
    ]);
  e.metInLand = 3;
  e.birdsInLand = 12;
  e.lineupStory = core.lineupStoryShort(core.lineupStory(ids, birdsData));
  await settle();
  grab('停止中・鳥あり', [en('Listen'), en('Birds')]);
  // ⑥ 鳴っている
  await t.tap(find.text(en('Listen')));
  await settle();
  grab('鳴っている', [en('Stop')]);
  // ⑦ 睡眠モード(Until の札)
  await t.ensureVisible(find.text(L10n.lang.value == Lang.ja ? '30 分' : '30 min'));
  await t.tap(find.text(L10n.lang.value == Lang.ja ? '30 分' : '30 min'));
  await settle();
  if (e.sleepEndsAt == null) throw StateError('試験の組み方: 睡眠モードが始まっていない');
  grab('睡眠モード', []);
  await t.pumpWidget(const SizedBox()); // 見張りのタイマーを止める
  return out;
}

/// アプリ全体の入口(`TorisApp` → `HomeShell`)。本物のアプリを建てて、下のタブを押して回り、描かれた `Text` を集める。
/// 差し込み口は足していない(`lib/` は無変更)。端末とつなぐ口だけ空の応答にする。
/// 覆う状態: ①初回起動(保存なし・案内1段目)のタブ 庭/図鑑(来た鳥・だれが何を食べるか)/音(ラジオ・目覚まし)
/// ②既存セーブあり(案内済み・植えた庭・図鑑が増えた)の同じ6画面。
/// 覆えていない状態: 実機の音・通知・広告(空応答)、アプリ起動時の `main()`(初期化と言語の復元。`TorisApp` の外)、
/// ラジオは本物のエンジンのまま(端末の音が無いので、読み込みの結果だけ。細かい状態は `RadioPage` の試験が見る)。
Future<List<String>> _torisAppDrawn(WidgetTester t) async {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const adsChannel = 'plugins.flutter.io/google_mobile_ads';
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async => true);
  m.setMockMethodCallHandler(const MethodChannel('toris/new_bird'), (c) async => null);
  m.setMockMethodCallHandler(const MethodChannel('toris/alarm'), (c) async => null);
  m.setMockMessageHandler(adsChannel, (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
  addTearDown(() {
    for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
      m.setMockMethodCallHandler(MethodChannel(n), null);
    }
    m.setMockMessageHandler(adsChannel, null);
  });
  t.view.devicePixelRatio = 2.625;
  t.view.physicalSize = const Size(1080, 5250);
  addTearDown(t.view.reset);
  final out = <String>[];
  String en(String k) => L10n.lang.value == Lang.ja ? L10n.ja[k]! : k;

  Future<void> run(String label) async {
    await t.runAsync(() async {
      await t.pumpWidget(TorisApp());
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await t.pump();
      }
    });
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    void grab(String state, List<String> need) {
      final now = _drawn(t);
      for (final n in need) {
        if (!now.contains(n)) throw StateError('試験の組み方: 「$label・$state」が描かれていない($n) ${now.reversed.take(25).toList()}');
      }
      out.addAll(now);
    }

    Future<void> tab(String name) async {
      await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(en(name))));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> sub(String name) async {
      await t.tap(find.text(en(name)).first);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    grab('庭', [en('Garden'), en('Guide'), en('Sounds')]);
    // 数日ぶりに開いた既存セーブには「おかえり」の板が出る(本体の作り)。描かれた文字を集めてから閉じる。
    if (find.byType(Dialog).evaluate().isNotEmpty) {
      grab('庭・開いた直後の板', []);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    // チュートリアル中は他のタブが押せない(本体の作り)。押せる状態のときだけ回る。
    final locked = find.byType(IgnorePointer).evaluate().any((e) =>
        (e.widget as IgnorePointer).ignoring &&
        find.descendant(of: find.byWidget(e.widget), matching: find.byType(NavigationBar)).evaluate().isNotEmpty);
    if (!locked) {
      await tab('Guide');
      grab('図鑑・来た鳥', [en('Who eats what')]);
      await sub('Who eats what');
      grab('図鑑・だれが何を食べるか', [en('Birds that came')]);
      await tab('Sounds');
      grab('音・ラジオ', [en('Wake')]);
      await sub('Wake');
      grab('音・目覚まし', [en('Radio')]);
      await tab('Garden');
    } else if (label == '既存セーブあり') {
      throw StateError('試験の組み方: 既存セーブなのにタブが押せない');
    }
    // 庭の起動(非同期)が終わってから片づける(途中で消すと、消えた State へ知らせが飛ぶ。本体では起きない)。
    await t.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await t.pump();
      }
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  // ① 初回起動(保存なし)
  SharedPreferences.setMockInitialValues({});
  await run('初回起動');
  // ② 既存セーブあり(案内済み・植えた庭・図鑑が増えた)
  SharedPreferences.setMockInitialValues({});
  final d = _realData();
  final g = Garden(d, biomeId: 'kyoto')..settleFeeders();
  g.plant('camellia');
  g.plant('egonoki');
  g.tutorialStep = core.kTutorialSteps;
  g.startedDay = '2000-01-01';
  g.discovered.addAll(['mejiro', 'hiyodori', 'enaga', 'shijukara']);
  await t.runAsync(() => g.save());
  await run('既存セーブあり');
  return out;
}

final Map<String, Future<List<String>> Function(WidgetTester)> _widgetProbes = {
  'alarm/morning_card.dart#_receiptRows': _receiptRowsDrawn,
  'garden/season_sets_card.dart#SeasonSetsCard': _seasonSetsDrawn,
  'garden/regulars_ui.dart#RegularCard': _regularCardDrawn,
  'garden/milestone_card.dart#_MilestoneDialogState': _milestoneDialogDrawn,
  'garden/elapsed_card.dart#_ElapsedDialogState': _elapsedDialogDrawn,
  'garden/walk_card.dart#_WalkCardDialogState': _walkCardDialogDrawn,
  'garden/postcard.dart#_PostcardDialogState': _postcardDialogDrawn,
  'garden/week_letter_door.dart#showWeekLetter': _weekLetterDrawn,
  'garden/popups.dart#showFirstBirdPopup': _firstBirdDrawn,
  'garden/popups.dart#showMetBirdPopup': _metBirdDrawn,
  'garden/popups.dart#showWelcomeBackPopup': _welcomeBackDrawn,
  'garden/popups.dart#_ArrivalRevealState': _welcomeBackDrawn,
  'garden/popups.dart#_arrivalRow': _welcomeBackDrawn,
  'garden/guide_page.dart#_OutLinks': _guideDrawn,
  'garden/guide_page.dart#_Row': _guideDrawn,
  'garden/guide_page.dart#_Entry': _guideDrawn,
  'alarm/alarm_page.dart#_AlarmPageState': _alarmPageDrawn,
  'alarm/alarm_page.dart#_ReliabilityCard': _alarmPageDrawn,
  'garden/garden_page.dart#_GardenPageState': _gardenPageDrawn,
  'radio/radio_page.dart#_RadioPageState': _radioPageDrawn,
  'main.dart#TorisApp': _torisAppDrawn,
};

/// 言語の判定そのもの・文言を持たない補助。文字を出すのは呼ぶ側。
const _h = '言語の判定または文字を作らない補助。文字を出すのは呼ぶ側で、呼ぶ側は目録に載っている';

/// 非公開で試験から呼べない。公開の関数経由で出る文字を見ている。
const _p = '非公開で試験から呼べない。これを使う公開関数の出力を英語で見ている';

const int _exemptCount = 18; // 補助 8 + 非公開の補助 4 + データ名/言語列挙など 6
const int _widgetProbeCount = 21;
const int _probeCount = 152;

const Map<String, String> _exempt = {
  // 補助(言語の判定・文字を作らない)
  'garden/connection_garden.dart#_ja': _h,
  'garden/elapsed_card.dart#_ja': _h,
  'garden/elapsed_marks.dart#_ja': _h,
  'garden/garden_walk.dart#_ja': _h,
  'garden/milestone_card.dart#_ja': _h,
  'garden/regulars.dart#_ja': _h,
  'garden/walk_card.dart#_ja': _h,
  'i18n.dart#_lj': _h,
  'garden/arrival_beats.dart#_charm': _p,
  'garden/regulars.dart#_dayText': _p,
  'garden/why_came.dart#_plantWithPart': _p,
  'i18n.dart#_joinNames': _p,
  'i18n.dart#Lang': '言語の選択肢の列挙(en / ja)。文言ではない',
  'i18n.dart#nameOf': 'データ(birds.json 等)の名前を引く。英語名が無いデータは別問題(#179 §5)。文言は持たない',
  'i18n.dart#speciesName': 'nameOf と同じ(データ由来の名前)。文言は持たない',
  'i18n.dart#registerSpeciesNames': 'データ由来の名前の登録。文言は持たない',
  'i18n.dart#L10n':
      '言語の切り替えと辞書そのもの(`ja` は辞書の名前)。辞書の訳は i18n_test と audit の辞書検査が見る',
  'ui/lang_button.dart#LangButton':
      '言語を切り替えるボタン。表示は「EN / 日本語」の自称で、どちらの言語でも同じ(言語の名前は自分の言語で書く)',
};

void main() {
  tearDown(() => L10n.lang.value = Lang.en);

  final inv = inventory();

  test('目録は空でない(数え方が壊れたら落ちる)', () {
    expect(inv.length, greaterThan(100));
    expect(inv.keys, contains('garden/regulars.dart#markLine'));
    expect(inv.keys, contains('i18n.dart#calTitle'));
  });

  test('分岐する宣言は、全部が「実文字を見る」か「理由付きの対象外」のどちらかに載っている(列挙漏れ)', () {
    final known = {..._probes.keys, ..._widgetProbes.keys, ..._exempt.keys};
    final missing = [for (final k in inv.keys) if (!known.contains(k)) k]..sort();
    expect(missing, isEmpty,
        reason: '言語で分岐する宣言が、英語に日本語が漏れない試験の一覧に載っていない。\n'
            '文字を返す関数なら _probes に足す。足せないなら _exempt に「理由つき」で足す。\n$missing');
  });

  test('一覧にあるのに目録に無い物は残さない(消した・名前を変えた物の古い登録)', () {
    final stale = [for (final k in {..._probes.keys, ..._widgetProbes.keys, ..._exempt.keys}) if (!inv.containsKey(k)) k]..sort();
    expect(stale, isEmpty);
  });

  test('「実文字を見る」と「対象外」は重ならない・対象外の理由は空でない', () {
    expect(_probes.keys.where(_exempt.containsKey), isEmpty);
    expect(_widgetProbes.keys.where(_exempt.containsKey), isEmpty);
    expect(_widgetProbes.keys.where(_probes.containsKey), isEmpty);
    for (final e in _exempt.entries) {
      expect(e.value.trim().length, greaterThanOrEqualTo(15), reason: '${e.key}: 理由が短い');
    }
  });

  test('英語では、実文字を見る全関数の出力に日本語の文字(全角の記号も)が出ない', () {
    L10n.lang.value = Lang.en;
    final bad = <String>[];
    for (final e in _probes.entries) {
      for (final s in e.value()) {
        if (_jp.hasMatch(s)) bad.add('${e.key}: $s');
      }
    }
    expect(bad, isEmpty);
  });

  test('日本語でも呼べて、英語とは別の文が出る(英語側だけを見て通る試験の見落とし防止)', () {
    // 同じ文字列が両方で出てよい物(数字や記号だけの組み)は、ここに理由つきで書く。
    const sameOk = <String>{};
    final same = <String>[];
    for (final e in _probes.entries) {
      L10n.lang.value = Lang.ja;
      final ja = e.value();
      L10n.lang.value = Lang.en;
      final en = e.value();
      expect(ja.length, en.length, reason: e.key);
      if (!sameOk.contains(e.key) && ja.join('|') == en.join('|')) same.add(e.key);
      if (!ja.any(_jp.hasMatch)) same.add('${e.key}(日本語に日本語が無い)');
    }
    expect(same, isEmpty);
  });

  // 描いた文字を見る(widget test)。英語では日本語が1文字も無い・日本語では英語と別の文が出る。
  for (final e in _widgetProbes.entries) {
    testWidgets('描かれた文字: 英語では日本語が出ない・日本語では別の文が出る — ${e.key}', (tester) async {
      L10n.lang.value = Lang.en;
      final en = await e.value(tester);
      L10n.lang.value = Lang.ja;
      final ja = await e.value(tester);
      expect(en, isNotEmpty, reason: e.key);
      expect([for (final s in en) if (_jp.hasMatch(s)) s], isEmpty, reason: '${e.key}: 英語で描かれた文字に日本語');
      expect(ja.any(_jp.hasMatch), isTrue, reason: '${e.key}: 日本語で描かれた文字に日本語が無い');
      expect(ja.join('|'), isNot(en.join('|')), reason: '${e.key}: 英語と日本語が同じ');
    });
  }

  // 構文の静的検査: `ja ? '日本語' : '英語'` の else 側(単純な1行の直書き)に日本語が無い。
  // 部品の中の直書きなど、呼べない物の穴を、安く塞ぐ。複数行・変数経由は見えない(限界は設計 §5)。
  test('else 側の単純な直書きに日本語が無い(部品の中も含む)', () {
    final rx = RegExp(r"""\b_?ja\s*\?\s*'(?:[^'\\]|\\.)*'\s*:\s*'((?:[^'\\]|\\.)*)'""");
    final bad = <String>[];
    var seen = 0;
    for (final e in inv.entries) {
      for (final m in rx.allMatches(e.value)) {
        seen++;
        if (_jp.hasMatch(m.group(1)!)) bad.add('${e.key}: ${m.group(1)}');
      }
    }
    expect(seen, greaterThan(20), reason: '検査が何も見ていない(正規表現が壊れた)');
    expect(bad, isEmpty);
  });

  // 対象外の件数を固定する。増やす・減らすときはここと設計文書の数を一緒に直す
  // (対象外リストが静かに膨らむのを、差分で見えるようにする)。
  test('対象外の件数が、設計文書に書いた数と一致する', () {
    expect(_exempt.length, _exemptCount);
    expect(_probes.length, _probeCount);
    expect(_widgetProbes.length, _widgetProbeCount);
    expect(inv.length, _exempt.length + _probes.length + _widgetProbes.length);
  });
}
