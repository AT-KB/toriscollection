/// アプリの画面の下のタブ(行き先)。
///
/// ## なぜ要るか(2026-12-23 監査)
/// リリースノート案に「タブを3つ(庭・図鑑・音)にまとめました」/ "Three tabs: Garden, Guide, Sounds" とある
/// (2026-11-17 シンプル化。`main.dart` の `HomeShell`)。検査が無い主張は外に出さない(`06_監査.md` §4)ので、
/// アプリそのもの(`main.dart` の `TorisApp`)を建てて、下の行き先がちょうど3つで、名前がこの3つであることを見る。
/// 名前は辞書(`i18n.dart`)から出る(`t('Garden')` → 庭、`t('Guide')` → 図鑑、`t('Sounds')` → 音)。
///
/// 主張台帳がこのテスト名を引く。**名前は1つの文字列のまま**にする(つなぐと監査が前半しか読まない)。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toris_app/i18n.dart';
import 'package:toris_app/main.dart';

const _adsChannel = 'plugins.flutter.io/google_mobile_ads';

/// 端末とつなぐ口(ラジオ・新しい鳥の知らせ・目覚まし・広告)を、何もしない形にする(`met_reveal_test.dart` と同じ)。
void _mockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('toris/radio'), (c) async => true);
  m.setMockMethodCallHandler(const MethodChannel('toris/new_bird'), (c) async => null);
  m.setMockMethodCallHandler(const MethodChannel('toris/alarm'), (c) async => null);
  m.setMockMessageHandler(_adsChannel,
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null));
}

void _unmockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['toris/radio', 'toris/new_bird', 'toris/alarm']) {
    m.setMockMethodCallHandler(MethodChannel(n), null);
  }
  m.setMockMessageHandler(_adsChannel, null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(_mockChannels);
  tearDown(() {
    _unmockChannels();
    L10n.lang.value = Lang.en;
  });

  testWidgets('タブは3つ(庭・図鑑・音)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    L10n.lang.value = Lang.en;
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);

    // 辞書で、画面に出る名前を先に確かめる(期待値は辞書の中身と同じ)。
    expect(L10n.dictionary['Garden'], '庭');
    expect(L10n.dictionary['Guide'], '図鑑');
    expect(L10n.dictionary['Sounds'], '音');

    await tester.pumpWidget(const TorisApp());
    await tester.pump();

    final bar = find.byType(NavigationBar);
    expect(bar, findsOneWidget, reason: '画面の下にタブが無い');
    List<String> labels() => [
          for (final d in tester.widget<NavigationBar>(bar).destinations)
            (d as NavigationDestination).label,
        ];
    void shown(List<String> want) {
      expect(tester.widget<NavigationBar>(bar).destinations.length, 3, reason: '行き先がちょうど3つでない');
      expect(labels(), want);
      // 名前は画面の上(タブの中)にも、そのとおりに出ている。
      for (final l in want) {
        expect(find.descendant(of: bar, matching: find.text(l)), findsOneWidget, reason: l);
      }
    }

    // 英語(既定)。
    shown(const ['Garden', 'Guide', 'Sounds']);
    expect(labels(), [t('Garden'), t('Guide'), t('Sounds')]);

    // 日本語に切り替えると、同じ3つが日本語で出る(タブの名前は言語で変わる。const ではない)。
    L10n.lang.value = Lang.ja;
    await tester.pump();
    shown(const ['庭', '図鑑', '音']);
    expect(labels(), [t('Garden'), t('Guide'), t('Sounds')]);

    // 片づけ(庭の画面が読み込みの途中でも、後に残さない)。
    L10n.lang.value = Lang.en;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
