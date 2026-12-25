/// 庭から「朝の目覚まし」「夜の寝落ち」へ行ける、いつもそこにある入口(issue #55)。
///
/// 前は、目覚ましは音タブの奥、寝落ちは夜に一度だけ出る一言でしか見つからなかった。
/// 日常の儀式 — **朝は庭の来客の声で起き、夜は庭の声で眠る** — に気づけるよう、
/// 庭の下にひっそり置く。
///
/// 守ること:
///  - **押さなくても何も起きない。** 通知・バッジ・赤丸・連続日数は出さない(原則1・2)。
///  - 目覚ましは最初の3羽で今日から使える。寝落ちは**会えた鳥の声**を流すので、
///    会えた鳥がいるときだけ出す(鳴らす鳥がいないラジオへ誘わない)。
///  - 権限の話はここではしない(目覚ましの画面で、セットしたときに、任意として案内する)。
library;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../ui/theme.dart';
import 'garden_state.dart';

class RitualDoor extends StatelessWidget {
  final Garden g;
  final VoidCallback? onOpenAlarm;
  final VoidCallback? onOpenRadio;
  const RitualDoor({
    super.key,
    required this.g,
    this.onOpenAlarm,
    this.onOpenRadio,
  });

  /// 出す入口。朝(目覚ましの入口があれば)・夜(会えた鳥がいて、ラジオの入口があれば)。
  @visibleForTesting
  static ({bool morning, bool night}) doors({
    required bool hasMet,
    required bool alarmWired,
    required bool radioWired,
  }) => (morning: alarmWired, night: hasMet && radioWired);

  @override
  Widget build(BuildContext context) {
    final d = doors(
      hasMet: g.observed.isNotEmpty,
      alarmWired: onOpenAlarm != null,
      radioWired: onOpenRadio != null,
    );
    if (!d.morning && !d.night) return const SizedBox.shrink();
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          if (d.morning)
            ListTile(
              key: const ValueKey('ritual_morning'),
              title: Text(
                t('🌅 Mornings, with your visitors'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: kInk,
                ),
              ),
              subtitle: Text(
                t('Wake to the birds that came by. Whenever you like.'),
                style: const TextStyle(fontSize: 13, color: kSub),
              ),
              trailing: const Icon(Icons.chevron_right, color: kSub),
              onTap: onOpenAlarm,
            ),
          if (d.morning && d.night) const Divider(height: 1),
          if (d.night)
            ListTile(
              key: const ValueKey('ritual_night'),
              title: Text(
                t('🌙 Nights, with your garden'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: kInk,
                ),
              ),
              subtitle: Text(
                t('Play the birds you met, with a soft sleep timer.'),
                style: const TextStyle(fontSize: 13, color: kSub),
              ),
              trailing: const Icon(Icons.chevron_right, color: kSub),
              onTap: onOpenRadio,
            ),
        ],
      ),
    );
  }
}
