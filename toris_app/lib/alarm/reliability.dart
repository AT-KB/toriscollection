/// 目覚ましの信頼性パック(issue #73)。**鳴らない条件**を、設定画面で分かるようにする。
///
/// 報酬より信頼性が先。ここは「鳴らないかも」を**先に**知らせるだけで、採点も叱りもしない。
/// 断言できないものは断言しない(電池の最適化は「目安」)。
///
/// 点検する条件(Android):
///  1. 正確なアラームの許可(Android 12+)。無いと時刻がずれる(`AlarmScheduler.canScheduleExact`)。
///  2. 通知の許可(Android 13+)。無いと鳴っている間の「止める」が出ない(音は鳴る)。
///  3. 電池の最適化。対象のままだと、端末によっては予約が遅れる・消える(目安)。
/// 知っておくとよいこと(画面の文言。アプリでは検出できない):
///  - 「強制停止」すると、次にアプリを開くまで予約が消える(Android の仕様)。
///  - 再起動・時刻や時間帯の変更のあとは、自動で登録し直す(`AlarmRestoreReceiver`)。
///  - 音はアラームの音量で鳴り、とても小さいとき(最大の3分の1未満)は半分に上げる(`BirdAlarmService`)。サイレントでも鳴る。
library;

import '../i18n.dart';

enum AlarmIssue { exactAlarm, notifications, battery }

/// いま「鳴らないかも」の条件。問題が無ければ空。順は重い順(時刻 → 止め方 → 目安)。
List<AlarmIssue> alarmIssues({
  required bool exactAllowed,
  required bool notifyAllowed,
  required bool batteryUnrestricted,
}) =>
    [
      if (!exactAllowed) AlarmIssue.exactAlarm,
      if (!notifyAllowed) AlarmIssue.notifications,
      if (!batteryUnrestricted) AlarmIssue.battery,
    ];

String issueTitle(AlarmIssue i) {
  switch (i) {
    case AlarmIssue.exactAlarm:
      return L10n.lang.value == Lang.ja ? '正確な時刻の許可がありません' : 'Exact timing is not allowed';
    case AlarmIssue.notifications:
      return L10n.lang.value == Lang.ja ? '通知がオフです' : 'Notifications are off';
    case AlarmIssue.battery:
      return L10n.lang.value == Lang.ja ? '電池の最適化の対象です(目安)' : 'Battery optimization is on (a hint)';
  }
}

String issueBody(AlarmIssue i) {
  switch (i) {
    case AlarmIssue.exactAlarm:
      return L10n.lang.value == Lang.ja
          ? '眠っている間に、時刻がずれることがあります。'
          : 'The time can drift while your phone sleeps.';
    case AlarmIssue.notifications:
      return L10n.lang.value == Lang.ja
          ? '音は鳴ります。止めるときは、この画面の「止める」から。'
          : 'It still rings. Stop it from the button on this screen.';
    case AlarmIssue.battery:
      return L10n.lang.value == Lang.ja
          ? '端末によっては、省電力のために予約が遅れることがあります。外すと安心です。'
          : 'On some phones, power saving can delay the alarm. Turning it off is safer.';
  }
}

/// 「知っておくと安心」の3行(検出できないこと・仕組み)。
List<String> reliabilityNotes() {
  return L10n.lang.value == Lang.ja
      ? const [
          'アプリを「強制停止」すると、次に開くまで予約が消えます。前の晩は、そのままにしておくと安心です。',
          '再起動や時刻の変更のあとは、自動で登録し直します。',
          'サイレントでも、アラームの音量で鳴ります(とても小さいときは半分に上げます)。',
        ]
      : const [
          'Force-stopping the app clears the alarm until you open it again. Leave it be overnight.',
          'After a restart or a clock change, the alarm is set again automatically.',
          'It rings on the alarm volume even in silent mode (raised to half if it is very low).',
        ];
}
