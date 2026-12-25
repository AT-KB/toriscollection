import 'dart:ui' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/scene_layers.dart';

void main() {
  test('試作のスイッチは既定ですべてオフ(--dart-define が無ければ)', () {
    expect(SceneLayerFlags.dev.any, isFalse);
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

class _W {
  const _W();
  Color get c => const Color(0xFFFFFFFF);
}
