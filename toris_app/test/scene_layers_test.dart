import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/scene_layers.dart';

void main() {
  _watercolorTests();
  test('接地・時間帯・視差は既定オフ。案B(水彩)だけ既定オン(--dart-define が無ければ。issue #51)', () {
    expect(SceneLayerFlags.dev.ground, isFalse);
    expect(SceneLayerFlags.dev.timeTint, isFalse);
    expect(SceneLayerFlags.dev.parallax, isFalse);
    expect(SceneLayerFlags.dev.watercolor, isTrue);
    expect(SceneLayerFlags.off.any, isFalse);
  });

  test('時間帯: 昼は何も重ねず、朝・夕・夜は色が付く。段差が無い', () {
    expect(timeTintAt(12), isNull);
    expect(timeTintAt(6.5), isNotNull);
    expect(timeTintAt(18), isNotNull);
    expect(timeTintAt(23), isNotNull);
    expect(timeFaceOf(7), 'morning');
    expect(timeFaceOf(12), 'day');
    expect(timeFaceOf(17), 'evening');
    expect(timeFaceOf(2), 'night');
    // 隣り合う6分の差は小さい(急に変わらない)。
    for (var m = 0; m < 24 * 10; m++) {
      final a = timeTintAt(m / 10) ?? const _W().c;
      final b = timeTintAt((m + 1) / 10) ?? const _W().c;
      expect((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs(), lessThan(0.2));
    }
  });

  test('視差: 振れ幅は ±2px 以内で 0.5px 刻み。周期の頭と半分で 0', () {
    expect(parallaxOffset(0), 0);
    expect(parallaxOffset(7), closeTo(0, 1e-9));
    for (var t = 0.0; t < 30; t += 0.1) {
      final v = parallaxOffset(t);
      expect(v.abs(), lessThanOrEqualTo(2.0));
      expect((v / 0.5) % 1, 0);
    }
  });
}


void _watercolorTests() {
  test('W1 案B: 既定オン(オフに戻せる)。行列は彩度を落とし、明度の幅を詰める(黒→明るい側へ・白は少し下げる)', () {
    expect(SceneLayerFlags.dev.watercolor, isTrue);
    expect(const SceneLayerFlags(watercolor: false).watercolor, isFalse);
    final m = watercolorMatrix();
    List<double> apply(double r, double g, double b) => [
          for (var i = 0; i < 3; i++)
            (m[i * 5] * r + m[i * 5 + 1] * g + m[i * 5 + 2] * b + m[i * 5 + 4]).clamp(0, 255)
        ];
    double lum(List<double> c) => c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114;
    double chroma(List<double> c) =>
        [c[0], c[1], c[2]].reduce((a, b) => a > b ? a : b) -
        [c[0], c[1], c[2]].reduce((a, b) => a < b ? a : b);
    final black = apply(0, 0, 0), white = apply(255, 255, 255);
    expect(lum(white) - lum(black), lessThan(255 * kWatercolorSqueeze + 0.5), reason: '明度の幅を詰める');
    expect(lum(black), greaterThan(20));
    expect(lum(white), lessThanOrEqualTo(255));
    // 色: 彩度が落ちる(灰色は変わらず灰色のまま)。
    final grass = apply(60, 140, 50);
    expect(chroma(grass), lessThan(140 - 50));
    expect(chroma(grass) / (140 - 50), closeTo(kWatercolorSat * kWatercolorSqueeze, 0.02));
    final grey = apply(100, 100, 100);
    expect(chroma(grey), closeTo(0, 1e-6));
    // アルファは触らない。
    expect(m.sublist(15), [0, 0, 0, 1, 0]);
  });

  test('W2 前景の葉は、四隅と下の縁だけ。鳥の止まれる場所(両方の絵のすべて)には掛からない', () {
    for (final name in ['satoyama', 'backyard']) {
      final j = jsonDecode(File('assets/garden/$name.json').readAsStringSync()) as Map;
      final w = (j['w'] as num).toDouble(), h = (j['h'] as num).toDouble();
      final perches = (j['perches'] as List).cast<Map>();
      var inside = 0;
      for (final p in perches) {
        // 足の点と、そこから鳥の高さぶん上(最大 24 ドット × 6px)の両方を見る。
        final fx = (p['x'] as num) / w;
        final fy = (p['y'] as num) / h;
        final top = ((p['y'] as num) - 24 * (p['dot'] as num)) / h;
        if (inForegroundLeaves(fx.toDouble(), fy.toDouble(), margin: 0.01) ||
            inForegroundLeaves(fx.toDouble(), top.toDouble(), margin: 0.01)) {
          inside++;
        }
      }
      expect(inside, 0, reason: '$name: 葉が鳥の止まれる場所に $inside か所かかる');
    }
    // 葉の範囲は、絵の面積のごく一部。
    var hit = 0;
    for (var iy = 0; iy < 100; iy++) {
      for (var ix = 0; ix < 100; ix++) {
        if (inForegroundLeaves(ix / 99, iy / 99)) hit++;
      }
    }
    expect(hit / 10000, lessThan(0.08));
  });
}

class _W {
  const _W();
  Color get c => const Color(0xFFFFFFFF);
}
