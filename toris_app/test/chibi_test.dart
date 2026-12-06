/// ちびドット(庭の鳥・きょうの一羽の答え合わせ)。CEO 2026-11-29 ドット絵の戦略 C。
///
/// 絵は `tools/chibi_sprites.py` が書く(部長の手続きをそのまま移したもの)。
/// 「道具の出力と同じか」は `py -3 tools/chibi_sprites.py --check` が見る
/// (監査 `tools/migration_audit.py` のテスト段が回す)。ここでは絵の約束を見る:
///  - 種データの全種(43)に1枚ずつ。余計なファイルが無い
///  - 枠は 18×16(小さい鳥)・22×19(1.2倍)・25×22(1.4倍)・25×28(アオサギ、縦長)だけ
///  - RGBA・アルファは0か255だけ(半透明の画素が無い = 拡大してもにじまない)
///  - **いちばん下の行が足**(庭は足を枝にそろえる)
///  - 色は1羽 4〜6色+ふち(戦略 §3-3)に収まる程度(多すぎない)
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';

const _dir = 'assets/sprites/chibi';

Future<Uint8List> _rgba(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final data =
      await frame.image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync())
          as Map)
      .keys
      .map((e) => '$e')
      .toSet();
  final files = {
    for (final f in Directory(_dir).listSync())
      f.uri.pathSegments.last: File(f.path),
  };

  test('種データの全種に1枚ずつ、余計なファイルは無い', () {
    expect(birds.length, 43);
    expect(files.keys.toSet(), {for (final b in birds) '$b.png'});
  });

  test('枠は4通りだけ(小さい鳥・1.2倍・1.4倍・アオサギ)。RGBA 8bit', () {
    const frames = {(18, 16), (22, 19), (25, 22), (25, 28)};
    for (final e in files.entries) {
      final b = e.value.readAsBytesSync();
      final s = pngSize(b);
      expect(s, isNotNull, reason: e.key);
      expect(frames.contains((s!.w, s.h)), isTrue,
          reason: '${e.key} の枠 ${s.w}x${s.h}');
      expect(b[25], 6, reason: '${e.key} は RGBA(色の種類 ${b[25]})');
      expect(b[24], 8, reason: '${e.key} のビット深度');
    }
    // 縦長の枠はアオサギだけ。
    expect(pngSize(files['aosagi.png']!.readAsBytesSync()), (w: 25, h: 28));
  });

  test('アルファは0か255だけ。いちばん下の行が足。色は多すぎない',
      () async {
    for (final e in files.entries) {
      final png = e.value.readAsBytesSync();
      final s = pngSize(png)!;
      final px = await _rgba(png);
      final colors = <int>{};
      var bottom = -1;
      for (var y = 0; y < s.h; y++) {
        for (var x = 0; x < s.w; x++) {
          final i = (y * s.w + x) * 4;
          final a = px[i + 3];
          expect(a == 0 || a == 255, isTrue, reason: '${e.key} ($x,$y) のアルファ $a');
          if (a == 255) {
            colors.add((px[i] << 16) | (px[i + 1] << 8) | px[i + 2]);
            bottom = bottom > y ? bottom : y;
          }
        }
      }
      expect(bottom, s.h - 1, reason: '${e.key}: いちばん下の行が足になっていない');
      // 4〜6色 + ふち(隣の色を暗くした色)+ 目・足。陰影のグラデーションは無い。
      expect(colors.length, lessThanOrEqualTo(40), reason: '${e.key} が ${colors.length} 色');
      expect(colors.length, greaterThanOrEqualTo(4), reason: '${e.key} の色が少なすぎる');
    }
  });

  test('pngSize は PNG の見出しだけを読む(PNG でなければ null)', () {
    final b = files['mejiro.png']!.readAsBytesSync();
    expect(pngSize(b), (w: 18, h: 16));
    expect(pngSize(Uint8List.fromList([1, 2, 3])), isNull);
    expect(pngSize(Uint8List(40)), isNull);
  });

  test('土地のいちばん幅の広い4種の合計(足りなければ代役の枠で数える)', () {
    final sizes = <String, ChibiSize>{
      'a': (w: 25, h: 22),
      'b': (w: 18, h: 16),
      'c': (w: 22, h: 19),
      'd': (w: 25, h: 28),
      'e': (w: 18, h: 16),
    };
    expect(widestFourDots(['a', 'b', 'c', 'd', 'e'], sizes), 25 + 25 + 22 + 18);
    expect(widestFourDots(['b', 'zz'], sizes), 18 + kChibiFallback.w);
    expect(widestFourDots(const [], sizes), 0);
  });

  test('物理pxにそろえるずれは、1物理pxの半分より小さい', () {
    for (final dpr in [1.0, 2.0, 2.625, 2.75, 3.0]) {
      for (final v in [0.0, 20.0, 52.5 / 2.625, 7.3, 13.37, 100.19]) {
        final s = pixelSnapShift(Offset(v, v), dpr);
        final p = (v + s.dx) * dpr;
        expect((p - p.roundToDouble()).abs(), lessThan(1e-9), reason: '$dpr $v');
        expect(s.dx.abs() * dpr, lessThanOrEqualTo(0.5 + 1e-9));
      }
    }
  });
}
