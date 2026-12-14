/// 庭の虫は**種名を出さず、アイコン数個で「虫がいる」だけ**を見せる
/// (CEO 2026-11-29「虫は区別いらない、出すとしても数種類のアイコン程度」、
/// 戦略 `2026-11-29_鳥と植物の見える化_戦略.md` §3 の 6)。
///
///  - I1 庭に虫の種名が出ない
///  - I2 虫がいるときだけアイコンが出る(0匹なら出ない)。数は虫の数に応じて最大3つ
///  - I3 日英で文言がある
///  - I4 ゼロ状態は `zero_state_test.dart` に1行
///
/// 食物網の計算(`engine.dart`)とネットワーク図(`network_page.dart`)は変えていない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_page.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final insects = _j('insects');
  final plants = _j('plants');
  tearDown(() => L10n.lang.value = Lang.en);

  test('I2: アイコンの数は虫の数に応じて最大3つ。0匹なら空', () {
    expect(insectIconsFor(0), isEmpty);
    expect(insectIconsFor(-1), isEmpty);
    expect(insectIconsFor(1), hasLength(1));
    expect(insectIconsFor(2), hasLength(2));
    expect(insectIconsFor(3), hasLength(3));
    expect(insectIconsFor(17), hasLength(3));
    // 数種類のアイコンで、同じものを並べない。
    expect(insectIconsFor(3).toSet(), hasLength(3));
  });

  for (final lang in Lang.values) {
    testWidgets('I1: 虫がたくさんいても、庭に出るのはアイコンだけで種名は出ない(${lang.name})',
        (tester) async {
      L10n.lang.value = lang;
      // 8月の京都に、その土地の植物を全部植えた庭(虫がいちばん多く湧く)。
      final web = core.buildFoodWeb(
        plantedPlants: [
          for (final e in plants.entries)
            if (((e.value as Map)['biome'] as List? ?? const [])
                .contains('kyoto'))
              e.key
        ],
        biomeId: 'kyoto',
        month: 8,
        plantsData: plants,
        insectsData: insects,
        birdsData: _j('birds'),
        biomes: _j('biomes'),
        seasonOffset: _j('season_offset'),
      );
      expect(web.insects.length, greaterThan(3), reason: '虫が湧く庭で見る');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: GardenInsects(web.insects.length))));
      for (final icon in insectIconsFor(web.insects.length)) {
        expect(find.text(icon), findsOneWidget);
      }
      expect(find.byType(Text), findsNWidgets(3), reason: 'アイコン3つだけ');
      for (final e in insects.entries) {
        final m = (e.value as Map).cast<String, dynamic>();
        for (final name in [m['english'], m['name'], nameOf(m, e.key)]) {
          if (name == null || '$name'.isEmpty) continue;
          expect(find.textContaining('$name'), findsNothing,
              reason: '${e.key} の名前 $name が出ている');
        }
      }
      // 読み上げは「虫がいる」の一言だけ(種名を読み上げない)。
      expect(find.bySemanticsLabel(t('Insects have come to your garden.')),
          findsOneWidget);
    });
  }

  testWidgets('I2: 虫がいなければ、何も出さない', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: GardenInsects(0))));
    expect(find.byType(Text), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Insect')), findsNothing);
  });

  test('I1: 庭の画面は、虫の名前を引いていない(種名のチップに戻っていない)', () {
    // コメントを除いた本文に、虫の種データから名前を引く書き方が無いこと。
    final src = File('lib/garden/garden_page.dart')
        .readAsLinesSync()
        .map((l) => l.contains('//') ? l.substring(0, l.indexOf('//')) : l)
        .join('\n');
    expect(src.contains('data.insects'), isFalse,
        reason: 'garden_page.dart が虫の種データ(名前)を引いている');
    expect(src.contains('GardenInsects('), isTrue, reason: '虫のアイコンを使っていない');
  });

  test('I3: 見出しと読み上げの一言は、日英どちらもある', () {
    for (final en in ['Insects', 'Insects have come to your garden.']) {
      expect(L10n.dictionary.containsKey(en), isTrue, reason: '$en の日本語が無い');
      L10n.lang.value = Lang.ja;
      expect(t(en), isNot(en));
      expect(RegExp(r'[぀-ヿ一-鿿]').hasMatch(t(en)), isTrue);
      L10n.lang.value = Lang.en;
      expect(t(en), en);
    }
  });
}
