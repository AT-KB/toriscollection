/// 外のブラウザで開く。図鑑の外部リンクと、写真の出典(Wikimedia Commons)で共通。
///
/// ⚠️ `canLaunchUrl` の結果だけで諦めない。Android 11 以降は
/// AndroidManifest の `<queries>` に VIEW/https を宣言しないと false が
/// 返り、**押しても無言で何も起きない**(2026-08-19 に実機で発覚)。
/// 宣言は入れたが、ここでも**まず開いてみる**ようにして、同じ抜け方を防ぐ。
library;

import 'package:url_launcher/url_launcher.dart';

Future<void> openOutside(String url) async {
  final u = Uri.parse(url);
  try {
    final ok = await launchUrl(u, mode: LaunchMode.externalApplication);
    if (ok) return;
  } catch (_) {
    // 落ちたら下の道へ
  }
  try {
    if (await canLaunchUrl(u)) {
      await launchUrl(u);
    }
  } catch (_) {
    // 開けなくても、アプリは止めない。
  }
}
