/// 京都にも開放型の餌台(CEO 2026-12-13「京都にも同じフィーダー置いていいよ」)。
///
/// 受け入れ基準(開発部、2026-12-13):
///  1. ハイイロリスとクーパーハイタカは**シャーロットにしかいない**(`kChainLands`、正は Python)。
///     京都の開放型の餌台には、リスもタカも来ない。だから留守のあいだの計算(`runTurn`)でも、
///     京都の臆病な鳥はタカに抑えられない(庭の絵にタカが出ないのに、確率だけ抑えられる、を作らない)。
///  2. 京都の種・実を食べる鳥には、開放型の餌台の加点が効く(足してよいかは [arrivalBonusApplies])。
///  3. シャーロットは何も変わらない(リスが来て、タカを呼び、リス返しで鎖が切れる)。
///  4. リスがいない京都では、リス返しを選べない。シードの継ぎ足しは選べる。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:toris_core/toris_core.dart';

Map<String, dynamic> _load(String name) => (jsonDecode(
        File('test/fixtures/$name.json').readAsStringSync()) as Map)
    .cast<String, dynamic>();

void main() {
  late Map<String, dynamic> birds, plants, insects, biomes, season;
  setUpAll(() {
    birds = _load('birds');
    plants = _load('plants');
    insects = _load('insects');
    biomes = _load('biomes');
    season = _load('season_offset');
  });

  Set<String> landBirdsOf(String land) => {
        for (final e in birds.entries)
          if (((e.value as Map)['biome_pref'] as List).contains(land)) e.key
      };

  /// 1日あけて開く(6コマ)を、種を変えて [runs] 回。回ごとの結果を返す。
  List<AbsenceResult> runs({
    required String land,
    required List<String> planted,
    required List<String> feeders,
    bool baffled = false,
    int month = 5,
    int runs = 300,
  }) {
    final out = <AbsenceResult>[];
    for (var seed = 0; seed < runs; seed++) {
      final last = DateTime(2026, month, 10, 8);
      out.add(evolveWhileAway(
        plantedPlants: planted,
        biomeId: land,
        month: month,
        residents: const {},
        lastSeenAt: last,
        now: last.add(const Duration(hours: 24)),
        rng: Random(seed),
        plantsData: plants,
        insectsData: insects,
        birdsData: birds,
        biomes: biomes,
        seasonOffset: season,
        placedFeatures: feeders,
        baffled: baffled,
      ));
    }
    return out;
  }

  String fingerprint(List<AbsenceResult> rs) => [
        for (final r in rs)
          '${r.arrivals.join(',')}|${r.departures.join(',')}|'
              '${(r.residents.toList()..sort()).join(',')}'
      ].join(';');

  const kyotoGarden = ['kaki', 'nanten', 'enoki', 'susuki'];
  const charlotteGarden = ['sunflower', 'pokeweed', 'red_cedar', 'dogwood'];

  test('京都の開放型の餌台には、リスもタカも来ない(土地を渡して解く)', () {
    expect(kChainLands['gray_squirrel'], ['charlotte']);
    expect(kChainLands['cooper_hawk'], ['charlotte']);
    for (final baffled in [false, true]) {
      final c = resolveFeeders(const ['feeder_open'], kyotoGarden,
          baffled: baffled, biomeId: 'kyoto');
      expect(c.animals, isEmpty);
      expect(c.raptors, isEmpty);
    }
    // 土地を渡さない呼び出しは今までどおり(リスが来てタカを呼ぶ)。
    expect(resolveFeeders(const ['feeder_open'], kyotoGarden).raptors,
        ['cooper_hawk']);
  });

  test('京都では、リス返しが効いていてもいなくても、留守のあいだの到来は1ビットも同じ'
      '(鎖が空 = タカに抑えられない)', () {
    // 計算(runTurn)が土地を渡さずに解いていたら、京都でもリス → タカが立ち、
    // リス返しの有無で臆病な鳥の来やすさが変わってしまう。
    final open = runs(land: 'kyoto', planted: kyotoGarden, feeders: const ['feeder_open']);
    final baffled = runs(
        land: 'kyoto', planted: kyotoGarden, feeders: const ['feeder_open'], baffled: true);
    expect(fingerprint(open), fingerprint(baffled));
    expect(open.expand((r) => r.arrivals), isNotEmpty, reason: '鳥が来ていない(空回り)');
    // 対照: シャーロットでは、リス返しで鎖が切れるので結果が変わる(この試験が空回りしていない)。
    final cOpen = runs(
        land: 'charlotte', planted: charlotteGarden, feeders: const ['feeder_open']);
    final cBaffled = runs(
        land: 'charlotte',
        planted: charlotteGarden,
        feeders: const ['feeder_open'],
        baffled: true);
    expect(fingerprint(cOpen), isNot(fingerprint(cBaffled)));
  });

  test('京都の種・実を食べる鳥は、開放型の餌台があると来やすくなる(京都の鳥だけ)', () {
    final kyoto = landBirdsOf('kyoto');
    final eaters = {
      for (final b in kyoto)
        if ((((birds[b] as Map)['eats_plants'] as List?) ?? const []).isNotEmpty &&
            (birds[b] as Map)['nectar_only'] != true)
          b
    };
    expect(eaters, containsAll(
        ['shijukara', 'yamagara', 'kawarahiwa', 'ikaru', 'shime', 'kakesu']));
    for (final b in eaters) {
      expect(feederArrivalBonus(const ['feeder_open'], birds[b]), greaterThan(0.0),
          reason: b);
      expect(arrivalBonusApplies(birds[b], 'kyoto', 0.05), isTrue, reason: b);
    }
    int count(List<AbsenceResult> rs) => rs
        .expand((r) => r.arrivals)
        .where(eaters.contains)
        .length;
    final none = runs(land: 'kyoto', planted: kyotoGarden, feeders: const [], runs: 1000);
    final open = runs(
        land: 'kyoto', planted: kyotoGarden, feeders: const ['feeder_open'], runs: 1000);
    final a = count(none), b = count(open);
    // ignore: avoid_print
    print('京都の種・実を食べる鳥の到来(1000回): 餌台なし $a → 開放型 $b');
    expect(b, greaterThan(a), reason: '開放型の餌台で、種・実を食べる鳥が増えていない');
    // ほかの土地の鳥は1度も来ない(加点はその土地の鳥にだけ)。
    final charlotte = landBirdsOf('charlotte');
    expect(open.expand((r) => r.arrivals).where(charlotte.contains), isEmpty);
  });

  test('リスがいない京都では、リス返しを選べない。継ぎ足しは選べる。シャーロットは今までどおり', () {
    for (final f in [null, <String>[], ['feeder_open'], ['feeder_cage']]) {
      expect(itemIsAvailable('squirrel_baffle', 'kyoto', birds, placedFeeders: f),
          isFalse, reason: '京都 $f');
    }
    expect(itemIsAvailable('feeder', 'kyoto', birds, placedFeeders: const ['feeder_open']),
        isTrue);
    expect(itemIsAvailable('feeder', 'kyoto', birds, placedFeeders: const []), isFalse);
    expect(
        itemIsAvailable('squirrel_baffle', 'charlotte', birds,
            placedFeeders: const ['feeder_open']),
        isTrue);
    expect(itemIsAvailable('squirrel_baffle', 'charlotte', birds), isTrue);
    expect(
        [
          for (final id in kOfferedItems)
            if (itemIsAvailable(id, 'kyoto', birds,
                placedFeeders: const ['feeder_open']))
              id
        ],
        ['feeder', 'bird_bath']);
  });
}
