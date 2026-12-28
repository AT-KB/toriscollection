/// 週の手紙をしまう棚(#128): 冪等・書き換えなし・保存の無い庭で入口が増えない・旧セーブ互換。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/letter_shelf.dart';
import 'package:toris_app/garden/record_doors.dart';
import 'package:toris_app/garden/week_letter_door.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'),
    parts: {for (final e in _j('bird_plant_parts').entries) e.key: '${e.value}'});

void main() {
  final data = _real();
  final bird = data.birds.keys.first;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  // 2026-12-28(月)。先週 = 12/21〜12/27。
  final now = DateTime(2026, 12, 28);

  test('同じ週は何度しまっても1通・書き換わらない', () {
    final s = LetterShelf();
    expect(s.keep('2026-12-14', ['a']), isTrue);
    expect(s.keep('2026-12-14', ['b']), isFalse);
    expect(s.of('2026-12-14')!.lines, ['a']);
    expect(LetterShelf.fromJsonString(s.toJsonString()).toJsonString(), s.toJsonString());
  });

  test('保存の無い庭(旧セーブ)では過去の手紙は無い・壊れた値でも落ちない', () {
    expect(hasPastLetters(Garden(data, biomeId: 'kyoto'), now), isFalse);
    expect(LetterShelf.fromJsonString(null).isEmpty, isTrue);
    expect(LetterShelf.fromJsonString('{broken').isEmpty, isTrue);
  });

  test('直近の1週だけでは「過去」に出ない。それより前だけ出る', () {
    final s = LetterShelf()..keep('2026-12-21', ['x']);
    expect(s.past(now), isEmpty);
    s.keep('2026-12-14', ['y']);
    expect(s.past(now).map((e) => e.week), ['2026-12-14']);
  });

  test('開いて・開き直して・保存して読み戻しても、しまった文面は変わらない', () async {
    final g = Garden(data, biomeId: 'kyoto');
    g.log.addVisit(bird, '2026-12-22');
    final l = weekLetter(g, now)!;
    final key = dayKeyOf(l.start);
    expect(g.letters.has(key), isFalse);
    g.letters.keep(key, ['届いた文面']);
    // 後から記録が変わっても、しまった分は書き換わらない
    g.log.addClose(bird, '2026-12-23');
    expect(g.letters.keep(key, ['別の文面']), isFalse);
    await g.save();
    final g2 = Garden(data, biomeId: 'kyoto');
    await g2.restore();
    expect(g2.letters.of(key)!.lines, ['届いた文面']);
    await g2.save(); // 2回目の保存・読み込みでも同じ
    final g3 = Garden(data, biomeId: 'kyoto');
    await g3.restore();
    expect(g3.letters.toJsonString(), g2.letters.toJsonString());
  });

  testWidgets('入口: 保存の無い庭では増えない / 過去の手紙があれば出て1タップで読める(日付だけ)', (t) async {
    Future<void> pump(Garden g) => t.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: GardenRecordLinks(g: g, now: now)))));
    final g = Garden(data, biomeId: 'kyoto');
    await pump(g);
    expect(find.byKey(const ValueKey('past_letters_link')), findsNothing);
    g.letters.keep('2026-12-07', ['むかしの手紙の本文']);
    await pump(g);
    expect(find.byKey(const ValueKey('past_letters_link')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('past_letters_link')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('saved_letter_2026-12-07')), findsOneWidget);
    expect(find.textContaining('12月7日'), findsOneWidget);
    expect(find.text('むかしの手紙の本文'), findsNothing); // 一覧では日付だけ
    await t.tap(find.byKey(const ValueKey('saved_letter_2026-12-07')));
    await t.pumpAndSettle();
    expect(find.text('むかしの手紙の本文'), findsOneWidget);
  });

  testWidgets('先週の手紙の入口を出すと、届いた文面がしまわれ、開き直しても重複しない', (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    g.log.addVisit(bird, '2026-12-22');
    Future<void> pump() => t.pumpWidget(MaterialApp(
        home: Scaffold(body: WeekLetterDoor(g: g, now: now))));
    await pump();
    expect(g.letters.has('2026-12-21'), isTrue);
    final first = g.letters.of('2026-12-21')!.lines;
    g.log.addClose(bird, '2026-12-24'); // 後から記録が増えても
    await pump();
    expect(g.letters.of('2026-12-21')!.lines, first);
    expect(LetterShelf.fromJsonString(g.letters.toJsonString()).past(DateTime(2027, 1, 20)).length, 1);
  });
}
