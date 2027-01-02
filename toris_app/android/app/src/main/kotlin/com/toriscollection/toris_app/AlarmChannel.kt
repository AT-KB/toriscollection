package com.toriscollection.toris_app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 目覚ましの設定を Flutter 側から呼ぶための窓口。
 *
 * Capacitor 版の `BirdAlarmBridge`(@JavascriptInterface)を置き換えたもの。
 * **やることは同じ**で、入口が WebView の JavaScript から MethodChannel に
 * 変わっただけ。鳴らす本体(BirdAlarmService / BirdAlarmSounds /
 * BirdAlarmReceiver)は Capacitor に依存していなかったので、そのまま移してある。
 *
 * 設計上の要点(Capacitor 版から引き継ぐ):
 *  - **サーバーに一切依存しない。** 音は APK 同梱。朝いちばんに Render の
 *    コールドスタート(実測22.7秒)を待つわけにはいかない。
 *  - Doze(省電力)に入っていても鳴らすため `setExactAndAllowWhileIdle` を使う。
 *    通常の `set()` だと端末が眠っている間にまとめられ、時刻がずれる。
 *  - Android 12+ で「正確なアラーム」が未許可なら `false` を返し、
 *    呼び出し側が設定画面へ案内できるようにする。
 */
class AlarmChannel(private val activity: Activity) {

    companion object {
        const val CHANNEL = "toris/alarm"
        private const val REQUEST_CODE = 8101
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "set" -> {
                val hour = call.argument<Int>("hour") ?: 7
                val minute = call.argument<Int>("minute") ?: 0
                val first = call.argument<String>("first")
                val met = call.argument<String>("met")
                result.success(setAlarm(hour, minute, first, met))
            }
            "cancel" -> {
                cancelAlarm()
                result.success(true)
            }
            "get" -> result.success(getAlarm())
            // アプリを開いたとき、保存済みの設定で登録し直す(強制停止・許可の変更のあとの取りこぼし防止)。
            "resync" -> result.success(AlarmScheduler.scheduleNext(activity))
            "getPrelude" -> result.success(AlarmScheduler.prelude(activity))
            "setPrelude" -> {
                AlarmScheduler.setPrelude(activity, call.argument<String>("key") ?: "lake")
                result.success(true)
            }
            "canScheduleExact" -> result.success(canScheduleExact())
            "requestNotificationPermission" -> {
                requestNotificationPermission()
                result.success(null)
            }
            "hasNotificationPermission" -> result.success(hasNotificationPermission())
            "isRinging" -> result.success(BirdAlarmService.RINGING)
            // いま鳴いている鳥(鳴き始めた順)。画面が名前を光らせるのに使う。
            "ringingBirds" -> result.success(BirdAlarmService.SINGING.toList())
            // 鳥の声で止めた朝の件数と最初の記録日(issue #148)。読むだけ。
            "stoppedMornings" -> result.success(AlarmScheduler.stoppedMornings(activity))
            // 最後に止めた朝に鳴っていた鳥(issue #211)。読むだけ。
            "stoppedBirds" -> result.success(AlarmScheduler.stoppedBirds(activity))
            "stopRinging" -> {
                stopRinging()
                result.success(true)
            }
            // 鳴らない条件の点検(issue #73)。電池の最適化から外れているか。画面が「鳴らないかも」を出すのに使う。
            "batteryUnrestricted" -> result.success(batteryUnrestricted())
            "openBatterySettings" -> {
                openBatterySettings()
                result.success(null)
            }
            "openExactAlarmSettings" -> {
                openExactAlarmSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** @return 実際に設定できたら true。正確なアラームが未許可なら false。
     *  登録の本体は `AlarmScheduler`(鳴ったあと・再起動のあとも同じ処理で登録し直す)。 */
    private fun setAlarm(hour: Int, minute: Int, first: String?, met: String?): Boolean =
        AlarmScheduler.set(activity, hour, minute, first, met)

    private fun cancelAlarm() = AlarmScheduler.cancel(activity)

    /** 現在の設定。画面に出すために返す。 */
    private fun getAlarm(): Map<String, Any?> = AlarmScheduler.get(activity)

    /**
     * 通知の許可があるか(Android 13+)。
     *
     * 2026-08-13 実機で発覚: 未許可のままだと `importance=NONE` になり、
     * 鳴っている最中の通知が出ない = **止める手立てが画面に出ない**。
     * 音自体は鳴るが、ユーザーから見れば「止められない目覚まし」になる。
     */
    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return activity.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (hasNotificationPermission()) return
        activity.requestPermissions(
            arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE
        )
    }

    /**
     * 鳴っているアラームを止める。
     *
     * 2026-08-13: 通知が拒否されていると「止める」がどこにも出ず、端末を再起動する
     * しかなくなる(実際に起きた)。画面からも止められる道を必ず用意する。
     */
    private fun stopRinging() {
        val i = Intent(activity, BirdAlarmService::class.java)
            .setAction(BirdAlarmService.ACTION_STOP)
        activity.startService(i)
    }

    private fun canScheduleExact(): Boolean = AlarmScheduler.canScheduleExact(activity)

    /**
     * 電池の最適化の対象から外れているか(Android 6+)。
     * 対象のままだと、端末によっては(特に省電力が強いメーカーの端末で)、
     * アプリが長く使われていないときに予約が遅れる・消えることがある。
     * 外れていなくても `setExactAndAllowWhileIdle` で鳴るのが普通なので、
     * 画面では**「鳴らないかも」の目安**として言う(断言しない)。
     */
    private fun batteryUnrestricted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = activity.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
        return pm.isIgnoringBatteryOptimizations(activity.packageName)
    }

    /**
     * 電池の最適化の一覧を開く。
     * ⚠️ `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`(その場で許可を求める)は Play の規約で
     * 使える用途が限られるので使わない。一覧を開いて、本人に選んでもらう。
     */
    private fun openBatterySettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            activity.startActivity(i)
        } catch (_: Exception) {
        }
    }

    /** 「正確なアラーム」の許可設定画面を開く(Android 12+ で拒否されている場合)。 */
    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val i = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
            data = Uri.parse("package:${activity.packageName}")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            activity.startActivity(i)
        } catch (_: Exception) {
        }
    }

}
