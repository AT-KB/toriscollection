/// 新しい鳥の知らせを、端末に予約する・取り消す(機能の戦略 F4、CEO 2026-11-18)。
///
/// 何を知らせるかは `Garden.planNewBirdNotice` が**本物の計算で**決める。
/// ここは、その時刻に通知を出すよう Android に頼むだけ
/// (`NewBirdNotifier.kt`。inexact な AlarmManager なので特別な権限は要らない)。
library;

import 'package:flutter/services.dart';

import '../i18n.dart';
import 'garden_state.dart';

class NewBirdNotifier {
  static const _ch = MethodChannel('toris/new_bird');

  /// [n] の時刻に「◯◯が来ていました」を出す。前の予約は置き換わる。
  static Future<void> schedule(Garden g, NewBirdNotice n) async {
    final name = nameOf(g.data.birds[n.birdId], n.birdId);
    try {
      await _ch.invokeMethod<void>('schedule', {
        'atMillis': n.notifyAt.millisecondsSinceEpoch,
        'title': t('A new bird'),
        'body': newBirdNoticeBody(name),
        'channelName': t('New birds'),
      });
    } on MissingPluginException {
      // テストや他の環境では何もしない。
    } on PlatformException {
      // 予約できなくても庭は困らない(知らせが出ないだけ)。
    }
  }

  /// 予約と、出ている知らせを取り消す。開いたらまず呼ぶ。
  static Future<void> cancel() async {
    try {
      await _ch.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // 同上
    } on PlatformException {
      // 同上
    }
  }
}
