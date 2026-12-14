/// 画面の向き(CEO 2026-12-06「基本縦向きで運用することね」)。
///
/// アプリは**縦だけ**。端末を横にしてもアプリは縦のまま(前は横になり、庭の絵の上の方しか
/// 見えなかった。PJ管理部長が Pixel 6a で確認)。端末の自動回転の設定は変えない(アプリの中だけ)。
///
/// Android では `AndroidManifest.xml` の MainActivity の `android:screenOrientation="portrait"` が本体。
/// Flutter が動き出す前の起動画面から縦で、目覚まし・新しい鳥の知らせ・ラジオの知らせから開いたときも
/// 同じ MainActivity なので縦のまま(アクティビティは1つだけ)。ここでは Flutter の側からも同じことを
/// 言っておく(マニフェストの効かない所のため。`main()` が [lockPortrait] を呼ぶ)。
library;

import 'package:flutter/services.dart';

/// アプリが許す向き。縦(上が上)だけ。
const List<DeviceOrientation> kAppOrientations = [DeviceOrientation.portraitUp];

/// アプリを縦に固定する(`main()` の最初に呼ぶ)。失敗しても投げない — マニフェストが縦に固定している。
Future<void> lockPortrait() async {
  try {
    await SystemChrome.setPreferredOrientations(kAppOrientations);
  } catch (_) {
    // 口の無い環境では何もしない。
  }
}
