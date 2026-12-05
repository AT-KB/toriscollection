/// 毎日続く仕組み D4(積み上がりを見せる)。CEO 2026-11-19「全部OK」。
///
/// 守ること: 段が上がった瞬間・節目に届いた瞬間に**一度だけ** / 1回に1つ /
/// 合計なので減らない(言い方も責めない)。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/i18n.dart';

GardenData _data() => const GardenData(
      {'blue_jay': {'english': 'Blue Jay', 'name': 'アオカケス'}},
      {}, {}, {'kyoto': {'name_en': 'Kyoto', 'max_plants': 4}}, {}, {},
    );

const _quiet = AwayReport(hoursAway: 5, arrivals: [], departures: [], lostPlants: []);

void main() {
  test('なじみの段が2以上に上がったら、その段で一度だけ言う', () {
    final g = Garden(_data())..openDays = 7; // 段2(3・7・14・30日)
    g.shownHints.add('familiar_lv1');
    expect(welcomeHintFor(g, _quiet), familiarLevelLine(2));
    expect(welcomeHintFor(g, _quiet), isNull, reason: '同じ段では二度言わない');
    g.openDays = 14;
    expect(welcomeHintFor(g, _quiet), familiarLevelLine(3));
  });

  test('会った日数が節目に届いた鳥が庭にいたら、一度だけ言う', () {
    final g = Garden(_data())
      ..openDays = 1
      ..visiting.add('blue_jay')
      ..birdDays['blue_jay'] = 10;
    g.shownHints.add('familiar_lv1');
    final line = welcomeHintFor(g, _quiet);
    expect(line, badgeMomentLine(g.labelFor('blue_jay'), 10, '🌱'));
    expect(welcomeHintFor(g, _quiet), isNull, reason: '同じ節目では二度言わない');
    g.birdDays['blue_jay'] = 30;
    expect(welcomeHintFor(g, _quiet), contains('30'));
  });

  test('節目の言い方は、日本語でも英語でも数字を添える', () {
    expect(badgeMomentLine('メジロ', 10, '🌱'), contains('10'));
    expect(familiarLevelLine(3), contains('3'));
  });

  test('夜の一言とボタンは辞書にある', () {
    expect(
        L10n.dictionary.containsKey('🌙 Before bed, you can play the birds you '
            'have met, with rain or a campfire. There is a sleep timer.'),
        isTrue);
    expect(L10n.dictionary.containsKey('Play the radio'), isTrue);
  });
}
