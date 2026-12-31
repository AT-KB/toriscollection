import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ラジオで鳥がまだいない土地を選んだときの一文は、**いまラジオで選んでいる土地**の名前を言う
/// (2026-12-30 実機: 庭は京都・ラジオでシャーロットを選ぶと「Once you meet birds in Kyoto」と出ていた)。
/// ラジオの画面は音声のプラグインを起こすので、試験では原稿を読んで確かめる(plant_tiles_test の T0b と同じ流儀)。
void main() {
  test('鳥のいない土地の一文は、庭の土地(widget.biomeId)ではなく選んだ土地(e.biomeId)を使う', () {
    final src = File('lib/radio/radio_page.dart').readAsStringSync();
    final at = src.indexOf("'Once you meet birds in '");
    expect(at, greaterThan(0), reason: '英語の一文が見つからない');
    final block = src.substring(src.lastIndexOf('e.birds.isEmpty', at), at + 200);
    expect(block, contains('radioEmptyJa(e.biomeId)'));
    expect(block, contains("e.biomeId == 'kyoto'"));
    expect(block, isNot(contains('widget.biomeId')));
  });
}
