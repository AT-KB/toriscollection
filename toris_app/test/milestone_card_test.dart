/// 節目ポストカード(issue #85)。
///
/// 守ること: 起きたことだけ(日付の無い羽根に日付を作らない・過去の羽根にレシートを足さない)/
/// 共有は任意(開いただけで何も変わらない)/ 名前は開いた時点の現在の名前 / 日英 /
/// 来訪・確率に触れない。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/milestone_card.dart';
import 'package:toris_app/garden/regulars.dart';
import 'package:toris_app/garden/regulars_ui.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_core/toris_core.dart' as core;

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final data = GardenData(_j('birds'), _j('plants'), _j('insects'), _j('biomes'), _j('season_offset'), _j('predators'));
  setUp(() => L10n.lang.value = Lang.ja);

  ({Garden g, String bird}) linked() {
    final g = Garden(data, biomeId: 'kyoto')..settleFeeders();
    g.plant('enoki');
    final bird = (g.web.birdLinks.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        .firstWhere((e) => e.value.isNotEmpty && core.landBirds('kyoto', data.birds).contains(e.key))
        .key;
    g.discovered.add(bird);
    g.visiting.add(bird);
    return (g: g, bird: bird);
  }

  Widget host(Widget Function(BuildContext) f) =>
      MaterialApp(home: Builder(builder: (c) => Scaffold(body: SingleChildScrollView(child: f(c)))));

  testWidgets('カード: 名前・種名・段・日付・羽根の一文。live で食物網がつながるときだけレシート', (tester) async {
    final r = linked();
    r.g.book.noteFirst(r.bird, '2026-12-01');
    r.g.book.regs[r.bird]!.feathers.add(const Feather(2, '2026-12-25'));
    r.g.book.setName(r.bird, 'ピースケ');
    final f = r.g.book.regs[r.bird]!.feathers.first;
    Future<void> pump(bool live) => tester.pumpWidget(host((_) =>
        MilestoneCard(g: r.g, birdId: r.bird, feather: f, live: live, width: 320)));
    await pump(true);
    expect(find.text('ピースケ'), findsOneWidget);
    expect(find.text(nameOf(data.birds[r.bird], r.bird)), findsWidgets);
    expect(find.text('🪶 ${featherCardTier(2)}'), findsOneWidget);
    expect(find.text('2026年12月25日'), findsOneWidget);
    expect(find.byKey(const ValueKey('milestone_receipt')), findsOneWidget);
    await pump(false); // 過去の羽根からは、来訪の理由を言わない
    expect(find.byKey(const ValueKey('milestone_receipt')), findsNothing);
    // 庭にいない鳥には、live でも言わない。
    r.g.visiting.remove(r.bird);
    await pump(true);
    expect(find.byKey(const ValueKey('milestone_receipt')), findsNothing);
  });

  testWidgets('過去の羽根(日付なし): 日付を作らない。名前が無ければ種名。名前を変えると追随する', (tester) async {
    final r = linked();
    r.g.book.regs[r.bird] = Regular()..feathers.add(const Feather(1, ''));
    final f = r.g.book.regs[r.bird]!.feathers.first;
    Future<void> pump() => tester.pumpWidget(
        host((_) => MilestoneCard(g: r.g, birdId: r.bird, feather: f, width: 320)));
    await pump();
    final species = nameOf(data.birds[r.bird], r.bird);
    expect(tester.widget<Text>(find.byKey(const ValueKey('milestone_name'))).data, species);
    expect(tester.widget<Text>(find.byKey(const ValueKey('milestone_date'))).data, featherNoDateLine());
    expect(find.textContaining(RegExp(r'\d{4}')), findsNothing);
    r.g.book.setName(r.bird, 'モモ');
    await pump();
    expect(tester.widget<Text>(find.byKey(const ValueKey('milestone_name'))).data, 'モモ');
  });

  testWidgets('英語でも出る。関係・つがい・感情の語は入らない', (tester) async {
    L10n.lang.value = Lang.en;
    final r = linked();
    r.g.book.regs[r.bird] = Regular()..feathers.add(const Feather(3, '2026-12-25'));
    await tester.pumpWidget(host((_) => MilestoneCard(
        g: r.g, birdId: r.bird, feather: r.g.book.regs[r.bird]!.feathers.first, live: true, width: 320)));
    expect(find.text('Dec 25, 2026'), findsOneWidget);
    expect(find.text('🪶 Friends feather'), findsOneWidget);
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      expect(w.data ?? '', isNot(matches(RegExp(r'mate|love|miss|つがい|恋|さびし|寂|会いたかった'))));
    }
  });

  testWidgets('板: 開いただけでは共有せず状態も変わらない。押すとPNG。図鑑の札から過去の羽根も選べる', (tester) async {
    final r = linked();
    final reg = r.g.book.regs[r.bird] = Regular()..points = 12;
    reg.feathers
      ..add(const Feather(1, ''))
      ..add(const Feather(2, '2026-12-25'));
    final before = (r.g.toState()..remove('saved_at')).toString();
    final beforeBook = r.g.book.toJsonString();
    Uint8List? shared;
    await tester.pumpWidget(host((_) => RegularCard(r.g, r.bird, () async {})));
    await tester.tap(find.byKey(ValueKey('milestone_card_${r.bird}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('milestone_dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('milestone_pick_1')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('milestone_pick_1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('milestone_pick_1')));
    await tester.pump();
    expect(find.text(featherNoDateLine()), findsOneWidget);
    expect(shared, isNull);
    // 共有の入口を差し替えて直接開く。
    await tester.tap(find.text('とじる'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host((c) => TextButton(
        onPressed: () => showMilestoneCardSheet(c, r.g, r.bird, tier: 2, sharer: (png, t) async => shared = png),
        child: const Text('open'))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('milestone_share')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(shared!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect((r.g.toState()..remove('saved_at')).toString(), before);
    expect(r.g.book.toJsonString(), beforeBook, reason: '共有しても台帳は何も変わらない');
  });

  testWidgets('羽根が無い鳥には札の入口が出ない・板も開かない', (tester) async {
    final r = linked();
    r.g.book.regs[r.bird] = Regular()..points = 1;
    await tester.pumpWidget(host((_) => RegularCard(r.g, r.bird, () async {})));
    expect(find.byKey(ValueKey('milestone_card_${r.bird}')), findsNothing);
    await tester.pumpWidget(host((c) => TextButton(
        onPressed: () => showMilestoneCardSheet(c, r.g, r.bird), child: const Text('open'))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('milestone_dialog')), findsNothing);
  });
}
