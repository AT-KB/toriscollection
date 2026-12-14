/// アプリは**縦だけ**(CEO 2026-12-06「基本縦向きで運用することね」)。
///
/// 前は端末を横にするとアプリも横になり、庭の絵の上の方しか見えなかった(PJ管理部長が Pixel 6a で確認)。
/// 端末の自動回転の設定は変えない(アプリの中だけ)。
///
/// 見ること:
///  1. Flutter の側: 許す向きは縦(上が上)だけで、`lockPortrait` がそれを OS に伝える。
///     `main()` は画面を建てる前に `lockPortrait` を呼ぶ。
///  2. Android の側(本体): マニフェストのアクティビティはどれも `android:screenOrientation="portrait"`。
///     目覚まし・新しい鳥の知らせ・ラジオの知らせから開くのも同じ MainActivity なので縦のまま。
///     ほかのマニフェスト(debug・profile)が向きを上書きしない。
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toris_app/ui/orientation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('許す向きは縦(上が上)だけ', () {
    expect(kAppOrientations, [DeviceOrientation.portraitUp]);
  });

  test('lockPortrait は、縦だけを OS に伝える', () async {
    final calls = <MethodCall>[];
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c);
      return null;
    });
    addTearDown(() => m.setMockMethodCallHandler(SystemChannels.platform, null));
    await lockPortrait();
    final set = calls.where((c) => c.method == 'SystemChrome.setPreferredOrientations').toList();
    expect(set, hasLength(1));
    expect(set.single.arguments, ['DeviceOrientation.portraitUp']);
  });

  test('main() は、画面を建てる前に lockPortrait を呼ぶ', () {
    final src = File('lib/main.dart').readAsStringSync();
    final body = src.substring(src.indexOf('void main()'));
    final lock = body.indexOf('await lockPortrait();');
    final run = body.indexOf('runApp(');
    expect(lock, greaterThan(0), reason: 'main() が lockPortrait を呼んでいない');
    expect(lock, lessThan(run), reason: 'runApp のあとで縦にしている');
  });

  test('マニフェスト: アクティビティはどれも縦に固定(目覚まし・知らせから開いても同じ MainActivity)', () {
    final main = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activities = RegExp(r'<activity\b[^>]*>', dotAll: true).allMatches(main).toList();
    expect(activities, hasLength(1), reason: 'アクティビティが増えたら、ここで向きを見直す');
    for (final a in activities) {
      expect(a.group(0), contains('android:name="com.toriscollection.toris_app.MainActivity"'));
      expect(a.group(0), contains('android:screenOrientation="portrait"'),
          reason: 'MainActivity が縦に固定されていない');
    }
    // アクティビティは MainActivity の1つだけなので、知らせ・ラジオの知らせ・ランチャーから
    // 開くのは、どれもこの縦のアクティビティ(ほかを開こうとすると見つからずに落ちる)。
    // debug・profile のマニフェストは向きを上書きしない。
    for (final f in ['debug', 'profile']) {
      final p = File('android/app/src/$f/AndroidManifest.xml');
      if (!p.existsSync()) continue;
      expect(p.readAsStringSync(), isNot(contains('screenOrientation')), reason: '$f が向きを上書きする');
    }
  });
}
