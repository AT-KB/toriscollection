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

  test('ドット絵の無い種はちびドット、ある種は今までのドット絵', () {
    final g = Garden(data, biomeId: 'kyoto');
    expect(Garden.spriteIds, isNot(contains('jou_bitaki')),
        reason: '前提: ジョウビタキはまだ大きい絵が無い');
    expect(g.spriteFor('jou_bitaki'), 'assets/sprites/chibi/jou_bitaki.png');
    expect(g.spriteFor('hiyodori'), 'assets/sprites/hiyodori.png');
    // 全種、何かしらの鳥の絵が出る(丸い代役が要る種は無い)。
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
