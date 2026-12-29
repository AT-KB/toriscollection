/// 鳥の声で止めた朝の累計(issue #148)。
///
/// ネイティブ(Java/Kotlin)は CI で動かせないので、alarm_reliability_test と同じく
/// **実装を読んで**停止の枝の対応を固定する。Dart 側は MethodChannel を差し替えて実挙動を見る。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/alarm/alarm.dart';
import 'package:toris_app/alarm/alarm_page.dart';
import 'package:toris_app/i18n.dart';

const _main = 'android/app/src/main';
String _read(String p) => File('$_main/$p').readAsStringSync();

void _mock(Future<Object?> Function(MethodCall) h) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('toris/alarm'), h);
}

void main() {
  final svc = _read('java/com/toriscollection/toris_app/BirdAlarmService.java');
  final sched = _read('kotlin/com/toriscollection/toris_app/AlarmScheduler.kt');
  final chan = _read('kotlin/com/toriscollection/toris_app/AlarmChannel.kt');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('toris/alarm'), null);
    L10n.lang.value = Lang.en;
  });

  group('ネイティブの枝の対応(コードを読む)', () {
    final stopBranch = svc.substring(
        svc.indexOf('ACTION_STOP.equals'), svc.indexOf('RINGING = true;'));

    test('手動停止(ACTION_STOP)の枝でだけ記録する', () {
      expect(stopBranch.contains('recordStoppedToday'), isTrue);
      expect('recordStoppedToday'.allMatches(svc).length, 1,
          reason: '記録の呼び出しは停止の枝の1か所だけ');
    });

    test('自動停止(postDelayed の stopSelf)では記録しない', () {
      final auto = svc.substring(svc.indexOf('postDelayed(this::stopSelf'));
      expect(auto.substring(0, 80).contains('record'), isFalse);
      expect(svc.contains('onDestroy') &&
          svc.substring(svc.indexOf('public void onDestroy')).contains('record'),
          isFalse, reason: '破棄の中(自動停止も通る)では書かない');
    });

    test('記録の失敗が停止を妨げない: try/catch で握り、stopSelf は finally', () {
      expect(stopBranch.contains('try {'), isTrue);
      expect(stopBranch.contains('catch (Throwable'), isTrue);
      final fin = stopBranch.indexOf('} finally {');
      expect(fin, greaterThan(stopBranch.indexOf('recordStoppedToday')));
      expect(stopBranch.substring(fin).contains('stopSelf()'), isTrue);
      expect(stopBranch.substring(0, fin).contains('stopSelf()'), isFalse,
          reason: 'stopSelf は finally の中の1回だけ');
    });

    test('鳴っていないときの Stop は数えない(RINGING で見る)', () {
      expect(stopBranch.contains('if (RINGING)'), isTrue);
    });

    test('書き込みは例外を握り、同期書き込みで止めを待たせない(apply)', () {
      final rec = sched.substring(sched.indexOf('fun recordStoppedToday'),
          sched.indexOf('fun stoppedMornings'));
      expect(rec.contains('catch (_: Throwable)'), isTrue);
      expect(rec.contains('.apply()'), isTrue);
      expect(rec.contains('.commit()'), isFalse);
    });

    test('同じ日は集合なので冪等 / 日付形式 yyyy-MM-dd / 既存キー m は使わない', () {
      expect(sched.contains('putStringSet(K_STOPPED_DAYS'), isTrue);
      expect(sched.contains('%04d-%02d-%02d'), isTrue);
      expect(sched.contains('HashSet('), isTrue, reason: '返された集合は直接書き換えない');
      expect(sched.contains('K_STOPPED_DAYS = "stopped_days"'), isTrue);
      expect(sched.contains('"m"'), isFalse);
    });

    test('読み口は channel に1つ、読み取り失敗は 0', () {
      expect(chan.contains('"stoppedMornings"'), isTrue);
      final r = sched.substring(sched.indexOf('fun stoppedMornings'));
      expect(r.contains('"count" to 0'), isTrue);
    });

    test('鳴動の定数・音量・通知は変えていない(定数を固定)', () {
      expect(svc.contains('RAMP_MS = 5 * 60_000L'), isTrue);
      expect(svc.contains('AUTO_STOP_MS = 15 * 60_000L + AMB_PRE_MS'), isTrue);
      expect(svc.contains('START_VOL = 0.08f'), isTrue);
    });
  });

  group('Dart の読み口', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('手動停止で+1: ネイティブが返した件数と最初の日を読む', () async {
      _mock((c) async => {'count': 3, 'first': '2026-12-30'});
      final r = await Alarm.stoppedMornings();
      expect(r.count, 3);
      expect(r.first, '2026-12-30');
    });

    test('記録なしの旧セーブは 0', () async {
      _mock((c) async => {'count': 0, 'first': null});
      expect((await Alarm.stoppedMornings()).count, 0);
      _mock((c) async => null);
      expect((await Alarm.stoppedMornings()).count, 0);
    });

    test('旧ネイティブ(口が無い)・読み取り失敗・壊れた値は 0', () async {
      _mock((c) async => throw MissingPluginException());
      expect((await Alarm.stoppedMornings()).count, 0);
      _mock((c) async => throw PlatformException(code: 'x'));
      expect((await Alarm.stoppedMornings()).count, 0);
      _mock((c) async => {'count': 'abc', 'first': 5});
      final r = await Alarm.stoppedMornings();
      expect(r.count, 0);
      expect(r.first, isNull);
      _mock((c) async => {'count': -2, 'first': '2026-12-30'});
      expect((await Alarm.stoppedMornings()).count, 0);
    });
  });

  group('見せ方', () {
    test('0回は出さない・1回以上で出す(日英)', () {
      expect(stoppedMorningsLine(0), isNull);
      expect(stoppedMorningsLine(-1), isNull);
      expect(stoppedMorningsLine(5), 'Mornings stopped with the birds: 5');
      L10n.lang.value = Lang.ja;
      expect(stoppedMorningsLine(1), '鳥の声で止めた朝 1回');
      expect(stoppedMorningsLine(12), '鳥の声で止めた朝 12回');
    });

    test('「起きた朝」と言い切る文言を使わない', () {
      expect(L10n.ja['Mornings stopped with the birds: {n}']!.contains('起きた'),
          isFalse);
    });

    testWidgets('画面: 0回は非表示、1回以上で1行', (tester) async {
      _mock((c) async {
        switch (c.method) {
          case 'stoppedMornings':
            return {'count': 0, 'first': null};
          case 'get':
            return {'enabled': false, 'hour': 7, 'minute': 0};
        }
        return null;
      });
      await tester.pumpWidget(const MaterialApp(home: AlarmPage()));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Mornings stopped with the birds'),
          findsNothing);

      _mock((c) async {
        switch (c.method) {
          case 'stoppedMornings':
            return {'count': 4, 'first': '2026-12-30'};
          case 'get':
            return {'enabled': false, 'hour': 7, 'minute': 0};
        }
        return null;
      });
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpWidget(const MaterialApp(home: AlarmPage()));
      await tester.pump();
      await tester.pump();
      expect(find.text('Mornings stopped with the birds: 4'), findsOneWidget);
    });
  });
}
