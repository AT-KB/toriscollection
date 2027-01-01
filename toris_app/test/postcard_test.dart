/// 今日の庭ポストカードと図鑑の「なぜ来たか」(issue #53)。
///
/// 守ること: **でっち上げない**(一文は食物網でつながるときだけ)/ **共有は任意**
/// (開いただけでは何も送らない・状態も変えない)/ 画像は端末の中で作る /
/// 日付は記録があるときだけ / セーブは行き来できる。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/postcard.dart';
import 'package:toris_app/garden/why_came.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData _real() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

void main() {
  final data = _real();
  setUp(() => L10n.lang.value = Lang.ja);

  /// 植えて、つながる鳥を1羽、庭に迎えた庭。
  ({Garden g, String bird}) linkedGarden() {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.plant('enoki');
    final w = g.web;
    final bird = (w.birdLinks.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key)))
        .firstWhere((e) => e.value.isNotEmpty &&
            core.landBirds('kyoto', data.birds).contains(e.key))
        .key;
    g.discovered.add(bird);
    g.visiting.add(bird);
    return (g: g, bird: bird);
  }

  test('なぜ来たか: つながる鳥には一文が出て、植えた植物の名前が入る', () {
    final r = linkedGarden();
    final l = whyLink(r.g, r.bird);
    expect(l, isNotNull);
    expect(r.g.planted, contains(l!.plantId));
    final s = whySentence(r.g, r.bird, here: true)!;
    expect(s, contains(nameOf(data.plants[l.plantId], l.plantId)));
    expect(s, contains('来てくれました'));
    // いない鳥には「来てくれた」と言わない(いまの事実だけ)。
    final s2 = whySentence(r.g, r.bird, here: false)!;
    expect(s2, isNot(contains('来てくれました')));
    expect(s2, contains('いまの庭では'));
  });

  test('なぜ来たか: つながりが無い鳥には、何も言わない(でっち上げない)', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders(); // 何も植えない
    for (final b in data.birds.keys) {
      expect(whyLink(g, b), isNull);
      expect(whySentence(g, b, here: true), isNull);
    }
  });

  test('なぜ来たか: つながりが無くても図鑑の行は「来た理由」とは言わず、好みを言う', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final b = core.landBirds('kyoto', data.birds).first;
    g.discovered.add(b);
    final line = whyDexLine(g, b);
    if (line != null) {
      expect(line, startsWith('好きなもの'));
      expect(line, isNot(contains('来てくれました')));
    }
  });

  test('なぜ来たか: 一文の植物・虫は、データのつながりに実在する', () {
    for (final plant in data.plants.keys) {
      final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
      g.plant(plant);
      for (final b in core.landBirds('kyoto', data.birds)) {
        final l = whyLink(g, b);
        if (l == null) continue;
        final bird = data.birds[b] as Map;
        if (l.insectId == null) {
          expect((bird['eats_plants'] as List).contains(l.plantId), isTrue);
        } else {
          expect((bird['eats_insects'] as List).contains(l.insectId), isTrue);
          final ins = data.insects[l.insectId] as Map;
          expect((ins['eats_plants'] as List).contains(l.plantId), isTrue);
        }
      }
    }
  });

  test('来客簿: 初めて会った日は1回だけ記録され、保存して読み戻せる。古い保存は日付なしで読める', () {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.birdDays['a'] = 3;
    g.lastMetDay['a'] = '2026-12-25';
    g.firstMetDay['a'] = '2026-12-01';
    final state = g.toState();
    expect((state['bird_days'] as Map)['a'],
        {'days': 3, 'last': '2026-12-25', 'first': '2026-12-01'});
    final back = Garden(data, biomeId: 'kyoto')..applyState(state);
    expect(back.firstMetDay['a'], '2026-12-01');
    // 日付の無い古い保存。
    final old = Garden(data, biomeId: 'kyoto')
      ..applyState({
        'bird_days': {
          'b': {'days': 2, 'last': '2026-11-01'},
          'c': 4,
          'd': {'days': 1, 'last': '', 'first': 'ゴミ'},
        }
      });
    expect(old.firstMetDay, isEmpty);
    expect(old.birdDays['b'], 2);
    // セーブコードの往復でも壊れない。
    final code = core.encodeCurrentState(state);
    final dec = core.decodeSave(code);
    expect(dec, isNotNull);
    expect(((dec!['bird_days'] as Map)['a'] as Map)['days'], 3);
  });

  testWidgets('図鑑: 来た鳥には「なぜ来たか」の1行と来客簿。まだの鳥は何も明かさない', (tester) async {
    final r = linkedGarden();
    final g = r.g;
    g.birdDays[r.bird] = 4;
    g.firstMetDay[r.bird] = '2026-12-01';
    g.observed[r.bird] = 2;
    tester.view.physicalSize = const Size(1080, 40000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: GuidePage(garden: g)));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('dex_why_${r.bird}')), findsOneWidget);
    // まだの鳥には出ない。
    final other = data.birds.keys.firstWhere((b) => b != r.bird);
    expect(find.byKey(ValueKey('dex_why_$other')), findsNothing);
    // 来客簿は開くと出る。
    await tester.tap(find.byKey(ValueKey('dex_why_${r.bird}')));
    await tester.pumpAndSettle();
    expect(find.text('初めて会った日: 2026年12月1日'), findsOneWidget);
    expect(find.text('会った日数: 4日'), findsOneWidget);
    expect(find.text('そばに来てくれた: 2回'), findsOneWidget);
  });

  testWidgets('ポストカード: 鳥・種名・一文・日付・アプリ名が1枚に入る', (tester) async {
    final r = linkedGarden();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: PostcardCard(
                    g: r.g,
                    birdId: r.bird,
                    date: DateTime(2026, 12, 25),
                    width: 320)))));
    expect(find.byKey(const ValueKey('postcard_bird')), findsOneWidget);
    expect(find.byKey(const ValueKey('postcard_name')), findsOneWidget);
    expect(find.byKey(const ValueKey('postcard_why')), findsOneWidget);
    expect(find.text('2026年12月25日'), findsOneWidget);
    expect(find.text('Toris Collection'), findsOneWidget);
  });

  testWidgets('ポストカード: つながりが無ければ一文は出さない。庭にいない鳥は選べない', (tester) async {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    final b = core.landBirds('kyoto', data.birds).first;
    g.discovered.add(b);
    expect(postcardBirds(g), isEmpty, reason: 'いま庭にいない鳥はポストカードの対象にしない');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: PostcardCard(
                    g: g,
                    birdId: b,
                    date: DateTime(2026, 12, 25),
                    width: 320)))));
    expect(find.byKey(const ValueKey('postcard_why')), findsNothing);
    expect(find.byKey(const ValueKey('postcard_name')), findsOneWidget);
  });

  testWidgets('ポストカード: 開いただけでは共有しない・庭の状態も変えない。押すと画像(PNG)が渡る',
      (tester) async {
    final r = linkedGarden();
    final before = (r.g.toState()..remove('saved_at')).toString();
    Uint8List? shared;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () => showPostcardSheet(ctx, r.g,
                        sharer: (png, text) async => shared = png,
                        now: DateTime(2026, 12, 25)),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('postcard_dialog')), findsOneWidget);
    expect(shared, isNull, reason: '共有ボタンを押すまで何も外へ出ない');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('postcard_share')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(shared, isNotNull);
    // PNG の印(89 50 4E 47)。
    expect(shared!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    // 庭の状態は何も変わらない。
    expect((r.g.toState()..remove('saved_at')).toString(), before);
    // とじても何も失わない。
    await tester.tap(find.text('とじる'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('postcard_dialog')), findsNothing);
  });

  test('共有文: 鳥名と #TorisCollection を含み、日英で切り替わり、「今日」と言わない', () {
    final r = linkedGarden();
    final ja = postcardShareText(r.g, r.bird);
    final jaName = nameOf(data.birds[r.bird], r.bird);
    expect(ja, contains(jaName));
    expect(ja, contains('#TorisCollection'));
    expect(ja, contains('庭に来てくれました'));
    expect(ja, isNot(contains('今日')));
    expect(walkCardShareText(), contains('#TorisCollection'));
    expect(walkCardShareText(), isNot(contains('今日')));

    L10n.lang.value = Lang.en;
    final en = postcardShareText(r.g, r.bird);
    expect(en, contains(nameOf(data.birds[r.bird], r.bird)));
    expect(en, contains('visited my garden'));
    expect(en, endsWith('#TorisCollection'));
    expect(en.toLowerCase(), isNot(contains('today')));
    // 英語の文に日本語が漏れない(鳥名・文とも)。
    final kana = RegExp(r'[\u3040-\u30ff\u4e00-\u9fff]');
    expect(kana.hasMatch(en), isFalse, reason: en);
    expect(kana.hasMatch(walkCardShareText()), isFalse);
  });
}
