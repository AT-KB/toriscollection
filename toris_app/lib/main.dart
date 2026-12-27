/// Toris Collection — Flutter 版(移行中)。
///
/// ## なぜ Flutter に移るのか
/// 現行版は Streamlit を WebView で包んだ構成で、**通知・目覚まし・端末連携が
/// 原理的に作れない**。判断の根拠は
/// `toris_collection/docs/team/proposals/2026-08-11_技術方針_Flutter移行の判断.md`。
///
/// ## 守ること
/// - **既定は英語。日本語に切り替えられる**(CEO 2026-10-19「日本語に切り替えって
///   できない?」→「やれ」)。辞書と切替は `i18n.dart`。切替は**全タブの右上**
///   (`ui/lang_button.dart`。CEO 2026-11-03「目立つ場所にしていいよ」)と図鑑の先頭。
///   **画面にある英語そのものが辞書の鍵**で、辞書に無い文言は英語のまま出る。
/// - **文字は少なく、ボタンは大きく**(CEO 2026-08-14)。決めごとは `ui/theme.dart`。
/// - **セーブコードの互換。** 進行データはサーバーに無く、あの文字列としてのみ
///   ユーザーの手元にある(`toris_core` で双方向の一致を確認済み)。
///
/// ## この版で「やめた」機能(CEO 2026-08-14)
/// 季節による絞り込み / 時間帯によるさえずり・地鳴きの出し分け / BGMモード。
/// 簡素化のため移植しない。
///
/// ## パッケージ名について
/// **release = `com.toriscollection.app`**(Play 公開済みと同じ。2026-08-20 に
/// 揃えた。違うと更新として受け付けられない)。開発中のビルドが Play 版を
/// 潰さないよう、**debug だけ `.dev` を足して別パッケージにしてある**
/// (`android/app/build.gradle.kts` の applicationIdSuffix)。
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ads/ads.dart';
import 'credits.dart';
import 'ui/pair_switch.dart';
import 'alarm/alarm.dart' show Alarm;
import 'alarm/alarm_page.dart';
import 'garden/garden_page.dart';
import 'garden/garden_state.dart';
import 'garden/guide_page.dart';
import 'garden/network_page.dart';
import 'i18n.dart';
import 'radio/radio_engine.dart' show loadBirdsData;
import 'radio/radio_page.dart';
import 'ui/orientation.dart';
import 'ui/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // アプリは縦だけ(CEO 2026-12-06「基本縦向きで運用することね」)。本体はマニフェストの
  // android:screenOrientation="portrait"。端末の自動回転の設定は変えない(`ui/orientation.dart`)。
  await lockPortrait();
  // 広告 SDK。失敗しても投げない — 広告が無くてもアプリは全部動く(原則2)。
  await initAds();
  // 覚えていた言語を戻す。**画面を建てる前**に読む(英語で一瞬出てから
  // 日本語に化けるのを避ける)。読めなければ既定の英語のまま。
  await L10n.restore();
  // 目覚ましなど、庭のデータを持たない画面でも和名が引けるように。
  await loadBirdCredits();
  // 本物の写真のクレジット(図鑑・きょうの一羽)。読めなければ写真が出ないだけ。
  await loadPhotoCredits();
  try {
    registerSpeciesNames(await loadBirdsData());
  } catch (_) {
    // 読めなければ英名のまま出る(落ちない)。
  }
  // 目覚ましを保存済みの設定で登録し直す(冪等・常駐処理ではない)。待たない。
  Alarm.resync();
  runApp(const TorisApp());
}

class TorisApp extends StatelessWidget {
  const TorisApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Lang>(
    // 言語が変わったら、画面を丸ごと建て直す。
    valueListenable: L10n.lang,
    builder: (context, lang, child) => MaterialApp(
      // 開発版(.dev)の画面をそのまま宣伝素材に撮れるように、右上の DEBUG 帯を出さない。
      debugShowCheckedModeBanner: false,
      title: 'Toris Collection',
      theme: buildTheme(),
      // Flutter が用意する画面(時刻の選択の「Cancel / OK」など)も、アプリの言語に
      // 合わせる。入れないと、日本語を選んでいても時刻の選択が英語のままだった
      // (2026-11-10 実機)。
      locale: lang == Lang.ja ? const Locale('ja') : const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ja')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // ⚠️ **const を付けない。** const にすると同じインスタンスとみなされ、
      // 親が建て直しても**この下が丸ごと飛ばされる**。実機で「日本語を押しても
      // 画面が英語のまま」になった原因がこれ(2026-10-19)。
      // 毎回新しい widget を作れば、State は保ったまま下まで建て直される。
      home: HomeShell(),
    ),
  );
}

