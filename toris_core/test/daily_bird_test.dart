/// きょうの一羽。**Python(`tools/daily_bird.py`)と同じ鳥を選ぶか**を突き合わせる。
///
/// 毎朝の投稿動画は Python で選んだ鳥で作る。アプリが違う鳥を出すと、
/// 動画を見て開いた人に別の鳥が待っていることになる。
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
  final art = {for (final a in fx['art'] as List) '$a'};
  final cases = (fx['cases'] as List).cast<Map>();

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
          withArt: art);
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

  test('答えは絵があり、その月の適温の幅の内側の鳥(季節外れを出さない)', () {
    for (final c in cases) {
      final day = DateTime.parse('${c['day']}');
      final a = '${c['answer']}';
      expect(art, contains(a));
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
