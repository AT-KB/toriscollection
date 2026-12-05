/// 耳を澄ます(出会いの儀式)の始まりと終わりの決まり(2026-12-03)。
///
/// 企画部の案 §11-1: 耳を澄ましている途中で端末の画面が消えると、アプリが前面から
/// 外れて儀式が止まり、会えたかどうかに関係なくその顔ぶれを「もう耳を澄ませた」
/// (`ritualDoneFor`)にしていた。直したこと:
///  1. 耳を澄ましている間(最長120秒)だけ画面を点けたままにする(`RadioChannel.kt`
///     の keepScreenOn。始まりで点け、**どの終わり方でも**外す)。
///  2. 誰にも会えないままアプリが前面から外れて止まった回は、ritualDoneFor を置かない。
///
/// 庭の画面そのものでの配線は `listening_page_test.dart` が見る。
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/garden/listening.dart';
import 'package:toris_app/radio/sleep_mode.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ritualDoneFor を置くか(止まり方ごと)', () {
    test('記録する回: 120秒・「もういい」は、会えても会えなくても置く', () {
      for (final metAny in [true, false]) {
        expect(
            marksRitualDone(
                counts: true, how: RitualStop.timedOut, metAny: metAny),
            isTrue);
        expect(
            marksRitualDone(
                counts: true, how: RitualStop.userStopped, metAny: metAny),
            isTrue);
      }
    });

    test('記録する回: アプリが前面から外れた — 会えていれば置き、会えていなければ置かない', () {
      expect(
          marksRitualDone(
              counts: true, how: RitualStop.leftApp, metAny: true),
          isTrue,
          reason: '会えた回は、水増しさせない決まりのまま置く');
      expect(
          marksRitualDone(
              counts: true, how: RitualStop.leftApp, metAny: false),
          isFalse,
          reason: '誰にも会えないまま画面が消えた回は置かない(やり直せば記録される)');
    });

    test('記録しない回(同じ顔ぶれに二度目)は、どの止まり方でも何も置かない', () {
      for (final how in RitualStop.values) {
        for (final metAny in [true, false]) {
          expect(marksRitualDone(counts: false, how: how, metAny: metAny),
              isFalse,
              reason: '$how metAny=$metAny');
        }
      }
    });
  });

  group('画面を点けたままにする口(ScreenAwake)', () {
    test('始まりで点け、終わりで外す。二度呼んでも二度は送らない', () {
      final sent = <bool>[];
      final a = ScreenAwake(keepScreenOn: (on) async => sent.add(on));
      expect(a.held, isFalse);
      a.hold();
      a.hold();
      expect(sent, [true]);
      expect(a.held, isTrue);
      a.release();
      a.release();
      expect(sent, [true, false]);
      expect(a.held, isFalse);
      // 点けていないのに外しても何も送らない(終わり方が重なっても安全)。
      final b = ScreenAwake(keepScreenOn: (on) async => sent.add(on));
      b.release();
      expect(sent, [true, false]);
    });

    test('ネイティブの口が失敗しても落ちない(儀式を止めない)', () async {
      final a = ScreenAwake(keepScreenOn: (on) async => throw Exception('no'));
      a.hold();
      a.release();
      final b = ScreenAwake(keepScreenOn: (on) => throw Exception('sync'));
      b.hold();
      b.release();
      // 失敗した Future を捨てたことで、試験の終わりに未処理のエラーが出ないこと。
      await Future<void>.delayed(Duration.zero);
    });

    test('既定では RadioChannel(toris/radio)の keepScreenOn を on: true / false で呼ぶ',
        () async {
      const ch = MethodChannel('toris/radio');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (c) async {
        calls.add(c);
        return true;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null));

      final a = ScreenAwake();
      a.hold();
      await Future<void>.delayed(Duration.zero);
      a.release();
      await Future<void>.delayed(Duration.zero);
      expect([for (final c in calls) c.method], ['keepScreenOn', 'keepScreenOn']);
      expect(calls[0].arguments, {'on': true});
      expect(calls[1].arguments, {'on': false});

      // 呼び口そのもの(睡眠モードと同じチャネル)。
      calls.clear();
      await RadioNative.keepScreenOn(true);
      expect(calls.single.method, 'keepScreenOn');
      expect(calls.single.arguments, {'on': true});
    });

    test('ネイティブの口が無い環境(試験・iOS)でも落ちない', () async {
      // ハンドラを付けない = MissingPluginException。捨てられること。
      final a = ScreenAwake();
      a.hold();
      a.release();
      await Future<void>.delayed(Duration.zero);
    });
  });
}
