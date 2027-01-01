/// 図鑑の大きい絵(`Garden.detailSpriteFor`)。Python の
/// `detail_sprites.detail_image_path` / `has_detail_image` に当たる(2026-11-10)。
///
/// 同梱している `*_detail.png` が全部実在の種のもので、その種では絵の道を返し、
/// 一覧から外した種では null を返す(図鑑はアイコンで代わりに描く)ことを見る。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';

void main() {
  test('detailSpriteFor: 絵のある種は道を、無い種は null を返す', () {
    final files = Directory('assets/sprites')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('_detail.png'))
        .toList();
    expect(files, isNotEmpty);
    final ids = {for (final f in files) f.substring(0, f.length - '_detail.png'.length)};
    final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync())
            as Map)
        .keys
        .map((e) => '$e')
        .toSet();
    expect(birds.containsAll(ids), isTrue,
        reason: '種データに無い鳥の詳細画がある: ${ids.difference(birds)}');

    Garden.detailIds = ids;
    final g = Garden(GardenData(
        {for (final b in birds) b: {}}, const {}, const {}, const {}, const {}, const {}));
    for (final id in ids) {
      final p = g.detailSpriteFor(id);
      expect(p, 'assets/sprites/${id}_detail.png');
      expect(File(p!).existsSync(), isTrue);
    }
    // #189 で全種に詳細画がそろった(2027-01-01)。数え上げは機械で見る。
    expect(birds.difference(ids), isEmpty,
        reason: '詳細画が無い種がある: ${birds.difference(ids)}');
    expect(ids.length, birds.length);
  });

  test('詳細画の一覧から外れた種は null(図鑑はアイコンで代わりに描く)', () {
    // 全種そろったので、実在の「絵の無い種」は無い。資産一覧の側を差し替えて、
    // 「一覧に無い種は null」というフォールバックの保証を確かめ続ける。
    final birds = (jsonDecode(File('assets/data/birds.json').readAsStringSync())
            as Map)
        .keys
        .map((e) => '$e')
        .toList()
      ..sort();
    final saved = Garden.detailIds;
    addTearDown(() => Garden.detailIds = saved);
    final withArt = birds.take(birds.length - 3).toSet();
    final without = birds.skip(birds.length - 3).toSet();
    Garden.detailIds = withArt;
    final g = Garden(GardenData(
        {for (final b in birds) b: {}}, const {}, const {}, const {}, const {}, const {}));
    for (final id in withArt) {
      expect(g.detailSpriteFor(id), 'assets/sprites/${id}_detail.png');
    }
    for (final id in without) {
      expect(g.detailSpriteFor(id), isNull, reason: '$id は一覧に無い');
    }
  });
}
