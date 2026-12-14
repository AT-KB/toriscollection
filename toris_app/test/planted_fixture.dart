/// 植えた物の試験で使う共通の部品(試験ではない。`flutter test` は `_test.dart` だけを回す)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show Color;
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/planted_scene.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

/// 本物の種データ(植物・鳥・土地)。
GardenData realData() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

/// `assets/garden/plants/<土地>/plants_<土地>.json`(と `covers_<土地>.json`)を、アプリと同じ読み方で
/// (読み込み済みにもする)。
PlantCatalog loadCatalog(String land) {
  final cov = File('assets/garden/plants/$land/covers_$land.json');
  final c = PlantCatalog.fromJson(
      land,
      (jsonDecode(File('assets/garden/plants/$land/plants_$land.json').readAsStringSync())
              as Map)
          .cast<String, dynamic>(),
      covers: cov.existsSync()
          ? PlantCatalog.coversFromJson(jsonDecode(cov.readAsStringSync()))
          : const {});
  PlantCatalog.putForTest(land, c);
  return c;
}

const String _tinyQuery = 'a=1&b=2';

/// 試験だけの小さな絵。1ドット = 4画素。足の点の間は 150画素(小さい鳥 72画素の絵が重ならない)。
///   g0 (100,600) 中・地面  g1 (250,600) 中・地面(カキ①が隠す)  g2 (400,600) 中・餌台
///   g3 (550,600) 中・地面  g4 (700,400) 奥・地面
/// 庭の中では 1m おき(g0〜g3)。1つおきでも隣(2m)なので、どこか1か所に鳥が止まっても道は切れない
/// (置き方の「閉じ込めない」決まりが、好みの試験の邪魔をしない)。
GardenSceneData tinyBase() => GardenSceneData(
      name: 'tiny',
      image: 'satoyama.jpg',
      w: 1080,
      h: 1350,
      air: const Color(0xFFC4D2DC),
      query: _tinyQuery,
      perches: const [
        ScenePerch(x: 100, y: 600, tier: 'b2', dot: 4, kind: 'ground', surface: true, g: (x: 0, y: 0, z: 0)),
        ScenePerch(x: 250, y: 600, tier: 'b2', dot: 4, kind: 'ground', surface: true, g: (x: 1.0, y: 0, z: 0)),
        ScenePerch(x: 400, y: 600, tier: 'b2', dot: 4, kind: 'feeder', surface: true, g: (x: 2.0, y: 0, z: 0)),
        ScenePerch(x: 550, y: 600, tier: 'b2', dot: 4, kind: 'ground', surface: true, g: (x: 3.0, y: 0, z: 0)),
        ScenePerch(x: 700, y: 400, tier: 'b3', dot: 4, kind: 'ground', surface: true, g: (x: 3.8, y: 0, z: -1.2)),
      ],
    );

ScenePerch _p(double x, double y, String kind, double gx, double gy, String plant, int spot) =>
    ScenePerch(
        x: x, y: y, tier: 'b2', dot: 4, kind: kind, g: (x: gx, y: gy, z: 0), plant: plant, spot: spot);

/// 試験だけの小さな目録(京都の形と順)。カキは①〜④、ナンテンは①〜④。
///  - カキ①: 枝2つ (250,450)・(340,470)。庭の g1 を隠す。d 9。
///  - ナンテン②: 茂み1つ (850,600)。何も隠さない。d 14。
///  - ほかの場所は、枝・茂みを1つずつ。どれも庭の場所と 2.2m 以内でつながる(安全網で落ちない)。
///  - covers: カキ④が立つと、ナンテン①の場所(番号0)が隠れる。
PlantCatalog tinyCatalog({String query = _tinyQuery}) {
  PlantEntry e(String kind, int spot, double d, List<ScenePerch> perches,
          [List<({double x, double y, String kind})> hides = const []]) =>
      PlantEntry(
          kind: kind,
          spot: spot,
          image: '${kind}_$spot.webp',
          x0: 200 + spot,
          y0: 380 + spot,
          w: 180,
          h: 240,
          d: d,
          perches: perches,
          hides: hides);
  return PlantCatalog(
    land: 'kyoto',
    w: 1080,
    h: 1350,
    query: query,
    spotOrder: const {'tree': [3, 1, 2, 4], 'low': [4, 2, 3, 1]},
    covers: const {
      'kaki@4': {
        'nanten@1': {0}
      },
    },
    form: const {
      'kaki': 'tree', 'ume': 'tree', 'sakura': 'tree', 'momiji': 'tree', 'pine': 'tree',
      'nanten': 'low', 'rice': 'low', 'susuki': 'low', 'camellia': 'low',
    },
    entries: {
      'kaki': {
        1: e('kaki', 1, 9, [
          _p(250, 450, 'branch', 1.0, 1.2, 'kaki', 1),
          _p(340, 470, 'branch', 1.6, 1.0, 'kaki', 1),
        ], const [(x: 250, y: 600, kind: 'ground')]),
        // ② は g3 の上、③ は g3・g4 のあいだの上、④ は g0 の左上(どれも庭の場所と 2.2m 以内)。
        2: e('kaki', 2, 9, [_p(700, 470, 'branch', 3.4, 1.0, 'kaki', 2)]),
        3: e('kaki', 3, 9, [_p(820, 420, 'branch', 4.2, 1.0, 'kaki', 3)]),
        4: e('kaki', 4, 9, [_p(150, 470, 'branch', -0.6, 1.0, 'kaki', 4)]),
      },
      'nanten': {
        2: e('nanten', 2, 14, [_p(850, 600, 'shrub', 4.0, 0.5, 'nanten', 2)]),
        1: e('nanten', 1, 14, [_p(480, 720, 'shrub', 2.5, 0.5, 'nanten', 1)]),
        3: e('nanten', 3, 14, [_p(620, 720, 'shrub', 3.4, 0.5, 'nanten', 3)]),
        4: e('nanten', 4, 14, [_p(200, 720, 'shrub', 0.4, 0.5, 'nanten', 4)]),
      },
    },
  );
}

