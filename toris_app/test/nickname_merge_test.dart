/// 旧い「名前3つ」と新しい「1種1羽」の統合(issue #110)。
///
/// 守ること: **ユーザーが付けた名前を1つも消さない**/ なかよし・来訪・登録の記録を変えない /
/// 移行は一度きりで冪等 / 名前が出る面は**常連さん1羽の名前**で揃う(旧い名前は記録面にだけ残る)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/garden_walk.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// 台帳(常連さん)の1行。
Map<String, dynamic> _reg({String? name, int p = 12}) => {
      'n': ?name,
      'p': p,
      'fe': [
        [1, '2026-12-01'],
        [2, '2026-12-10']
      ],
      'm': <String, String>{},
    };

/// 旧セーブの形(保存値)から庭を起こす。
Future<Garden> _load(
    {Map<String, List<String>>? nicks, Map<String, Map<String, dynamic>>? regs, bool merged = false}) async {
  SharedPreferences.setMockInitialValues({
    if (nicks != null) 'toris_nicknames': jsonEncode(nicks),
    if (regs != null)
      'toris_regulars': jsonEncode({
        'asked': <String>[],
        if (merged) 'nm': true,
        'regs': regs,
      }),
  });
  final g = Garden(_real(), biomeId: 'kyoto');
  await g.restore();
  return g;
}

Set<String> _allNames(Garden g, String id) => {
      if (g.book.nameOf(id) != null) g.book.nameOf(id)!,
      ...?g.book.of(id)?.formerNames,
    };

void main() {
  setUp(() => L10n.lang.value = Lang.ja);
  tearDown(() => L10n.lang.value = Lang.en);

  const a = 'blue_jay';

  group('移行の4つの形', () {
    test('① 旧い名前3つだけ: 最初が常連さんの名前に、残りは呼ばれてきた名前に。3つとも残る', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピーコ', 'チュン']});
      expect(g.book.nameOf(a), 'ピョンタ');
      expect(g.book.of(a)!.formerNames, ['ピーコ', 'チュン']);
      expect(_allNames(g, a), {'ピョンタ', 'ピーコ', 'チュン'});
    });

    test('② 両方ある: 常連さんの名前が主のまま。旧い名前は全部、呼ばれてきた名前へ', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピョンタ', 'ピーコ']}, regs: {a: _reg(name: 'モモ', p: 30)});
      expect(g.book.nameOf(a), 'モモ');
      expect(g.book.of(a)!.formerNames, ['ピョンタ', 'ピーコ'], reason: '重複は1つ');
      expect(g.book.pointsOf(a), 30, reason: 'なかよしは変わらない');
      expect(g.book.of(a)!.feathers.length, 2);
    });

    test('③ 新しい台帳だけ: 何も変わらない', () async {
      final g = await _load(regs: {a: _reg(name: 'モモ')});
      expect(g.book.nameOf(a), 'モモ');
      expect(g.book.of(a)!.formerNames, isEmpty);
    });

    test('④ 名前なし: 何も作らない(常連さんの行も増えない)', () async {
      final g = await _load(regs: {a: _reg()});
      expect(g.book.nameOf(a), isNull);
      expect(g.book.regs.keys, [a]);
      final h = await _load();
      expect(h.book.regs, isEmpty);
    });

    test('旧い名前は保存形式にそのまま残る(消さない・表示と判定には使わない)', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピーコ']});
      await g.save();
      final p = await SharedPreferences.getInstance();
      expect(jsonDecode(p.getString('toris_nicknames')!), {a: ['ピョンタ', 'ピーコ']});
    });
  });

  group('冪等', () {
    test('移行を2回走らせても同じ(名前が重複しない)', () {
      final book = RegularBook();
      final nicks = {a: ['ピョンタ', 'ピーコ']};
      book.mergeLegacyNames(nicks);
      final once = book.toJsonString();
      book.legacyNamesMerged = false; // 旗が落ちても、足し込みは同じ結果
      book.mergeLegacyNames(nicks);
      expect(book.toJsonString(), once);
      expect(book.of(a)!.formerNames, ['ピーコ']);
    });

    test('保存→読み直しを繰り返しても、名前は増えも減りもしない', () async {
      var g = await _load(nicks: {a: ['ピョンタ', 'ピーコ', 'チュン']}, regs: {a: _reg(name: 'モモ')});
      final first = _allNames(g, a);
      for (var i = 0; i < 3; i++) {
        await g.save();
        g = Garden(_real(), biomeId: 'kyoto');
        await g.restore();
        expect(_allNames(g, a), first);
        expect(g.book.of(a)!.formerNames.length, 3);
      }
    });

    test('移行のあとに常連さんの名前を空にしても、旧い名前は再び主にならず消えもしない', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピーコ']});
      await g.save();
      g.book.setName(a, '');
      await g.save();
      final h = Garden(_real(), biomeId: 'kyoto');
      await h.restore();
      expect(h.book.nameOf(a), isNull, reason: '一度きり');
      expect(h.book.of(a)!.formerNames, ['ピーコ']);
    });
  });

  group('どの面も同じ1羽の名前', () {
    test('来訪の一文・週の手紙・歩み・図鑑の呼び名が、すべて常連さんの名前', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピーコ']}, regs: {a: _reg(name: 'モモ')});
      final label = g.labelFor(a);
      expect(label, contains('モモ'));
      for (final old in ['ピョンタ', 'ピーコ']) {
        expect(label, isNot(contains(old)));
      }
      final letter = letterParagraphs(
          g, WeekLetter(DateTime(2026, 12, 7), DateTime(2026, 12, 13), [a], {a: 2}, const []));
      final text = letter.join('\n');
      expect(text, contains(label));
      expect(text, isNot(contains('ピョンタ')));
      final walk = walkLine(WalkEntry('2026-12-10', WalkKind.bond, a, '2'), g);
      expect(walk, contains('モモ'));
      expect(walk, isNot(contains('ピョンタ')));
    });

    test('旧い名前で来ていた子が、移行後は常連さんの名前で表示される(来訪の判定は名前に依らない)', () async {
      final g = await _load(nicks: {a: ['ピョンタ', 'ピーコ']});
      g.visiting.add(a);
      expect(g.labelFor(a), contains('ピョンタ'));
      expect(g.visiting, [a]);
    });
  });
}
