/// 30日以降の愛着(issue #61): 推し鳥・週の手紙・見つけたつながり。
///
/// 守ること: **来訪の確率・結果を変えない**(推しは見せ方だけ)/ **記録にあることだけ**を言う
/// (でっち上げない)/ 罰しない・急かさない(%・連続・未達の言葉が出ない)/ 往復で何も失わない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/attachment.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/home_widget.dart';
import 'package:toris_app/garden/week_letter_door.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

void main() {
  final data = _real();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
  });

  /// 植えて、つながる鳥を1羽、図鑑に載せて庭に迎えた庭。
  ({Garden g, String bird}) linked() {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.plant('enoki');
    final bird = (g.web.birdLinks.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key)))
        .firstWhere((e) =>
            e.value.isNotEmpty &&
            core.landBirds('kyoto', data.birds).contains(e.key))
        .key;
    g.discovered.add(bird);
    g.visiting.add(bird);
    return (g: g, bird: bird);
  }

  group('推し鳥', () {
    test('図鑑に載っている鳥だけ選べる。いつでも変えられ、外せる', () {
      final r = linked();
      final other = data.birds.keys.firstWhere((b) => b != r.bird);
      expect(r.g.setFavorite(other), isFalse, reason: '会っていない鳥は選べない');
      expect(r.g.favorite, isNull);
      expect(r.g.setFavorite(r.bird), isTrue);
      expect(r.g.favorite, r.bird);
      r.g.discovered.add(other);
      expect(r.g.setFavorite(other), isTrue, reason: 'いつでも変えられる');
      expect(r.g.setFavorite(null), isTrue);
      expect(r.g.favorite, isNull);
    });

    test('推しは来訪の確率を変えない(同じ庭・同じ乱数なら、結果が1ビットも同じ)', () {
      Garden make() {
        final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
        g.plant('enoki');
        g.plant('sakura');
        g.lastSeenAt = DateTime.now().subtract(const Duration(days: 3));
        return g;
      }

      final a = make(), b = make();
      final fav = data.birds.keys.first;
      b.discovered.add(fav);
      b.setFavorite(fav);
      for (final id in data.birds.keys) {
        expect(b.arrivalOf(id).probability, a.arrivalOf(id).probability);
      }
      a.catchUp(Random(7));
      b.catchUp(Random(7));
      expect(b.lastArrivals, a.lastArrivals);
      expect(b.visiting, a.visiting);
      expect(b.lastFirstTimers.difference(a.lastFirstTimers), isEmpty);
    });

    test('推しは保存して読み戻せる。載っていない推しは外れるだけ(何も失わない)', () async {
      final r = linked();
      r.g.setFavorite(r.bird);
      await r.g.save();
      final back = Garden(data, biomeId: 'kyoto');
      await back.restore();
      expect(back.favorite, r.bird);

      SharedPreferences.setMockInitialValues({'toris_favorite': 'no_such_bird'});
      final bad = Garden(data, biomeId: 'kyoto');
      await bad.restore();
      expect(bad.favorite, isNull);
    });

    test('推しが実際に来たときだけ一文が出る(来ていなければ黙る)', () {
      final r = linked();
      r.g.birdDays[r.bird] = 3;
      expect(favoriteArrivalLine(r.g, [r.bird]), isNull, reason: '推しを選んでいない');
      r.g.setFavorite(r.bird);
      final s = favoriteArrivalLine(r.g, [r.bird])!;
      expect(s, contains('♥'));
      expect(s, contains('推し'));
      expect(s, contains('3日目'), reason: '会えた日数は実数');
      expect(favoriteArrivalLine(r.g, const []), isNull, reason: '来ていない回は何も言わない');
      L10n.lang.value = Lang.en;
      expect(favoriteArrivalLine(r.g, [r.bird]), contains('favorite'));
    });

    test('ホームウィジェット: 推しがいま庭にいれば、その子を出す。いなければ今までどおり', () {
      final r = linked();
      final second = data.birds.keys.firstWhere(
          (b) => b != r.bird && core.landBirds('kyoto', data.birds).contains(b));
      r.g.discovered.add(second);
      r.g.visiting.add(second);
      r.g.lastArrivals = [second];
      expect(pickTodayGuest(r.g), second, reason: '推しが無ければ今回来た子');
      r.g.setFavorite(r.bird);
      expect(pickTodayGuest(r.g), r.bird);
      r.g.visiting.remove(r.bird);
      expect(pickTodayGuest(r.g), second, reason: '推しが庭にいないなら、今までどおり');
    });
  });

  group('庭の記録と見つけたつながり', () {
    test('来訪(core が決めたもの)だけ記録される。何も植えていない庭は記録しない', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.plant('enoki');
      g.plant('sakura');
      g.lastSeenAt = DateTime.now().subtract(const Duration(days: 5));
      g.catchUp(Random(3));
      final visits = [for (final e in g.log.events) if (!e.close) e.bird];
      expect(visits.toSet(), g.lastArrivals.toSet().intersection(visits.toSet()));
      expect(g.log.events.every((e) => g.discovered.contains(e.bird)), isTrue);
      final empty = Garden(data, biomeId: 'kyoto')..settleFeeders();
      empty.lastSeenAt = DateTime.now().subtract(const Duration(days: 5));
      empty.catchUp(Random(3));
      expect(empty.log.isEmpty, isTrue);
    });

    test('見つかったつながりは、食物網に実在する辺だけ', () {
      final r = linked();
      final fresh = recordLinks(r.g, [r.bird], '2026-12-21');
      expect(fresh, isNotEmpty);
      for (final k in r.g.log.links.keys) {
        final i = k.indexOf('|');
        expect(k.substring(0, i), r.bird);
        final rest = k.substring(i + 1);
        final id = rest.substring(2);
        if (rest.startsWith('p:')) {
          expect(r.g.planted, contains(id));
          expect(data.birds[r.bird]['eats_plants'], contains(id));
        } else {
          expect((data.birds[r.bird]['eats_insects'] as List), contains(id));
        }
      }
      // 二度目は新しく見つかったものは無い。最初に見つけた日は動かない。
      expect(recordLinks(r.g, [r.bird], '2026-12-30'), isEmpty);
      expect(r.g.log.links.values.every((d) => d == '2026-12-21'), isTrue);
    });

    test('植えていなければつながりは何も見つからない(でっち上げない)', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      final b = core.landBirds('kyoto', data.birds).first;
      expect(linkKeysFor(g, b), isEmpty);
      expect(recordLinks(g, [b], '2026-12-21'), isEmpty);
    });

    test('記録は保存して読み戻せる。壊れた記録は空から(落ちない)・上限を超えたら古い方から', () {
      final log = GardenLog()
        ..addVisit('a', '2026-12-01')
        ..addVisit('a', '2026-12-01')
        ..addClose('a', '2026-12-01')
        ..addLinks(['a|p:x'], '2026-12-01');
      expect(log.events.length, 2, reason: '同じ日・同じ鳥・同じ種類は1件');
      final back = GardenLog.fromJsonString(log.toJsonString());
      expect(back.events.length, 2);
      expect(back.links, {'a|p:x': '2026-12-01'});
      expect(GardenLog.fromJsonString('{{{').isEmpty, isTrue);
      expect(GardenLog.fromJsonString(null).isEmpty, isTrue);
      expect(GardenLog.fromJsonString('{"events":[{"d":"x","b":"a"}],"links":{"k":1}}').isEmpty,
          isTrue);
      final big = GardenLog();
      for (var i = 0; i < kLogCap + 50; i++) {
        big.addVisit('b$i', '2026-12-01');
      }
      expect(big.events.length, kLogCap);
      expect(big.events.first.bird, 'b50');
    });
  });

  group('週の手紙', () {
    // 2026-12-28(月)に開いたとして、手紙は 12/21(月)〜12/27(日)。
    final now = DateTime(2026, 12, 28, 9);

    test('先週の記録だけが入る(その前の週・今週は入らない)', () {
      final r = linked();
      final other = data.birds.keys.firstWhere((b) => b != r.bird);
      r.g.log
        ..addVisit(r.bird, '2026-12-21')
        ..addVisit(r.bird, '2026-12-27')
        ..addClose(r.bird, '2026-12-23')
        ..addClose(r.bird, '2026-12-24')
        ..addVisit(other, '2026-12-20') // 前の週
        ..addVisit(other, '2026-12-28'); // 今週
      final l = weekLetter(r.g, now)!;
      expect(l.visited, [r.bird]);
      expect(l.close, {r.bird: 2});
      expect(dayKeyOf(l.start), '2026-12-21');
      expect(dayKeyOf(l.end), '2026-12-27');
    });

    test('記録が無い週は手紙を作らない(何も無かったと責めない)', () {
      final r = linked();
      r.g.log.addVisit(r.bird, '2026-12-10');
      expect(weekLetter(r.g, now), isNull);
      expect(weekLetter(Garden(data), now), isNull);
    });

    test('本文は記録にあることだけ。新しいつながり・推しは、あるときだけ。%や連続は言わない', () {
      final r = linked();
      r.g.log
        ..addVisit(r.bird, '2026-12-22')
        ..addClose(r.bird, '2026-12-22');
      var text = letterParagraphs(r.g, weekLetter(r.g, now)!).join('\n');
      final name = nameOf(data.birds[r.bird], r.bird);
      expect(text, contains(name));
      expect(text, contains('12月21日'));
      expect(text, contains('12月27日'));
      expect(text, isNot(contains('新しく見つかったつながり')), reason: '記録に無い');
      expect(text, isNot(contains('推し')), reason: '推しを選んでいない');
      recordLinks(r.g, [r.bird], '2026-12-22');
      r.g.discovered.add(r.bird);
      r.g.setFavorite(r.bird);
      text = letterParagraphs(r.g, weekLetter(r.g, now)!).join('\n');
      expect(text, contains('新しく見つかったつながり'));
      expect(text, contains('推しの$name'));
      for (final bad in ['%', '％', '連続', '未達', '達成', 'ノルマ', '失', 'しなかった', 'ませんでした']) {
        expect(text, isNot(contains(bad)), reason: '圧力・罰の言葉: $bad');
      }
      L10n.lang.value = Lang.en;
      final en = letterParagraphs(r.g, weekLetter(r.g, now)!).join('\n');
      expect(en, contains('Dec 21'));
      expect(en, contains('favorite'));
      final leaked = RegExp(r'[぀-ヿ一-龯]').allMatches(en).map((m) => m.group(0)).join();
      expect(leaked, isEmpty,
          reason: '英語を選んでいる人に日本語が漏れない(鳥名は辞書側)');
    });

    testWidgets('入口は記録がある週だけ。押すと手紙が開き、閉じても何も変わらない', (tester) async {
      final r = linked();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: WeekLetterDoor(g: r.g, now: now))));
      expect(find.byKey(const ValueKey('week_letter_door')), findsNothing);
      r.g.log.addVisit(r.bird, '2026-12-22');
      final before = r.g.log.toJsonString();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: WeekLetterDoor(g: r.g, now: now))));
      expect(find.byKey(const ValueKey('week_letter_door')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('week_letter_door')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('week_letter')), findsOneWidget);
      await tester.tap(find.text('とじる'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('week_letter')), findsNothing);
      expect(r.g.log.toJsonString(), before, reason: '読んでも記録は変わらない');
    });
  });

  group('図鑑', () {
    testWidgets('つながりは数だけ(%・全体の数は出さない)。推しはボタンで付け外しできる', (tester) async {
      final r = linked();
      tester.view.physicalSize = const Size(1080, 40000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: GuidePage(garden: r.g)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dex_link_total')), findsNothing,
          reason: '見つけたつながりが無ければ何も出さない');
      recordLinks(r.g, [r.bird], '2026-12-21');
      await tester.pumpWidget(MaterialApp(home: GuidePage(garden: r.g)));
      await tester.pumpAndSettle();
      final total = tester.widget<Text>(find.byKey(const ValueKey('dex_link_total')));
      expect(total.data, contains('${linkCount(r.g)}'));
      expect(total.data, isNot(contains('%')));
      expect(total.data, isNot(contains('/')));
      // 推し。
      final btn = find.byKey(ValueKey('dex_favorite_${r.bird}'));
      await tester.tap(find.byKey(ValueKey('dex_link_total')).first, warnIfMissed: false);
      final title = nameOf(data.birds[r.bird], r.bird);
      await tester.tap(find.text(title).first);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('dex_links_${r.bird}')), findsOneWidget);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(r.g.favorite, r.bird);
      expect(find.text('♥ $title'), findsOneWidget);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(r.g.favorite, isNull, reason: 'いつでも外せる');
    });
  });
}
