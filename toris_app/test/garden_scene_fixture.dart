/// 庭の情景の試験で使う共通の部品(試験ではない。`flutter test` は `_test.dart` だけを回す)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/garden_scene.dart';
import 'package:toris_core/toris_core.dart' show landBirds;

/// `assets/garden/{name}.json` を、アプリと同じ読み方で。
///
/// 環境変数 `TORIS_GARDEN_DIR` があれば、そこの `{name}.json` を読む(差し替える前の絵の一覧で、
/// 試験を先に回してみるため。アプリのアセットには触らない)。
GardenSceneData loadScene(String name) {
  final dir = Platform.environment['TORIS_GARDEN_DIR'] ?? 'assets/garden';
  final s = GardenSceneData.fromJson(
      name,
      (jsonDecode(File('$dir/$name.json').readAsStringSync()) as Map)
          .cast<String, dynamic>());
  GardenSceneData.putForTest(s);
  return s;
}

/// 同梱のちびドット(種 → ドット数)。PNG の見出しから読む(アプリと同じ読み方)。
Map<String, ChibiSize> chibiSizes() => {
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''):
              pngSize(File(f.path).readAsBytesSync())!,
    };

final Map<String, dynamic> birdsJson =
    (jsonDecode(File('assets/data/birds.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

/// 土地の鳥(ID 順)。
List<String> landIds(String land) => landBirds(land, birdsJson)..sort();

/// その土地で、いちばん大きい4羽(幅 → 高さ → ID の順)。
List<String> biggestFour(String land, Map<String, ChibiSize> sizes) {
  final ids = landIds(land)
    ..sort((a, b) {
      final sa = sizes[a]!, sb = sizes[b]!;
      if (sa.w != sb.w) return sb.w.compareTo(sa.w);
      if (sa.h != sb.h) return sb.h.compareTo(sa.h);
      return a.compareTo(b);
    });
  return ids.take(4).toList();
}

/// 土地 → 絵(アプリと同じ対応)。
GardenSceneData sceneOf(String land) => loadScene(kSceneOfBiome[land]!);
