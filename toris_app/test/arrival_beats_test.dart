// 声→着地の2コマ・おかえりの一文(issue #51)。到来の仕組みは変えない=見せ方だけの試験。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/arrival_beats.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/popups.dart';
import 'package:toris_app/i18n.dart';


Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GardenData loadTestData() => GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators'));

void main() {
  setUp(() => L10n.lang.value = Lang.ja);

  test('B1 新種がいれば最初の新種を丁寧に(full)。声つき', () {
    final b = planArrivalBeat(const [MetBird('a', false), MetBird('b', true), MetBird('c', true)]);
    expect(b.kind, BeatKind.full);
    expect(b.birdId, 'b');
    expect(b.withVoice, isTrue);
    expect(b.firstFrameMs, kFullBeatMs);
  });

  test('B2 知っている鳥が1羽だけなら短く・声なし。2羽以上なら2コマにしない。来なければ何もない', () {
    final one = planArrivalBeat(const [MetBird('a', false)]);
    expect(one.kind, BeatKind.short);
    expect(one.withVoice, isFalse);
    expect(one.firstFrameMs, kShortBeatMs);
    expect(planArrivalBeat(const [MetBird('a', false), MetBird('b', false)]).kind, BeatKind.none);
    expect(planArrivalBeat(const []).kind, BeatKind.none);
    expect(ArrivalBeat.none.firstFrameMs, 0);
  });

  test('B3 待たせる上限: どの組み合わせでも1コマ目は2.4秒以下', () {
    expect(kFullBeatMs, lessThanOrEqualTo(2400));
    expect(kShortBeatMs, lessThan(kFullBeatMs));
  });

  Garden garden() {
    final g = Garden(loadTestData())..settleFeeders();
    return g;
  }

  test('F1 知っている鳥が来ていた日: 鳥のデータ(description)の一文と会えた日数だけで組む', () {
    final g = garden();
    final id = g.data.birds.keys.first;
    g.discovered.add(id);
    g.birdDays[id] = 3;
    final line = familiarLine(g, [MetBird(id, false)])!;
    expect(line, contains('また来てくれていました'));
    expect(line, contains('会えた日 3日目'));
    final desc = '${(g.data.birds[id] as Map)['description']}';
    expect(line, contains(desc.split('。').first));
  });

  test('F2 新種だけの日は、知っている顔の一文を作らない(庭に誰もいなければ null)', () {
    final g = garden();
    final id = g.data.birds.keys.first;
    expect(familiarLine(g, [MetBird(id, true)]), isNull);
    expect(familiarLine(g, const []), isNull);
  });

  test('F3 来訪が無い日でも、いま庭にいる知っている顔なら一文が出る。1羽/2羽', () {
    final g = garden();
    final ids = g.data.birds.keys.take(2).toList();
    g.discovered.addAll(ids);
    g.visiting.add(ids[0]);
    expect(familiarLine(g, const []), contains('まだ庭にいます'));
    g.visiting.add(ids[1]);
    expect(familiarLine(g, const []), contains('いっしょに庭にいます'));
  });

  test('F4 おかえりの板: quietVisit は一文があるときだけ板を出す', () {
    const base = AwayReport(hoursAway: 8, arrivals: [], departures: [], lostPlants: []);
    expect(base.worthShowing, isFalse);
    const q = AwayReport(
        hoursAway: 8, arrivals: [], departures: [], lostPlants: [], quietVisit: true);
    expect(q.worthShowing, isFalse); // 一文が無ければ出さない
    const q2 = AwayReport(
        hoursAway: 8,
        arrivals: [],
        departures: [],
        lostPlants: [],
        quietVisit: true,
        familiar: 'x');
    expect(q2.worthShowing, isTrue);
  });

  testWidgets('W1 新種の板: 1コマ目(影+♪+文言)→ 時間が来ると着地の行。タップでも飛ばせる', (tester) async {
    final g = garden();
    final id = g.data.birds.keys.first;
    g.discovered.add(id);
    final r = AwayReport(
        hoursAway: 5,
        arrivals: [MetBird(id, true)],
        departures: const [],
        lostPlants: const [],
        beat: planArrivalBeat([MetBird(id, true)]));
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => showWelcomeBackPopup(c, g, r),
                child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('arrival_voice_frame')), findsOneWidget);
    expect(find.textContaining('声が聞こえます'), findsOneWidget);
    expect(find.byKey(ValueKey('shadow_$id')), findsOneWidget); // 名前はまだ出ない
    expect(find.textContaining('が来てくれた'), findsNothing);
    await tester.pump(const Duration(milliseconds: kFullBeatMs));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('arrival_landed_frame')), findsOneWidget);
    expect(find.textContaining('が来てくれた'), findsOneWidget);
  });

  testWidgets('W2 タップで着地に飛べる。知っている鳥1羽は短い(0.8秒)', (tester) async {
    final g = garden();
    final id = g.data.birds.keys.first;
    g.discovered.add(id);
    final r = AwayReport(
        hoursAway: 5,
        arrivals: [MetBird(id, false)],
        departures: const [],
        lostPlants: const [],
        beat: planArrivalBeat([MetBird(id, false)]));
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => showWelcomeBackPopup(c, g, r),
                child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('arrival_voice_frame')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('arrival_voice_frame')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('arrival_landed_frame')), findsOneWidget);
    expect(find.textContaining('来てくれていました'), findsOneWidget);
  });

  testWidgets('W3 動きを減らす設定では1コマ目を出さず、すぐ着地の行', (tester) async {
    final g = garden();
    final id = g.data.birds.keys.first;
    g.discovered.add(id);
    final r = AwayReport(
        hoursAway: 5,
        arrivals: [MetBird(id, true)],
        departures: const [],
        lostPlants: const [],
        beat: planArrivalBeat([MetBird(id, true)]));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => showWelcomeBackPopup(c, g, r),
                child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('arrival_voice_frame')), findsNothing);
    expect(find.textContaining('が来てくれた'), findsOneWidget);
  });
}
