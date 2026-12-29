/// 長期の記録(issue #75): 初鳴き・初花暦 / 多様性指数 / 回数クラブ / タイムカプセル。
///
/// 守ること: 実際にあったことだけ・減らない・失効しない・来訪の結果を変えない・100%に圧をかけない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/long_record.dart';
import 'package:toris_app/garden/plant_season.dart';
import 'package:toris_app/garden/long_record_page.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(
  _j('birds'),
  _j('plants'),
  _j('insects'),
  _j('biomes'),
  _j('season_offset'),
  _j('predators'),
);

void main() {
  final data = _real();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.ja;
    plantMomentLookup = (id, m) => null;
  });
  tearDown(() => plantMomentLookup = (id, m) => null);

  Garden fresh() => Garden(data, biomeId: 'kyoto')..settleFeeders();
  List<String> land() => core.landBirds('kyoto', data.birds);

  group('初鳴き・初花暦', () {
    test('その年に初めての日だけ書く。2回目は上書きしない。年が変われば、また書く', () {
      final r = LongRecord();
      expect(r.recordSong('a', '2027-03-02'), isTrue);
      expect(r.recordSong('a', '2027-03-09'), isFalse);
      expect(r.songFirst[2027]!['a'], '2027-03-02');
      expect(r.recordSong('a', '2028-02-27'), isTrue);
      expect(r.years, [2028, 2027], reason: '新しい年が上');
      expect(r.recordSong('a', 'bad'), isFalse, reason: '読めない日付は書かない');
    });

    test('来訪(core が決めたもの)と声が聞こえた鳥だけが書かれる。何も起きなければ空', () {
      final g = fresh();
      g.plant('enoki');
      g.plant('sakura');
      g.lastSeenAt = DateTime.now().subtract(const Duration(days: 5));
      g.catchUp(Random(3));
      final song = g.longRec.songFirst.values.expand((m) => m.keys).toSet();
      expect(song, containsAll(g.lastArrivals));
      expect(
        song.difference({...g.lastArrivals, ...g.lastHeard}),
        isEmpty,
        reason: '来ていない鳥・聞こえていない鳥は書かない',
      );
      final empty = fresh();
      empty.catchUp(Random(3));
      expect(empty.longRec.songFirst, isEmpty);
    });

    test('初花: 季節の窓が「咲いている」と言う月に開いたときだけ。窓が黙れば何も書かない', () {
      final g = fresh()..plant('sakura');
      g.recordLongToday(DateTime(2027, 4, 2));
      expect(g.longRec.bloomFirst, isEmpty, reason: '既定は窓が黙る(#71 を取り込むまで書かない)');

      plantMomentLookup = (id, m) => id != 'sakura'
          ? null
          : (m == 4 ? PlantMoment.bloom : (m == 6 ? PlantMoment.fruit : null));
      g.recordLongToday(DateTime(2027, 3, 30));
      expect(g.longRec.bloomFirst, isEmpty, reason: '咲く月でないとき');
      g.recordLongToday(DateTime(2027, 4, 2));
      g.recordLongToday(DateTime(2027, 4, 9));
      expect(g.longRec.bloomFirst[2027], {'sakura': '2027-04-02'});
      g.recordLongToday(DateTime(2027, 6, 1));
      expect(g.longRec.fruitFirst[2027], {'sakura': '2027-06-01'});
      g.recordLongToday(DateTime(2028, 4, 5));
      expect(g.longRec.bloomFirst[2028], {
        'sakura': '2028-04-05',
      }, reason: '年ごと');

      g.planted.clear();
      final h = fresh()..plant('ume');
      h.recordLongToday(DateTime(2027, 4, 2));
      expect(h.longRec.bloomFirst, isEmpty, reason: '植えていない植物は書かない');
    });
  });

  group('多様性指数', () {
    test('種の数だけで決まる。同じ鳥が何回来ても動かない', () {
      final g = fresh();
      final a = land().first;
      g.discovered.add(a);
      final one = diversityOf(g);
      expect(one.met, 1);
      for (var i = 0; i < 50; i++) {
        g.longRec.recordVisit(a, '2027-01-01');
      }
      g.birdDays[a] = 999;
      expect(diversityOf(g).percent, one.percent, reason: '総数では上がらない');
      g.discovered.add(land()[1]);
      expect(diversityOf(g).met, 2, reason: '種が増えると上がる');
    });

    test('85% で満開。一度届いたら残る', () {
      final g = fresh();
      final pool = land();
      final need = (pool.length * kFullBloomAt).ceil();
      g.discovered.addAll(pool.take(need - 1));
      expect(diversityOf(g).fullBloom, isFalse);
      expect(g.longRec.checkFullBloom(g, '2027-05-01'), isFalse);
      g.discovered.add(pool[need - 1]);
      expect(diversityOf(g).fullBloom, isTrue);
      expect(diversityOf(g).percent, lessThan(100), reason: '節目は100%より手前');
      expect(g.longRec.checkFullBloom(g, '2027-05-02'), isTrue);
      expect(
        g.longRec.checkFullBloom(g, '2027-05-09'),
        isFalse,
        reason: '日付は上書きしない',
      );
      expect(g.longRec.fullBloom['kyoto'], '2027-05-02');
    });

    test('別の土地の鳥は、この庭の指数に入らない', () {
      final g = fresh();
      final other = data.birds.keys.firstWhere((b) => !land().contains(b));
      g.discovered.add(other);
      expect(diversityOf(g).met, 0);
    });
  });

  group('回数クラブ', () {
    test('種ごと(10/50/100)と庭全体の節目に、届いた日を残す。減らない', () {
      final r = LongRecord();
      var fresh = <String>[];
      for (var i = 1; i <= 10; i++) {
        fresh = r.recordVisit('a', '2027-02-${i.toString().padLeft(2, '0')}');
      }
      expect(r.topClub('a'), 10);
      expect(r.clubs[clubKey('a', 10)], '2027-02-10');
      expect(r.clubs[clubKey('*', 10)], '2027-02-10');
      expect(fresh, containsAll([clubKey('a', 10), clubKey('*', 10)]));
      expect(r.recordVisit('a', '2027-03-01'), isEmpty, reason: '同じ節目は2度書かない');
      for (var i = 0; i < 40; i++) {
        r.recordVisit('b', '2027-04-01');
      }
      expect(r.gardenClubs, [10, 50], reason: 'a:11 + b:40 = 51');
      expect(r.topClub('b'), 10, reason: 'b は40回。50には届いていない');
      expect(r.clubs.containsKey(clubKey('b', 50)), isFalse);
    });

    test('来訪の結果は変えない(記録の有無で、同じ乱数なら同じ来訪)', () {
      Garden make() {
        final g = fresh()
          ..plant('enoki')
          ..plant('sakura');
        g.lastSeenAt = DateTime.now().subtract(const Duration(days: 4));
        return g;
      }

      final a = make(), b = make();
      b.longRec.recordVisit('x', '2027-01-01');
      a.catchUp(Random(11));
      b.catchUp(Random(11));
      expect(b.lastArrivals, a.lastArrivals);
      expect(b.visiting, a.visiting);
    });
  });

  group('種タイムカプセル', () {
    final today = DateTime(2027, 1, 10);
    const snap = CapsuleSnap(3, 20, 11);

    test('未来の日付にだけ封をできる。空・今日以前・3年より先・枠いっぱいは断る', () {
      final r = LongRecord();
      expect(r.seal('', today, DateTime(2027, 2, 1), snap), 'empty');
      expect(r.seal('こんにちは', today, today, snap), 'past');
      expect(r.seal('こんにちは', today, DateTime(2027, 1, 9), snap), 'past');
      expect(r.seal('こんにちは', today, DateTime(2031, 1, 1), snap), 'far');
      expect(r.seal('こんにちは', today, DateTime(2027, 1, 11), snap), isNull);
      for (var i = 1; i < kCapsuleCap; i++) {
        expect(r.seal('x$i', today, DateTime(2027, 2, 1), snap), isNull);
      }
      expect(r.seal('あふれる', today, DateTime(2027, 2, 1), snap), 'full');
      expect(kCapsuleCapHint, kCapsuleCap, reason: '文言の数と枠の数がずれていない');
    });

    test('日が来るまで開かない。過ぎたら、いつ開いてもよい(罰も期限も無い)', () {
      final r = LongRecord();
      r.seal('みらいへ', today, DateTime(2027, 3, 1), snap);
      final id = r.capsules.single.id;
      expect(r.open(id, '2027-02-28'), isNull);
      expect(r.capsules.single.openedDay, isNull);
      expect(r.open(id, '2029-12-31'), isNotNull, reason: '何年遅れても開く');
      expect(r.capsules.single.openedDay, '2029-12-31');
      expect(r.open(id, '2030-01-05')!.text, 'みらいへ', reason: '開いたあとも読み返せる');
      expect(r.capsules.single.openedDay, '2029-12-31', reason: '最初に開けた日を残す');
    });

    test('取り消せる。長すぎる手紙は上限で切る', () {
      final r = LongRecord();
      r.seal('あ' * 500, today, DateTime(2027, 3, 1), snap);
      expect(r.capsules.single.text.runes.length, kCapsuleTextMax);
      expect(r.discard(r.capsules.single.id), isTrue);
      expect(r.capsules, isEmpty);
    });

    test('たねは動かさない(封をしても、たねポケットは同じ)', () {
      final g = fresh();
      final before = g.pocket.toJsonString();
      g.longRec.seal('ひとこと', today, DateTime(2027, 3, 1), g.capsuleSnapNow());
      expect(g.pocket.toJsonString(), before);
    });
  });

  group('初花暦と季節表(#71)のつなぎ', () {
    // 既定の窓(季節表を引く)に戻す。試験の既定は PLANT_SEASONS オフ。
    final defaultLookup = plantMomentLookup;
    PlantMoment? Function(String, int) fresh0() =>
        (id, m) => plantMomentOf(id, m);
    test('既定オン(#106)では、咲く月に開けば既定の窓のまま記録される。オフ(enabled:false)なら何も書かない', () {
      expect(kPlantSeasons, isTrue, reason: '#106 で既定オン');
      plantMomentLookup = fresh0();
      final g = fresh()..plant('sakura');
      g.recordLongToday(DateTime(2027, 4, 2));
      expect(g.longRec.bloomFirst[2027], {'sakura': '2027-04-02'});
      expect(plantMomentOf('sakura', 4), PlantMoment.bloom);
      expect(plantMomentOf('sakura', 4, enabled: false), isNull);
      // 戻したとき(PLANT_SEASONS=false 相当)は何も書かない。
      plantMomentLookup = (id, m) => plantMomentOf(id, m, enabled: false);
      final h = fresh()..plant('sakura');
      h.recordLongToday(DateTime(2027, 4, 2));
      expect(h.longRec.bloomFirst, isEmpty);
    });

    test('オンのときは、表の花・実の月だけ。同じ年は初回だけ。年が変われば、また書く', () {
      plantMomentLookup = (id, m) => plantMomentOf(id, m, enabled: true);
      final g = fresh()
        ..plant('sakura')
        ..plant('kaki');
      g.recordLongToday(DateTime(2027, 2, 1)); // 蕾にもならない月
      expect(g.longRec.bloomFirst, isEmpty);
      g.recordLongToday(DateTime(2027, 4, 2));
      g.recordLongToday(DateTime(2027, 4, 20));
      expect(g.longRec.bloomFirst[2027], {'sakura': '2027-04-02'});
      g.recordLongToday(DateTime(2027, 10, 5));
      g.recordLongToday(DateTime(2027, 11, 5));
      expect(g.longRec.fruitFirst[2027], {'kaki': '2027-10-05'});
      g.recordLongToday(DateTime(2028, 4, 1));
      expect(g.longRec.bloomFirst[2028], {'sakura': '2028-04-01'});
      expect(g.longRec.bloomFirst[2027], {
        'sakura': '2027-04-02',
      }, reason: '過去は書き換えない');
    });

    test('過去分は作らない: 初めて開いた日の分しか書かない。植えていない植物・表に無い植物も書かない', () {
      plantMomentLookup = (id, m) => plantMomentOf(id, m, enabled: true);
      final g = fresh()..plant('pine');
      g.recordLongToday(DateTime(2027, 4, 2));
      expect(g.longRec.bloomFirst, isEmpty, reason: '松は表に無い。植えていない桜も書かない');
      g.plant('sakura');
      g.recordLongToday(DateTime(2027, 4, 9));
      expect(g.longRec.bloomFirst[2027], {
        'sakura': '2027-04-09',
      }, reason: '植えたあとに開いた日から。さかのぼって4/2にしない');
    });

    test('出典で確かめていない(sure: false)種は、暦に書かない', () {
      final unsure = [
        for (final e in kPlantPhenology.entries)
          if (!e.value.sure) e.key,
      ];
      for (final id in unsure) {
        for (var m = 1; m <= 12; m++) {
          expect(plantMomentOf(id, m, enabled: true), isNull, reason: id);
        }
      }
    });
    tearDown(() => plantMomentLookup = defaultLookup);
  });

  group('保存', () {
    test('全部を保存して読み戻せる。壊れた保存は空で始まり、落ちない', () async {
      final g = fresh();
      g.longRec
        ..recordSong('a', '2027-03-02')
        ..recordVisit('a', '2027-03-02')
        ..seal(
          'ひとこと',
          DateTime(2027, 1, 1),
          DateTime(2027, 6, 1),
          const CapsuleSnap(1, 2, 3),
        );
      plantMomentLookup = (id, m) => PlantMoment.bloom;
      g.plant('sakura');
      g.longRec.recordPlants(g.planted, '2027-04-01', 4);
      await g.save();
      final back = Garden(data, biomeId: 'kyoto');
      await back.restore();
      expect(back.longRec.songFirst[2027], {'a': '2027-03-02'});
      expect(back.longRec.visits, {'a': 1});
      expect(back.longRec.bloomFirst[2027], {'sakura': '2027-04-01'});
      expect(back.longRec.capsules.single.text, 'ひとこと');
      expect(back.longRec.capsules.single.snap.visits, 2);

      for (final bad in [
        '{',
        '[]',
        '{"song":5,"caps":[1,{"i":"x"}],"visits":{"a":"b"}}',
      ]) {
        expect(LongRecord.fromJsonString(bad).isEmpty, isTrue, reason: bad);
      }
      expect(LongRecord.fromJsonString(null).isEmpty, isTrue);
    });

    test('古いセーブ(この記録が無い)のまま開いても、何も失わず空から始まる', () async {
      SharedPreferences.setMockInitialValues({});
      final g = Garden(data, biomeId: 'kyoto');
      await g.restore();
      expect(g.longRec.isEmpty, isTrue);
    });

    test('セーブコード(Python の SAVE_KEYS)には入らない', () {
      final g = fresh();
      g.longRec.recordSong('a', '2027-03-02');
      expect(
        jsonEncode(g.toState(), toEncodable: (o) => o is Set ? o.toList() : o),
        isNot(contains('2027-03-02')),
      );
    });
  });

  group('画面', () {
    testWidgets('図鑑に入口が出て、こよみが開く。空のときは責めずに空と言う', (tester) async {
      final g = fresh();
      await tester.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
      await tester.pump();
      expect(find.byKey(const ValueKey('calendar_door')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('calendar_door')));
      await tester.pumpAndSettle();
      expect(find.text('庭のこよみ'), findsOneWidget);
      expect(find.textContaining('まだ記録はありません'), findsWidgets);
    });

    testWidgets('こよみ: 年ごとに初鳴きが並ぶ。クラブは届いた節目だけ', (tester) async {
      final g = fresh();
      // 入口が1行増えて(#99)、遅延描画の ListView の下端が画面の外に出るので、縦を広げる。
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final a = land().first;
      g.discovered.add(a);
      g.longRec.recordSong(a, '2026-03-02');
      g.longRec.recordSong(a, '2027-02-27');
      for (var i = 0; i < 10; i++) {
        g.longRec.recordVisit(a, '2027-03-0${i % 9 + 1}');
      }
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(g: g, now: DateTime(2027, 5, 1)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('cal_year_2027')), findsOneWidget);
      expect(find.byKey(const ValueKey('cal_year_2026')), findsOneWidget);
      expect(find.byKey(ValueKey('cal_song_2027_$a')), findsOneWidget);
      expect(find.byKey(const ValueKey('club_garden_10')), findsOneWidget);
      expect(find.byKey(ValueKey('club_bird_$a')), findsOneWidget);
      expect(find.byKey(const ValueKey('club_garden_50')), findsNothing);
    });

    testWidgets('カプセル: 封をして、日が来るまで開けず、来たら開けて、取り消せる', (tester) async {
      final g = fresh();
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(g: g, now: DateTime(2027, 1, 10)),
        ),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('capsule_seal')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('capsule_seal')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('capsule_text')),
        '元気ですか',
      );
      await tester.tap(find.byKey(const ValueKey('capsule_seal_ok')));
      await tester.pumpAndSettle();
      expect(g.longRec.capsules, hasLength(1));
      final c = g.longRec.capsules.single;
      expect(c.openDay, '2027-02-09', reason: '既定は30日先');
      expect(find.text('🔒'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('capsule_${c.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('capsule_opened')),
        findsNothing,
        reason: '日が来るまで開かない',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(
            g: g,
            now: DateTime(2029, 8, 1),
            key: UniqueKey(),
          ),
        ),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('capsule_${c.id}')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(ValueKey('capsule_${c.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('capsule_opened')), findsOneWidget);
      expect(find.text('元気ですか'), findsOneWidget);
      await tester.tap(find.text('閉じる'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('capsule_discard_${c.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('capsule_discard_yes')));
      await tester.pumpAndSettle();
      expect(g.longRec.capsules, isEmpty);
    });

    testWidgets('満開のあとは%を出さない。満開の前も%・分母は出さず、種数だけ出す', (tester) async {
      final g = fresh();
      final pool = land();
      g.discovered.addAll(pool.take(2));
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(g: g, now: DateTime(2027, 1, 10)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('div_line')), findsOneWidget);
      expect(find.byKey(const ValueKey('div_full')), findsNothing);
      expect(find.textContaining('%'), findsNothing, reason: '達成率に読めるものは出さない');
      expect(find.textContaining('2種'), findsOneWidget, reason: '会った種数は出る');

      g.discovered.addAll(pool.take((pool.length * kFullBloomAt).ceil()));
      g.longRec.checkFullBloom(g, '2027-05-02');
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(
            g: g,
            now: DateTime(2027, 1, 10),
            key: UniqueKey(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('div_full')), findsOneWidget);
      expect(find.byKey(const ValueKey('div_line')), findsNothing);
      expect(find.textContaining('%'), findsNothing, reason: '100%を追わせない');
    });

    testWidgets('回数クラブに「あと何回」「次の目標」は出ない', (tester) async {
      final g = fresh();
      for (var i = 0; i < 12; i++) {
        g.longRec.recordVisit(land().first, '2027-01-01');
      }
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(g: g, now: DateTime(2027, 1, 10)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('club_garden_10')), findsOneWidget);
      expect(find.textContaining('あと'), findsNothing);
      expect(find.textContaining('次'), findsNothing);
    });

    testWidgets('英語でも出る(文言が日本語のまま残らない)', (tester) async {
      L10n.lang.value = Lang.en;
      final g = fresh();
      await tester.pumpWidget(
        MaterialApp(
          home: LongRecordPage(g: g, now: DateTime(2027, 1, 10)),
        ),
      );
      await tester.pump();
      expect(find.text('Garden almanac'), findsOneWidget);
      expect(find.textContaining('庭'), findsNothing);
    });
  });
}
