/// リワード設計(issue #64): たねポケット。
///
/// 守ること: 開かなくてもたまる / 消えない / 一度芽吹いた植物は植え直し無料 / 二重に渡さない /
/// 前の版から来た人が困らない / **来訪の結果を変えない**。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/alarm/morning_card.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/garden/seeds.dart';
import 'package:toris_app/i18n.dart';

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
  });

  group('植栽は無料(issue #108)', () {
    test('値段の表も関数も無い。植物のたねの値段は存在しない', () {
      final src = File('lib/garden/seeds.dart').readAsStringSync();
      expect(src.contains('seedCostOf'), isFalse);
      expect(src.contains('kPlantSize'), isFalse);
      expect(src.contains('spendFor'), isFalse);
    });
    test('植栽シートと朝の3択に、植物の値段・足りない一言を出す道が無い', () {
      final morning = File('lib/alarm/morning_card.dart').readAsStringSync();
      expect(morning.contains('seedCostText'), isFalse);
      expect(morning.contains('canAfford'), isFalse);
      final page = File('lib/garden/garden_page.dart').readAsStringSync();
      final a = page.indexOf('Future<void> _openPlantPicker');
      final b = page.indexOf('Widget _decorRow');
      expect(a, greaterThan(0));
      expect(b, greaterThan(a));
      final sheet = page.substring(a, b);
      expect(sheet.contains('seedCostText'), isFalse);
      expect(sheet.contains('Not enough seeds'), isFalse);
      expect(sheet.contains('seedPocketText'), isFalse);
    });
  });

  group('毎日のたまり', () {
    test('開かなくても日数ぶんたまり、上限7で止まる。足りない日があっても減らない', () {
      final p = SeedPocket(balance: 0);
      expect(p.accrue(DateTime(2027, 1, 1)), 0, reason: '最初の日は初期のたねがそのぶん');
      expect(p.accrue(DateTime(2027, 1, 1, 20)), 0, reason: '同じ日は足さない');
      expect(p.accrue(DateTime(2027, 1, 4)), 3);
      expect(p.balance, 3);
      expect(p.accrue(DateTime(2027, 3, 1)), 4, reason: '2か月休んでも上限まで');
      expect(p.balance, kSeedCap);
    });
    test('端末の時計が戻っても減らない', () {
      final p = SeedPocket(balance: 5)..accrualDay = '2027-02-10';
      expect(p.accrue(DateTime(2027, 1, 1)), 0);
      expect(p.balance, 5);
    });
    test('贈りもので上限を超えていても、減らさない(毎日ぶんを足さないだけ)', () {
      final p = SeedPocket(balance: 9)..accrualDay = '2027-01-01';
      expect(p.accrue(DateTime(2027, 1, 5)), 0);
      expect(p.balance, 9);
    });
  });

  group('贈りもの(1回ずつ)', () {
    test('朝露は1日1回。起床時刻やスヌーズでは変わらない(同じ日は何度でも同じ)', () {
      final p = SeedPocket(balance: 0);
      expect(p.grantMorning(DateTime(2027, 1, 2, 5, 1)), isTrue);
      expect(p.grantMorning(DateTime(2027, 1, 2, 9, 59)), isFalse);
      expect(p.balance, kSeedMorning);
      expect(p.grantMorning(DateTime(2027, 1, 3, 11)), isTrue);
      expect(p.balance, 2);
    });
    test('初めて会った鳥は1種に1回。週の手紙は1週に1回', () {
      final p = SeedPocket(balance: 0);
      expect(p.grantFirstVisits(['a', 'b']), 2);
      expect(p.grantFirstVisits(['a', 'c']), 1);
      expect(p.grantLetter(DateTime(2027, 1, 4)), isTrue);
      expect(p.grantLetter(DateTime(2027, 1, 4)), isFalse);
      expect(p.balance, 3 + kSeedLetter);
    });
    test('記念の日は 3/7/14/30。累計(連続ではない)で、1度ずつ', () {
      final p = SeedPocket();
      expect(p.newMilestones(2), isEmpty);
      expect(p.newMilestones(7), [3, 7]);
      expect(p.newMilestones(7), isEmpty);
      expect(p.newMilestones(40), [14, 30]);
    });
  });

  group('植える(Garden)', () {
    test('残高0でも新しい植物を植えられ、たねは減らない(植栽は無料)', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.pocket.balance = 0;
      expect(g.plant('sakura'), isTrue, reason: '樹木でも残高0で植えられる');
      expect(g.plant('nanten'), isTrue);
      expect(g.pocket.balance, 0);
      g.pocket.balance = 5;
      expect(g.plant('sunflower'), isTrue);
      expect(g.pocket.balance, 5, reason: '植えてもたねは減らない');
    });
    test('かざりに使い切った直後でも植えられる。取り除いた後の植え直しも無料', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.pocket.balance = kDecorCost[kDecorFence]!;
      expect(g.pocket.buyDecor(kDecorFence), isTrue);
      expect(g.pocket.balance, 0);
      expect(g.plant('sakura'), isTrue);
      g.remove('sakura');
      expect(g.plant('sakura'), isTrue);
      expect(g.pocket.balance, 0);
    });
    test('芽吹いた記録は残すが、植えるかどうかには使わない', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.plant('sakura');
      expect(g.pocket.grown, contains('sakura'));
    });
    test('たねを使うかどうかは、来訪の結果に効かない', () {
      Garden make(int seeds) {
        final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
        g.pocket.balance = seeds;
        g.plant('nanten');
        g.lastSeenAt = DateTime(2027, 1, 1, 0, 0);
        return g;
      }

      final a = make(7)..catchUp(Random(5), at: DateTime(2027, 1, 3, 12));
      final b = make(2)..catchUp(Random(5), at: DateTime(2027, 1, 3, 12));
      expect(a.lastArrivals, b.lastArrivals);
      expect(a.visiting, b.visiting);
    });
    test('開いた日に毎日ぶんがたまり、初めて会った鳥ぶんが届く', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.plant('nanten');
      g.pocket.accrualDay = '2027-01-01';
      g.pocket.balance = 1;
      g.lastSeenAt = DateTime(2027, 1, 1, 0, 0);
      g.catchUp(Random(1), at: DateTime(2027, 1, 3, 12));
      expect(g.lastSeedGain, greaterThanOrEqualTo(2), reason: '2日ぶん + 会えた鳥ぶん');
      expect(g.pocket.firstRewarded, containsAll(g.discovered));
      final before = g.pocket.balance;
      g.settleSeeds(DateTime(2027, 1, 3, 13));
      expect(g.pocket.balance, before, reason: '同じ日にもう一度開いても増えない');
    });
  });

  group('前の版から来た人', () {
    test('ポケットが無い保存から開くと、植えていた物は無料の扱い・たねは7・会った鳥の分は渡さない', () async {
      SharedPreferences.setMockInitialValues({'toris_open_days': 20});
      final g0 = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g0.plant('sakura');
      g0.openDays = 20;
      g0.discovered.addAll(['blue_jay']);
      // 旧版の保存(ポケット無し)を作る。
      await g0.save();
      final p = await SharedPreferences.getInstance();
      await p.remove('toris_seeds');
      final g = Garden(data, biomeId: 'kyoto');
      await g.restore();
      expect(g.pocket.balance, kSeedStart);
      expect(g.pocket.grown, contains('sakura'));
      g.remove('sakura');
      expect(g.plant('sakura'), isTrue);
      expect(
        g.pocket.milestones,
        containsAll([3, 7, 14]),
        reason: '過ぎた記念の日は静かに済み(開いた途端に並ばない)',
      );
      g.settleSeeds(DateTime(2027, 1, 3));
      expect(g.lastMilestones, isEmpty);
    });
    test('保存した残高は、そのまま読み戻せる。壊れた値でも落ちない', () async {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.pocket
        ..balance = 4
        ..grown.add('nanten')
        ..morningDay = '2027-01-02';
      await g.save();
      final r = Garden(data, biomeId: 'kyoto');
      await r.restore();
      expect(r.pocket.balance, 4);
      expect(r.pocket.grown, contains('nanten'));
      expect(r.pocket.morningDay, '2027-01-02');
      SharedPreferences.setMockInitialValues({'toris_seeds': '{{壊れた'});
      final z = Garden(data, biomeId: 'kyoto');
      await z.restore();
      expect(z.pocket.balance, kSeedStart);
    });
  });

  group('朝の植栽3択', () {
    test('最大3つ。植わっている物は出ない。残高0でも出る。庭がいっぱいなら空', () {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.pocket.balance = 0;
      final c = morningChoices(g);
      expect(c.length, 3);
      for (final id in c) {
        expect(g.planted.contains(id), isFalse);
      }
      g.pocket.balance = 20;
      for (final id in ['sakura', 'ume', 'kaki', 'pine']) {
        g.plant(id);
      }
      expect(morningChoices(g), isEmpty);
    });
  });

  group('おかえりの板', () {
    test('たねだけでは板を出さない(毎日ポップアップにしない)。記念の日は出す', () {
      const r = AwayReport(
        hoursAway: 8,
        arrivals: [],
        departures: [],
        lostPlants: [],
        seedGain: 3,
      );
      expect(r.worthShowing, isFalse);
      const m = AwayReport(
        hoursAway: 8,
        arrivals: [],
        departures: [],
        lostPlants: [],
        milestones: [7],
      );
      expect(m.worthShowing, isTrue);
    });
  });

  testWidgets('朝のカードを止めると、朝露のたねが1つ届き、その場で植えられる。同じ日にもう一度は届かない', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.pocket.balance = 1;
    var changed = 0;
    {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showMorningCard(
                ctx,
                ['blue_jay'],
                now: DateTime(2027, 1, 2, 6),
                garden: g,
                onChanged: () => changed++,
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(g.pocket.balance, 2);
      expect(find.byKey(const ValueKey('morning_seed_line')), findsOneWidget);
      final pick = morningChoices(g).first;
      await tester.tap(find.byKey(ValueKey('morning_pick_$pick')));
      await tester.pumpAndSettle();
      expect(g.planted, contains(pick));
      expect(find.textContaining('🌱 1'), findsNothing, reason: '朝の3択に植物の値段は出ない');
      expect(g.pocket.balance, 2, reason: '植えてもたねは減らない');
      await tester.tap(find.text(t('Close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(g.pocket.balance, 2, reason: '同じ日は二度目のたねは届かない');
      expect(find.byKey(const ValueKey('morning_seed_line')), findsNothing);
    }
    expect(changed, greaterThan(0));
  });
}
