/// きょうの一羽。**Python(`tools/daily_bird.py`)と同じ鳥を選ぶか**を突き合わせる。
///
/// 毎朝の投稿動画は Python で選んだ鳥で作る。アプリが違う鳥を出すと、
/// 動画を見て開いた人に別の鳥が待っていることになる。
///
/// 2026-11-29(「庭の見た目」§9): 答えになれる鳥を「小さい絵と大きい絵の両方がある鳥」から
/// **「ちびドット・写真・録音の3つがそろう鳥」**に広げた。fixture には Python が読んだ
/// **材料(3つ)と、そこから作った候補**も入っている。
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:toris_core/toris_core.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('test/fixtures/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final birds = _j('birds');
  final biomes = _j('biomes');
  final offsets = _j('season_offset');
  final fx = _j('daily_bird');
  final materials = (fx['materials'] as Map).cast<String, dynamic>();
  Set<String> m(String k) => {for (final a in materials[k] as List) '$a'};
  final eligible = {for (final a in fx['eligible'] as List) '$a'};
  final cases = (fx['cases'] as List).cast<Map>();

  test('同じ材料(ちびドット・写真・録音)から、Python と同じ候補を作る', () {
    final mine = dailyEligible(
        chibi: m('chibi'), photos: m('photos'), recordings: m('recordings'));
    expect(mine, eligible);
    // 3つのどれが欠けても候補に入らない(録音の無い鳥は、問いが鳴らせない)。
    for (final id in {...m('chibi'), ...m('photos'), ...m('recordings')}) {
      final all3 = m('chibi').contains(id) &&
          m('photos').contains(id) &&
          m('recordings').contains(id);
      expect(eligible.contains(id), all3, reason: id);
    }
  });

  test('そろう鳥は土地ごとにすべて候補に入り、400日のどこかで1回以上答えになる', () {
    for (final biome in ['kyoto', 'charlotte']) {
      final want = landBirds(biome, birds).where(eligible.contains).toSet();
      expect(want, isNotEmpty, reason: biome);
      final got = {
        for (final c in cases.where((c) => c['biome'] == biome)) '${c['answer']}'
      };
      expect(got, want, reason: '$biome: 答えにならない鳥 ${want.difference(got)}');
    }
  });

  test('Python と同じ日・同じ土地で、同じ答え・同じ選択肢・同じ並び(800件)', () {
    expect(cases.length, greaterThan(700));
    for (final c in cases) {
      final day = DateTime.parse('${c['day']}');
      final q = dailyBirdQuiz(
          day: day,
          biomeId: '${c['biome']}',
          birds: birds,
          biomes: biomes,
          seasonOffset: offsets,
          eligible: eligible);
      expect(q, isNotNull, reason: '${c['day']} ${c['biome']}');
      expect(q!.dayIndex, c['dayIndex']);
      expect(q.answer, c['answer'], reason: '${c['day']} ${c['biome']}');
      expect(q.choices, [for (final x in c['choices'] as List) '$x'],
          reason: '${c['day']} ${c['biome']}');
    }
  });

  test('選択肢は4つ・重複なし・答えを含む・同じ土地の鳥だけ', () {
    for (final c in cases) {
      final ch = [for (final x in c['choices'] as List) '$x'];
      expect(ch.length, 4);
      expect(ch.toSet().length, 4);
      expect(ch, contains(c['answer']));
      final land = landBirds('${c['biome']}', birds);
      expect(ch.every(land.contains), isTrue);
    }
  });

  test('答えはちびドット・写真・録音がそろい、その月の適温の幅の内側の鳥(季節外れを出さない)', () {
    for (final c in cases) {
      final day = DateTime.parse('${c['day']}');
      final a = '${c['answer']}';
      expect(eligible, contains(a));
      final t = currentTemperature('${c['biome']}', day.month, biomes, offsets);
      expect(temperatureFit(t, (birds[a] as Map)['temp_fit'] as List?),
          greaterThan(kDailyFitMin), reason: '${c['day']} $a');
    }
  });

  test('同じ鳥は続けて出ない(少なくとも7日はあく)', () {
    for (final biome in ['kyoto', 'charlotte']) {
      final last = <String, int>{};
      for (final c in cases.where((c) => c['biome'] == biome)) {
        final a = '${c['answer']}';
        final d = c['dayIndex'] as int;
        if (last.containsKey(a)) {
          expect(d - last[a]!, greaterThanOrEqualTo(7), reason: '$biome $a ${c['day']}');
        }
        last[a] = d;
      }
    }
  });
}
