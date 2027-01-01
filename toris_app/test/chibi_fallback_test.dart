/// 大きい絵がまだ無い種は、仮の丸い鳥(`BirdMark`)ではなく**ちびドット**で出す
/// (CEO 2026-12-31「ちびドットの代わりもやって」)。
/// あわせて、そっと見守るを使い切ったときの一言が日本語で出ること(同日、英語のまま出ていた)。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/chibi.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/silhouette.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_app/ui/bird_mark.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'),
      _j('biomes'), _j('season_offset'), _j('predators'));
  setUpAll(() {
    Garden.spriteIds = {
      for (final f in Directory('assets/sprites').listSync())
        if (f.path.endsWith('.png') && !f.path.endsWith('_detail.png'))
          f.uri.pathSegments.last.replaceAll('.png', '')
    };
    Garden.chibiDots = {
      for (final f in Directory('assets/sprites/chibi').listSync())
        if (f.path.endsWith('.png'))
          f.uri.pathSegments.last.replaceAll('.png', ''):
              pngSize(File(f.path).readAsBytesSync())!
    };
  });
  tearDown(() => L10n.lang.value = Lang.en);

  test('全43種に、ドット絵・ちびドット・詳細画・写真がそろっている', () {
    final ids = data.birds.keys.toSet();
    Set<String> stems(String dir, String ext, {bool detail = false}) => {
          for (final f in Directory(dir).listSync())
            if (f is File && f.path.endsWith(ext))
              if (detail == f.path.endsWith('_detail.png'))
                f.uri.pathSegments.last
                    .replaceAll('_detail.png', '')
                    .replaceAll(ext, '')
        };
    expect(ids.length, 43);
    expect(stems('assets/sprites', '.png').difference(ids), isEmpty);
    expect(ids.difference(stems('assets/sprites', '.png')), isEmpty,
        reason: '64pxドットが無い種');
    expect(ids.difference(stems('assets/sprites', '.png', detail: true)),
        isEmpty, reason: '詳細画が無い種');
    expect(ids.difference(stems('assets/sprites/chibi', '.png')), isEmpty,
        reason: 'ちびドットが無い種');
    expect(ids.difference(stems('assets/photos', '.webp')), isEmpty,
        reason: '写真が無い種');
  });

  test('ドット絵の無い種はちびドット、ある種は今までのドット絵', () {
    // 全種そろったので、実在の「絵の無い種」は無い。資産一覧の側から
    // ジョウビタキのドット絵だけを外して、フォールバックを確かめ続ける。
    final saved = Garden.spriteIds;
    final savedChibi = Garden.chibiDots;
    addTearDown(() {
      Garden.spriteIds = saved;
      Garden.chibiDots = savedChibi;
    });
    Garden.spriteIds = {...saved}..remove('jou_bitaki');
    final g = Garden(data, biomeId: 'kyoto');
    expect(g.spriteFor('jou_bitaki'), 'assets/sprites/chibi/jou_bitaki.png');
    expect(g.spriteFor('hiyodori'), 'assets/sprites/hiyodori.png');
    // ちびドットも外せば null(丸い代役 BirdMark が出る道)。
    Garden.chibiDots = {...savedChibi}..remove('jou_bitaki');
    expect(g.spriteFor('jou_bitaki'), isNull);
    // 実データでは、全種に何かしらの鳥の絵が出る(丸い代役が要る種は無い)。
    Garden.spriteIds = saved;
    Garden.chibiDots = savedChibi;
    for (final id in data.birds.keys) {
      expect(g.spriteFor(id), isNotNull, reason: '$id に絵が無い');
    }
  });

  testWidgets('ちびドットは小さいので、枠いっぱいに拡大して描く(丸い代役は出ない)',
      (t) async {
    final g = Garden(data, biomeId: 'kyoto');
    await t.pumpWidget(MaterialApp(
        home: Center(child: BirdChip(g, 'shirohara', seen: true, size: 48))));
    expect(find.byType(BirdMark), findsNothing);
    final img = t.widget<Image>(find.byType(Image));
    expect(img.fit, BoxFit.contain);
    expect(img.filterQuality, FilterQuality.none);
  });

  test('そっと見守るを使い切ったときの一言は、日本語では日本語', () {
    L10n.lang.value = Lang.ja;
    final s = t("🌙 You've listened closely enough for today. "
        'When a new bird comes, you can go and meet it again.');
    expect(s, startsWith('🌙 きょうは'));
  });
}
