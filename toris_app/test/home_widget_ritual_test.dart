// ホームウィジェット(今日の来客)と、朝・夜の儀式の入口(issue #55)。
// 来訪の仕組み・判定・数字は変えていない=「何を出すか」と「入口があるか」の試験。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/garden_state.dart';
import 'package:toris_app/garden/guide_page.dart';
import 'package:toris_app/garden/home_widget.dart';
import 'package:toris_app/garden/ritual_door.dart';
import 'package:toris_app/i18n.dart';

Map<String, dynamic> _j(String n) =>
    (jsonDecode(File('assets/data/$n.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

Garden _garden() => Garden(GardenData(_j('birds'), _j('plants'), _j('insects'),
    _j('biomes'), _j('season_offset'), _j('predators')))
  ..settleFeeders();

void main() {
  setUp(() => L10n.lang.value = Lang.ja);

  test('W1 誰も来ていなければ、鳥を出さない(空の一文だけ)', () {
    final g = _garden();
    expect(pickTodayGuest(g), isNull);
    final x = todayGuestFor(g);
    expect(x.birdId, isNull);
    expect(x.name, isEmpty);
  });

  test('W2 図鑑に載っていない鳥は、庭にいても出さない(原則4)', () {
    final g = _garden();
    final id = g.data.birds.keys.first;
    g.visiting.add(id);
    expect(pickTodayGuest(g), isNull);
    g.discovered.add(id);
    expect(pickTodayGuest(g), id);
  });

  test('W3 今回来た鳥が、庭にいるだけの鳥より先。一文は鳥のデータの説明の一文目', () {
    final g = _garden();
    final ids = g.data.birds.keys.take(2).toList();
    g.discovered.addAll(ids);
    g.visiting.add(ids[0]);
    g.lastArrivals = [ids[1]];
    expect(pickTodayGuest(g), ids[1]);
    final x = todayGuestFor(g);
    final desc = '${(g.data.birds[ids[1]] as Map)['description']}';
    expect(x.line, contains(desc.split('。').first));
    expect(x.name, g.labelFor(ids[1]));
  });

  test('W4 ネイティブが無い環境(テスト)では、渡しても落ちない', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final g = _garden();
    await HomeWidget.sync(g);
  });

  test('W5 構成の守り: 定期更新なし・日付変更で更新・タップで庭・外へ出さない', () {
    final info = File(
            'android/app/src/main/res/xml/today_guest_widget_info.xml')
        .readAsStringSync();
    expect(info, contains('android:updatePeriodMillis="0"'));
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(m, contains('TodayGuestWidget'));
    expect(m, contains('android.intent.action.DATE_CHANGED'));
    expect(m, isNot(contains('android:name="com.toriscollection.toris_app.TodayGuestWidget"\n            android:exported="true"')));
    final k = File(
            'android/app/src/main/kotlin/com/toriscollection/toris_app/TodayGuestWidget.kt')
        .readAsStringSync();
    expect(k, contains('MainActivity::class.java'));
    // 常駐・定期仕事・ネットワークは使わない。
    for (final bad in ['WorkManager', 'JobScheduler', 'AlarmManager', 'URL(']) {
      expect(k, isNot(contains(bad)), reason: bad);
    }
  });

  test('R1 入口: 朝は目覚ましが繋がっていれば出る。夜は会えた鳥がいてラジオが繋がっているときだけ', () {
    ({bool morning, bool night}) d(bool met, bool a, bool r) =>
        RitualDoor.doors(hasMet: met, alarmWired: a, radioWired: r);
    expect(d(false, true, true), (morning: true, night: false));
    expect(d(true, true, true), (morning: true, night: true));
    expect(d(true, false, true), (morning: false, night: true));
    expect(d(true, true, false), (morning: true, night: false));
  });

  testWidgets('R2 庭の入口を押すと、目覚まし/ラジオへ行ける。何も押さなければ何も起きない',
      (tester) async {
    final g = _garden()..observed['blue_jay'] = 1;
    var alarm = 0, radio = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RitualDoor(
                g: g,
                onOpenAlarm: () => alarm++,
                onOpenRadio: () => radio++))));
    expect(alarm + radio, 0);
    await tester.tap(find.byKey(const ValueKey('ritual_morning')));
    await tester.tap(find.byKey(const ValueKey('ritual_night')));
    expect((alarm, radio), (1, 1));
    expect(find.text('🌅 朝は、庭の来客の声で'), findsOneWidget);
    expect(find.text('🌙 夜は、庭の声で'), findsOneWidget);
  });

  testWidgets('R3 会えた鳥がいなければ、夜の入口は出ない(鳴らす鳥がいない)', (tester) async {
    final g = _garden();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RitualDoor(g: g, onOpenAlarm: () {}, onOpenRadio: () {}))));
    expect(find.byKey(const ValueKey('ritual_morning')), findsOneWidget);
    expect(find.byKey(const ValueKey('ritual_night')), findsNothing);
  });

  testWidgets('R4 図鑑: 近くで会えた鳥には「この子の声で起きる」が出て、押すと目覚ましへ',
      (tester) async {
    final g = _garden();
    g.discovered.add('blue_jay');
    g.observed['blue_jay'] = 1;
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: GuidePage(garden: g, onOpenAlarm: () => opened++)));
    // 折りたたみを開く。
    await tester.tap(find.textContaining('アオカケス').first);
    await tester.pumpAndSettle();
    final link = find.byKey(const ValueKey('dex_wake_link'));
    expect(link, findsOneWidget);
    await tester.ensureVisible(link);
    await tester.pump(); // スクロール後の配置を反映してから押す(押す前に1フレーム)。
    await tester.tap(link);
    expect(opened, 1);
  });
}