/// 3つのタブ: **庭 / 図鑑 / 音**(2026-11-17 シンプル化)。
///
/// CEO「機能をもっとシンプルにして、コンセプトが強く出るように」。軸は
/// 「植える → 鳥が来る → 本物の声で鳴く」の一本で、ほかはその前後に置く:
///  - 庭: 植える・来る・耳を澄ます(主役。最初に開く)
///  - 図鑑: 来た鳥 / だれが何を食べるか(**なぜ来たか**)
///  - 音: ラジオ / 目覚まし(**集めた声を、夜は眠りに、朝は目覚ましに**)
/// 以前は5つ(ラジオ・庭・図鑑・つながり・目覚まし)が同じ重さで並んでいて、
/// 何のアプリかが3秒で伝わらなかった。まとめた2画面は `PairSwitch` で切り替える。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _garden0 = 0, _sounds = 2;

  /// 最初に開くのは**庭**(2026-11-13 軸)。
  int _index = _garden0;

  /// 図鑑タブ: 0 = 来た鳥, 1 = だれが何を食べるか。
  int _guideSub = 0;

  /// 音タブ: 0 = ラジオ, 1 = 目覚まし。
  int _soundSub = 0;

  /// 庭の状態は全画面で共有する。**会った回数**がラジオ(近さ・群れ)と
  /// 図鑑に効くので、ここを唯一の持ち主にする。
  Garden? _garden;

  @override
  Widget build(BuildContext context) {
    final guideSwitch = PairSwitch(
      labels: [t('Birds that came'), t('Who eats what')],
      selected: _guideSub,
      onChanged: (i) => setState(() => _guideSub = i),
    );
    final soundSwitch = PairSwitch(
      labels: [t('Radio'), t('Wake')],
      selected: _soundSub,
      onChanged: (i) => setState(() => _soundSub = i),
    );
    // ── チュートリアル中は、庭だけ ──
    // 他のタブは押しても反応しない(CEO 2026-08-16「ほか押せない」)。
    // やることが1つに定まるまで、選択肢を出さない。
    final tutorial = _garden?.tutorialRunning ?? false;
    if (tutorial && _index != _garden0) _index = _garden0;
    final shown = tutorial ? _garden0 : _index;

    // IndexedStack にしているのは、タブや切り替えを移ってもラジオを鳴らし続けるため。
    final pages = [
      // 庭のタブが選ばれていない間は、庭の動きを止める(電池の約束 §1-3・D7)。
      // IndexedStack は隠れたタブも作ったまま持つので、ここで知らせる。
      TickerMode(
        enabled: shown == _garden0,
        child: GardenPage(
          onChanged: (g) => setState(() => _garden = g),
          // チュートリアルの最後で「目覚ましをセット」を選んだら、目覚ましへ。
          onOpenAlarm: () => setState(() {
            _index = _sounds;
            _soundSub = 1;
          }),
          // 夜の一言から、ラジオへ(毎日続く仕組み D1)。
          onOpenRadio: () => setState(() {
            _index = _sounds;
            _soundSub = 0;
          }),
        ),
      ),
      IndexedStack(index: _guideSub, children: [
        GuidePage(
          garden: _garden,
          switcher: guideSwitch,
          // 図鑑の「この子の声で起きる」から目覚ましへ(issue #55)。
          onOpenAlarm: () => setState(() {
            _index = _sounds;
            _soundSub = 1;
          }),
        ),
        NetworkPage(garden: _garden, switcher: guideSwitch),
      ]),
      IndexedStack(index: _soundSub, children: [
        RadioPage(
          observed: _garden?.observed ?? const {},
          biomeId: _garden?.biomeId ?? 'charlotte',
          switcher: soundSwitch,
        ),
        // 2羽目・3羽目は**近くで出会った鳥**から選ばれるので、観察の記録を渡す
        // (CEO 2026-08-19)。
        AlarmPage(
          met: (_garden?.observed.keys ?? const <String>[]).toList(),
          switcher: soundSwitch,
          garden: _garden,
          onGardenChanged: () => setState(() {}),
        ),
      ]),
    ];

    return Scaffold(
      body: IndexedStack(index: shown, children: pages),
      bottomNavigationBar: IgnorePointer(
        ignoring: tutorial,
        child: Opacity(
          opacity: tutorial ? 0.35 : 1.0,
          child: NavigationBar(
            selectedIndex: tutorial ? _garden0 : _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            // ⚠️ const を外してある — 名前が言語で変わるため。
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.park_outlined),
                label: t('Garden'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.menu_book_outlined),
                label: t('Guide'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.graphic_eq),
                label: t('Sounds'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
