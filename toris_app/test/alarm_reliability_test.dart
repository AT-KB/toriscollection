/// 目覚ましの信頼性(issue #95)。**鳴らない朝を作らない**ための約束を、ソースから固定する。
///
/// Kotlin / Manifest は CI で動かせないので、`alarm_timing_test.dart` と同じく
/// **実装を読んで**確かめる(式を写さない)。確率・報酬には触れない。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _main = 'android/app/src/main';
String _read(String p) => File('$_main/$p').readAsStringSync();

void main() {
  final sched = _read('kotlin/com/toriscollection/toris_app/AlarmScheduler.kt');
  final manifest = _read('AndroidManifest.xml');
  final channel = _read('kotlin/com/toriscollection/toris_app/AlarmChannel.kt');
  final receiver = _read('java/com/toriscollection/toris_app/BirdAlarmReceiver.java');

  test('正確なアラームが未許可でも、何も予約しない朝を作らない(近似で予約する)', () {
    final next = sched.substring(sched.indexOf('fun scheduleNext'));
    expect(next.contains('setAndAllowWhileIdle'), isTrue);
    expect(next.contains('setExactAndAllowWhileIdle'), isTrue);
    // 予約の前に「未許可なら何もしない」で抜ける行が無い。
    final head = next.substring(0, next.indexOf('setExactAndAllowWhileIdle'));
    expect(head.contains('if (!canScheduleExact(ctx)) return false'), isFalse);
  });

  test('set は、未許可でも時刻を保存してから予約する(保存の前に抜けない)', () {
    final set = sched.substring(sched.indexOf('fun set('), sched.indexOf('fun scheduleNext'));
    expect(set.indexOf('K_ENABLED'), greaterThan(-1));
    expect(set.contains('return false\n'), isFalse);
  });

  test('再起動・更新・時刻/時間帯の変更・許可の付与のあとに登録し直す', () {
    final r = manifest.substring(manifest.indexOf('toris_app.AlarmRestoreReceiver"'));
    final block = r.substring(0, r.indexOf('</receiver>'));
    for (final a in [
      'android.intent.action.BOOT_COMPLETED',
      'android.intent.action.MY_PACKAGE_REPLACED',
      'android.intent.action.TIME_SET',
      'android.intent.action.TIMEZONE_CHANGED',
      'android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED',
    ]) {
      expect(block.contains(a), isTrue, reason: a);
    }
  });

  test('鳴らす前に翌日を予約する / 過去時刻は翌日に回す', () {
    expect(receiver.indexOf('AlarmScheduler.scheduleNext'),
        lessThan(receiver.indexOf('startForegroundService')));
    expect(sched.contains('timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)'),
        isTrue);
  });

  test('アプリを開いたとき登録し直す窓口がある(強制停止・許可変更の取りこぼし防止)', () {
    expect(channel.contains('"resync"'), isTrue);
    expect(File('lib/main.dart').readAsStringSync().contains('Alarm.resync()'), isTrue);
  });

  test('スヌーズは無い: 止めるだけ(取り違えが起きない)', () {
    final svc = _read('java/com/toriscollection/toris_app/BirdAlarmService.java');
    expect(RegExp('snooze', caseSensitive: false).hasMatch(svc + sched + channel), isFalse);
  });
}
