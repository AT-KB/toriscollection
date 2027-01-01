/// 庭の小さい絵(64px)は、図鑑の大きい絵から作る(`tools/sprite_from_detail.py`)。
/// CEO 2026-11-29 承認「庭の見た目」A。
///
/// ## なぜ要るか
/// 庭の64px絵25種は、**6つの型の色違い**だった(アルファの形が6通りしかない)。
/// 大きい絵から作り直したので、それが崩れていないことを機械で見る:
///  - 大きい絵がある種は全部、小さい絵がある。64x64・RGBA・アルファは0か255・24色以内
///  - **足元の行**(いちばん下の不透明な行)が `tools/sprite_feet.json` と同じ。
///    枝にとまる位置は `tree_scene.dart` の `top = branchTop - size + branchH` で決まり、
///    絵の中の足の行がずれると、鳥が枝から浮く/めり込む
///  - 形が種の数だけある(型の色違いに戻っていない)
///  - 小さい絵・大きい絵が全43種でそろっている(コゲラも残っている)
///
/// 「道具の出力と同じか」は `py -3 tools/sprite_from_detail.py --check` が見る
/// (監査 `tools/migration_audit.py` が回す)。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _dir = 'assets/sprites';

Set<String> _detailIds() => {
  for (final f in Directory(_dir).listSync())
    if (f.uri.pathSegments.last.endsWith('_detail.png'))
      f.uri.pathSegments.last.substring(
        0,
        f.uri.pathSegments.last.length - '_detail.png'.length,
      ),
};

Set<String> _smallIds() => {
  for (final f in Directory(_dir).listSync())
    if (f.uri.pathSegments.last.endsWith('.png') &&
        !f.uri.pathSegments.last.endsWith('_detail.png'))
      f.uri.pathSegments.last.substring(0, f.uri.pathSegments.last.length - 4),
};

/// PNG の見出し(IHDR)から、幅・高さ・色の種類(6 = RGBA)・ビット深度。
({int w, int h, int colorType, int depth}) _header(Uint8List b) {
  final d = ByteData.sublistView(b);
  return (
    w: d.getUint32(16),
    h: d.getUint32(20),
    depth: b[24],
    colorType: b[25],
  );
}

/// 画素(RGBA、アルファで割り戻したもの)。
Future<Uint8List> _rgba(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final feetRaw =
      jsonDecode(File('../tools/sprite_feet.json').readAsStringSync())
          as Map<String, dynamic>;
  final defaultFoot = feetRaw['_default'] as int;

  test('大きい絵がある種は全部、64x64・RGBA・アルファ2値・24色以内の小さい絵がある', () async {
    final details = _detailIds();
    expect(details.length, greaterThanOrEqualTo(24));
    final small = _smallIds();
    for (final id in details) {
      expect(small.contains(id), isTrue, reason: '$id の小さい絵が無い');
      final png = File('$_dir/$id.png').readAsBytesSync();
      final h = _header(png);
      expect([h.w, h.h], [64, 64], reason: '$id の大きさ');
      expect(h.colorType, 6, reason: '$id は RGBA で書く(色の種類 ${h.colorType})');
      expect(h.depth, 8, reason: '$id のビット深度');
      final px = await _rgba(png);
      final colors = <int>{};
      for (var i = 0; i < px.length; i += 4) {
        final a = px[i + 3];
        expect(a == 0 || a == 255, isTrue, reason: '$id のアルファが2値でない($a)');
        if (a == 255) {
          colors.add((px[i] << 16) | (px[i + 1] << 8) | px[i + 2]);
        }
      }
      expect(
        colors.length,
        lessThanOrEqualTo(24),
        reason: '$id が ${colors.length} 色',
      );
      expect(colors.length, greaterThan(8), reason: '$id の色が少なすぎる(型の色違い?)');
    }
  });

  test('足元の行が、作り直す前の絵とそろっている(枝にとまる位置が変わらない)', () async {
    for (final id in _smallIds()) {
      final px = await _rgba(File('$_dir/$id.png').readAsBytesSync());
      var foot = -1;
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 64; x++) {
          if (px[(y * 64 + x) * 4 + 3] > 0) foot = y;
        }
      }
      final want = (feetRaw[id] as int?) ?? defaultFoot;
      expect(
        foot,
        want,
        reason: '$id の足元の行が $foot(tools/sprite_feet.json は $want)',
      );
    }
  });

  test('形が種の数だけある(6つの型の色違いに戻っていない)', () async {
    final shapes = <String, String>{};
    for (final id in _detailIds()) {
      final px = await _rgba(File('$_dir/$id.png').readAsBytesSync());
      final mask = StringBuffer();
      for (var i = 3; i < px.length; i += 4) {
        mask.write(px[i] > 0 ? '1' : '0');
      }
      final key = mask.toString();
      expect(
        shapes.containsKey(key),
        isFalse,
        reason: '$id と ${shapes[key]} の形がまったく同じ',
      );
      shapes[key] = id;
    }
  });

  test('小さい絵と大きい絵が、全43種でそろっている(孤児の小さい絵も無い)', () {
    final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync())
            as Map)
        .keys
        .map((e) => '$e')
        .toSet();
    expect(birds.length, 43);
    // #189 で全種に大きい絵がそろった。コゲラ含め、消えずに残っている。
    expect(_smallIds(), birds, reason: '64pxドットと種データが食い違う');
    expect(_detailIds(), birds, reason: '詳細画と種データが食い違う');
    expect(_smallIds(), contains('kogera'));
  });
}
