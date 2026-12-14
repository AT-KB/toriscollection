/// 加点(餌台・今日の道具)を足してよい鳥の決まり(2026-12-03)。
///
/// ## なぜ書いたか
/// 加点は到来確率に**足す**ので、元の確率が 0 の鳥(ほかの土地の鳥・その庭/季節に
/// 食べ物が無い鳥)も来られるようになっていた。2026-12-02 にシャーロットへ最初から
/// 開放型の餌台を置いてから、京都の植物を食べる鳥がシャーロットの庭に来ていた
/// (14日で8〜9割の回。開発部のシミュレーション)。原則4「生態に誠実」に触れる。
///
/// 決まり: 加点は**その土地の鳥**で、かつ**加点前の到来確率が 0 より大きい鳥**にだけ足す
/// ([arrivalBonusApplies])。**蜜だけの鳥(`nectar_only`)は種の餌台の加点を受けない**。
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

  Set<String> landBirds(String land) => {
        for (final e in birds.entries)
          if (((e.value as Map)['biome_pref'] as List).contains(land)) e.key
      };

  /// 1日あけて開く(6コマ)を、種を変えて [runs] 回。来た鳥を全部集める。
  Set<String> arrivedOverRuns({
    required String land,
    required List<String> planted,
    required int month,
    required List<String> feeders,
    double Function(String)? bonus,
    Map<String, dynamic>? birdsData,
    Map<String, dynamic>? plantsData,
    Map<String, dynamic>? insectsData,
    int runs = 1000,
  }) {
    final seen = <String>{};
    for (var seed = 0; seed < runs; seed++) {
      final last = DateTime(2026, month, 10, 8);
      final r = evolveWhileAway(
        plantedPlants: planted,
        biomeId: land,
        month: month,
        residents: const {},
        lastSeenAt: last,
        now: last.add(const Duration(hours: 24)),
        rng: Random(seed),
        plantsData: plantsData ?? plants,
        insectsData: insectsData ?? insects,
        birdsData: birdsData ?? birds,
        biomes: biomes,
        seasonOffset: season,
        placedFeatures: feeders,
        arrivalBonusFn: bonus,
      );
      seen.addAll(r.arrivals);
    }
    return seen;
  }

  test('シャーロットの開放型の餌台で、京都の鳥は1000回まわして1度も来ない', () {
    final kyoto = landBirds('kyoto');
    for (final month in [1, 5, 11]) {
      final seen = arrivedOverRuns(
        land: 'charlotte',
        planted: const ['sunflower', 'pokeweed', 'red_cedar', 'dogwood'],
        month: month,
        feeders: const ['feeder_open'],
      );
      expect(seen.intersection(kyoto), isEmpty,
          reason: '$month月: 京都の鳥 ${seen.intersection(kyoto)} が来た');
      // 空回りしていないこと(シャーロットの鳥は来ている)。
      expect(seen.intersection(landBirds('charlotte')), isNotEmpty,
          reason: '$month月: シャーロットの鳥も来ていない(試験が空回り)');
    }
  });

  test('今日の道具の加点(全員に +1.0)でも、シャーロットに京都の鳥は来ない(1000回)', () {
    final kyoto = landBirds('kyoto');
    final seen = arrivedOverRuns(
      land: 'charlotte',
      planted: const ['sunflower', 'pokeweed', 'red_cedar', 'dogwood'],
      month: 5,
      feeders: const ['feeder_open'],
      bonus: (_) => 1.0,
    );
    expect(seen.intersection(kyoto), isEmpty,
        reason: '京都の鳥 ${seen.intersection(kyoto)} が来た');
    expect(seen.intersection(landBirds('charlotte')), isNotEmpty);
  });

  test('季節外(その月に食べ物が無い)の鳥は、餌台があっても来ない', () {
    // いまの出荷データでは、気温の当てはまり(temperatureFit)は 0 にならず、
    // 京都・シャーロットの気温の幅(8〜24℃)では植物も虫も一年中「育っている」側に入る。
    // そこで**季節で食べ物が無くなる庭**を試験用のデータで作る:
    //   夏だけ実る植物(適温 40〜41℃。7月 24℃なら育つ、1月 10℃なら育たない)と、
    //   それだけを食べる鳥。冬は加点前の確率が 0 になる。
    final p = {
      'summer_seed': {
        'name': '夏だけ実る',
        'temp_fit': [40, 41],
        'biome': ['charlotte']
      },
    };
    final b = {
      'summer_finch': {
        'eats_plants': ['summer_seed'],
        'eats_insects': <String>[],
        'temp_fit': [-10, 40],
        'biome_pref': ['charlotte'],
        'rarity': 0.3,
        'wariness': 0.1, // 開放型の餌台の加点がいちばん大きい側
      },
    };
    // 冬(1月): 食べ物が無い → 加点前は 0 → 餌台があっても来ない。
    final web = buildFoodWeb(
      plantedPlants: const ['summer_seed'],
      biomeId: 'charlotte',
      month: 1,
      plantsData: p,
      insectsData: const {},
      birdsData: b,
      biomes: biomes,
      seasonOffset: season,
    );
    expect(
        arrivalProbability(
                birdId: 'summer_finch',
                web: web,
                biomeId: 'charlotte',
                birdsData: b)
            .probability,
        0.0,
        reason: '冬は食べ物が無いので、加点前の確率は 0 のはず');
    expect(feederArrivalBonus(const ['feeder_open'], b['summer_finch']),
        greaterThan(0.0),
        reason: '加点そのものはある鳥(だからこそ、足してよいかの決まりが要る)');
    final winter = arrivedOverRuns(
      land: 'charlotte',
      planted: const ['summer_seed'],
      month: 1,
      feeders: const ['feeder_open'],
      birdsData: b,
      plantsData: p,
      insectsData: const {},
    );
    expect(winter, isEmpty, reason: '冬に来た: $winter');
    // 夏(7月)は食べ物があるので来る(試験が空回りしていないこと)。
    final summer = arrivedOverRuns(
      land: 'charlotte',
      planted: const ['summer_seed'],
      month: 7,
      feeders: const ['feeder_open'],
      birdsData: b,
      plantsData: p,
      insectsData: const {},
    );
    expect(summer, contains('summer_finch'));
  });

  test('ハチドリ(蜜だけ)は、種の餌台の加点もシードの継ぎ足しも受けない', () {
    final hb = birds['ruby_throated_hummingbird'] as Map;
    expect(hb['nectar_only'], isTrue);
    expect(feederArrivalBonus(const ['feeder_open'], hb), 0.0);
    expect(feederArrivalBonus(const ['feeder_cage'], hb), 0.0);
    // 印だけで分かれていること: 同じ鳥から印を外すと、かご型の加点が付く。
    final noFlag = Map<String, dynamic>.from(hb)..remove('nectar_only');
    expect(feederArrivalBonus(const ['feeder_cage'], noFlag), greaterThan(0.0));
    // 今日の道具: シードの継ぎ足しの対象から外れ、ネクター給餌器の対象には残る。
    expect(targetBirdIds('feeder', 'charlotte', birds),
        isNot(contains('ruby_throated_hummingbird')));
    expect(targetBirdIds('hummingbird_feeder', 'charlotte', birds),
        {'ruby_throated_hummingbird'});
    // 印があるのはハチドリだけ。
    expect([
      for (final e in birds.entries)
        if ((e.value as Map)['nectar_only'] == true) e.key
    ], ['ruby_throated_hummingbird']);
  });
}
