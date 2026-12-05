package com.toriscollection.toris_app

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 新しい鳥の知らせ(機能の戦略 F4、CEO 2026-11-18)。
 *
 * 何を知らせるかは Dart 側の `Garden.planNewBirdNotice` が本物の計算で決める。
 * ここは、その時刻に1通だけ出すよう AlarmManager に頼む。
 *  - inexact(`setAndAllowWhileIdle`)。正確な時刻の権限は要らない(Play の制限付き権限を使わない)。
 *  - 予約は常に1つ。新しく予約すると前のは置き換わる。開いたら取り消す。
 *  - 通知の権限が無ければ何も出さない。
 */
object NewBirdNotifier {
    const val CHANNEL = "toris/new_bird"
    private const val ACTION = "com.toriscollection.toris_app.NEW_BIRD"
    private const val NOTIF_CHANNEL = "toris_new_bird"
    private const val REQUEST = 4201
    private const val NOTIF_ID = 4201

    fun schedule(ctx: Context, atMillis: Long, title: String, body: String, channelName: String) {
        val am = ctx.getSystemService(AlarmManager::class.java) ?: return
        am.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP, atMillis, pending(ctx, title, body, channelName))
    }

    fun cancel(ctx: Context) {
        ctx.getSystemService(AlarmManager::class.java)?.cancel(pending(ctx, null, null, null))
        ctx.getSystemService(NotificationManager::class.java)?.cancel(NOTIF_ID)
    }

    /** 取り消しにも使うので、extras は一致判定に入らない(action と相手で一致する)。 */
    private fun pending(ctx: Context, title: String?, body: String?, channelName: String?): PendingIntent {
        val i = Intent(ctx, NewBirdReceiver::class.java).setAction(ACTION)
        if (title != null) i.putExtra("title", title)
        if (body != null) i.putExtra("body", body)
        if (channelName != null) i.putExtra("channelName", channelName)
        return PendingIntent.getBroadcast(
            ctx, REQUEST, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun post(ctx: Context, title: String, body: String, channelName: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED) return
        val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(NotificationChannel(
                NOTIF_CHANNEL, channelName, NotificationManager.IMPORTANCE_DEFAULT))
        }
        val open = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(ctx, NOTIF_CHANNEL) else Notification.Builder(ctx)
        val n = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        nm.notify(NOTIF_ID, n)
    }
}

class NewBirdReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        NewBirdNotifier.post(
            context,
            intent.getStringExtra("title") ?: return,
            intent.getStringExtra("body") ?: return,
            intent.getStringExtra("channelName") ?: "New birds")
    }
}

class NewBirdChannel(private val activity: Activity) {
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                val at = (call.argument<Number>("atMillis"))?.toLong()
                val title = call.argument<String>("title")
                val body = call.argument<String>("body")
                val ch = call.argument<String>("channelName") ?: "New birds"
                if (at == null || title == null || body == null) {
                    result.error("bad_args", "atMillis/title/body", null)
                    return
                }
                NewBirdNotifier.schedule(activity, at, title, body, ch)
                result.success(null)
            }
            "cancel" -> {
                NewBirdNotifier.cancel(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
