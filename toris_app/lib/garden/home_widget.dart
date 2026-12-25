/// ホームの「今日の来客」ウィジェット(issue #55)。
///
/// 何を出すかをここで決め、Android(`TodayGuestWidget.kt`)に渡す。ネイティブは描くだけ。
///
/// 守ること:
///  - **出すのは、図鑑に載っている鳥で、いま庭にいる(または今回来た)鳥だけ。**
///    会ったことのない鳥の名前も絵も出さない(原則4)。一文は鳥のデータの説明の一文目
///    (`birdCharm`)。恣意的な「なぜ来たか」は足さない。
///  - **更新は、アプリが来訪を反映したとき(内容が変わったときだけ)と日付が変わったときだけ。**
///    定期更新・常駐は無い(電池)。日付が変わると見出しが「さいごに来た子」に変わるだけで、
///    来客は消さない(罰しない)。誰も来ていない日も、やさしい一文を出すだけ。
///  - 通知ではない。許可は要らない。置くかどうかは本人が決める(置かせようと急かさない)。
library;

import 'package:flutter/services.dart';

import '../i18n.dart';
import 'arrival_beats.dart' show birdCharm;
import 'garden_state.dart';

/// ウィジェットに渡す中身。`birdId == null` は「まだ誰も来ていない」。
class TodayGuest {
  final String? birdId;
  final String name;
  final String line;
  const TodayGuest(this.birdId, this.name, this.line);
}

/// 今日の来客を選ぶ。図鑑に載っている鳥のうち、今回来た鳥(最後に来た順の最後)→
/// いま庭にいる鳥(最後)の順。どちらも無ければ null。
String? pickTodayGuest(Garden g) {
  // 推し(issue #61)が今回来た・いま庭にいるなら、その子を。来訪の中身は変えない(見せる子を選ぶだけ)。
  final fav = g.favorite;
  if (fav != null &&
      g.discovered.contains(fav) &&
      g.data.birds.containsKey(fav) &&
      (g.lastArrivals.contains(fav) || g.visiting.contains(fav))) {
    return fav;
  }
  for (final list in [g.lastArrivals, g.visiting]) {
    for (final id in list.reversed) {
      if (g.discovered.contains(id) && g.data.birds.containsKey(id)) return id;
    }
  }
  return null;
}

TodayGuest todayGuestFor(Garden g) {
  final id = pickTodayGuest(g);
  if (id == null) return const TodayGuest(null, '', '');
  final ja = L10n.lang.value == Lang.ja;
  final line =
      birdCharm(g, id) ?? (ja ? 'いま、庭にいます。' : 'Is in your garden right now.');
  return TodayGuest(id, g.labelFor(id), line);
}

class HomeWidget {
  static const _ch = MethodChannel('toris/home_widget');

  /// 最後に渡した中身。同じなら渡さない(余計に描き直さない)。
  static String? _last;

  /// 内容が変わったときだけネイティブに渡す。ウィジェットが無い端末・テストでは何もしない。
  static Future<void> sync(Garden g) async {
    final guest = todayGuestFor(g);
    final isFav = guest.birdId != null && guest.birdId == g.favorite;
    final args = <String, String?>{
      'birdId': guest.birdId,
      'color': guest.birdId == null
          ? null
          : (g.data.birds[guest.birdId] as Map?)?['color'] as String?,
      'name': guest.name,
      'line': guest.line,
      // 見出し: 推しが出ているときだけ、推しの言い方に(ネイティブは鍵を選ぶだけ)。
      'title': isFav ? t('Your favorite is here') : t("Today's visitor"),
      'titleEarlier': isFav ? t('Your favorite, last to visit') : t('Last to visit'),
      'titleEmpty': t('Your garden'),
      'emptyLine': t('Open to see who has come by.'),
    };
    final sig = args.values.join('\u0001');
    if (sig == _last) return;
    try {
      await _ch.invokeMethod<void>('update', args);
      _last = sig;
    } on MissingPluginException {
      // テストや他の環境では何もしない。
    } on PlatformException {
      // 描けなくても庭は困らない。
    }
  }
}
