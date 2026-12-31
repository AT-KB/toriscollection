/// 英語を選んでいる人に、日本語が漏れないこと(issue #179)。
///
/// `tools/migration_audit.py` は**書き方(構文)**で見る。こちらは**実際に出る文字**を見る
/// (else 側の取り違えなど、構文では見分けられないものを拾う)。
/// 日本語ロケールでは従来どおり日本語が出ることも一緒に確かめる。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/connection_garden.dart';
import 'package:toris_app/garden/elapsed_marks.dart';
import 'package:toris_app/garden/milestone_card.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/species_milestone.dart';
import 'package:toris_app/garden/stopped_milestone.dart';
import 'package:toris_app/garden/walk_card.dart';
import 'package:toris_app/i18n.dart';

final _jp = RegExp(r'[぀-ゟ゠-ヿ一-鿿＀-￯]');

List<String> _texts() => [
      connEntryTitle(), connEntrySub(), connTitle(), connNote(), connEmpty(), connHint(),
      elapsedCardEntryLabel(), elapsedCardTitle(), elapsedCardLine('Hiyodori', 10),
      elapsedCardDateLine('2026-12-01'), elapsedCardHonesty(), elapsedCardNote(),
      featherCardTier(3), featherCardLine('Hiyodori', 3), featherNoDateLine(),
      milestoneCardEntryLabel(), milestoneCardTitle(), milestoneCardNote(),
      walkCardEntryLabel(), walkCardTitle(), walkCardHeading(), walkCardOlderLabel(),
      walkCardNewerLabel(), walkCardNote(),
      speciesMilestoneText(5, ja: false), stoppedMilestoneText(7, ja: false),
      for (var t = 0; t <= 6; t++) keeperTitle(t),
      for (var t = 0; t <= 5; t++) bondTierName(t),
      regularPointsLine(12, 2), regularFeathersLine(3), regularHonestyText(),
      keeperNoteLine(), namePromptTitle(), namePromptBody(), nameOtherLabel(),
      nameLaterLabel(), nameChangeLabel(), nameGiveLabel(),
      namedDayLine('2026-12-01'), formerNamesLine(['A', 'B']),
      for (final k in ['days10', 'days50', 'days100', 'year1']) ...[
        markText(k), markLine(k, ''), markLine(k, '2026-12-01'),
      ],
      ...nameCandidates('hiyodori'), ...nameCandidates('mejiro'),
    ];

void main() {
  tearDown(() => L10n.lang.value = Lang.en);

  test('英語では、どの文言にも日本語の文字(全角の記号も)が出ない', () {
    L10n.lang.value = Lang.en;
    final bad = [for (final s in _texts()) if (_jp.hasMatch(s)) s];
    expect(bad, isEmpty);
  });

  test('日本語では従来どおり日本語が出る(英語化で日本語側を壊していない)', () {
    L10n.lang.value = Lang.ja;
    expect(markLine('days10', ''), '・会えた日が10日になった');
    expect(markLine('year1', '2026-12-01'), startsWith('・初めて会ってから1年('));
    expect(connTitle(), 'つながりの庭');
    expect(keeperTitle(6), '庭の語り部');
    expect(nameCandidates('hiyodori').every(_jp.hasMatch), isTrue);
  });

  test('英語の印は「· 」で、全角の中黒ではない(今回の実漏れ markLine)', () {
    L10n.lang.value = Lang.en;
    expect(markLine('days10', ''), '· Met on 10 different days');
  });
}