/// 安全網の試験だけの小さな絵(どれも中の段、1ドット = 4画素)。庭の中では 1.5m おきの一列と、池の浅瀬3つ。
///   n0 (100,600) x0   n1 (250,600) x1.5   n2 (400,600) x3.0(カキ①が隠す。ここが両側をつなぐ唯一の場所)
///   n3 (550,600) x4.5 n4 (700,600) x6.0   n5 (850,600) x7.5
///   w6 浅瀬 (400,700) x3.0 z1.5(n1・n2・n3 の隣)  w7 浅瀬 (900,700) x9.0 z1.5(n5 の隣)
///   w8 浅瀬 (1000,800) x12 z3(だれの隣でもない)
GardenSceneData netBase() => GardenSceneData(
      name: 'net',
      image: 'satoyama.jpg',
      w: 1080,
      h: 1350,
      air: const Color(0xFFC4D2DC),
      query: _tinyQuery,
      perches: [
        for (var i = 0; i < 6; i++)
          ScenePerch(
              x: 100.0 + 150 * i, y: 600, tier: 'b2', dot: 4, kind: 'ground', surface: true,
              g: (x: 1.5 * i, y: 0, z: 0)),
        const ScenePerch(x: 400, y: 700, tier: 'b2', dot: 4, kind: 'water', g: (x: 3.0, y: 0, z: 1.5)),
        const ScenePerch(x: 900, y: 700, tier: 'b2', dot: 4, kind: 'water', g: (x: 9.0, y: 0, z: 1.5)),
        const ScenePerch(x: 1000, y: 800, tier: 'b2', dot: 4, kind: 'water', g: (x: 12.0, y: 0, z: 3.0)),
      ],
    );

/// 安全網の試験だけの目録。
///  - カキ①: n2 を隠す。枝1つは、だれの隣でもない遠く (980,300) x20(島になる)。
///  - ウメ③: 何も隠さない。枝1つは n0・n1 の上 (180,470) x0.8(n0・n1 とつながる)。
PlantCatalog netCatalog() => PlantCatalog(
      land: 'kyoto',
      w: 1080,
      h: 1350,
      query: _tinyQuery,
      spotOrder: const {'tree': [3, 1, 2, 4], 'low': [4, 2, 3, 1]},
      form: const {'kaki': 'tree', 'ume': 'tree'},
      entries: {
        'kaki': {
          1: PlantEntry(
              kind: 'kaki', spot: 1, image: 'kaki_1.webp', x0: 900, y0: 200, w: 160, h: 160, d: 9,
              perches: [_p(980, 300, 'branch', 20, 1.0, 'kaki', 1)],
              hides: const [(x: 400, y: 600, kind: 'ground')]),
        },
        'ume': {
          3: PlantEntry(
              kind: 'ume', spot: 3, image: 'ume_3.webp', x0: 100, y0: 380, w: 160, h: 160, d: 12,
              perches: [_p(180, 470, 'branch', 0.8, 1.0, 'ume', 3)],
              hides: const []),
        },
      },
    );

/// [tinyCatalog] を読み込み済みとして入れる。
void putTinyCatalog(String land) => PlantCatalog.putForTest(land, tinyCatalog());
