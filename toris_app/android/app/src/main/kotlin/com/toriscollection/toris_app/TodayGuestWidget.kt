package com.toriscollection.toris_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.widget.RemoteViews
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * ホームの「今日の来客」ウィジェット(issue #55)。静止画(ちびドット)+見出し+種名+一文。
 *
 * - **何を出すかは Dart が決める**(`lib/garden/home_widget.dart`)。ここは受け取って描くだけ。
 *   言葉もすべて Dart から渡る(ここに文言を持たない=言語の二重管理をしない)。
 * - **更新は2つだけ**: (1) アプリが来訪を反映したとき(channel `update`)
 *   (2) 日付が変わったとき(DATE_CHANGED / TIME_SET / TIMEZONE_CHANGED)。
 *   `updatePeriodMillis=0`・Worker・常駐なし。日付が変わったら、保存してある文言のうち
 *   「きのうまでの来客」用の見出しに切り替えるだけ(来客そのものは変えない。罰しない)。
 * - 絵は APK の `flutter_assets/assets/sprites/chibi/<id>.png`(全43種)を先に読み、無ければ
 *   `sprites/<id>.png`、それも無ければその鳥の色の小鳥を描く。整数倍(補間なし)。新しい絵は作らない。
 * - タップで MainActivity(庭)を開く。
 */
class TodayGuestWidget : AppWidgetProvider() {

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) mgr.updateAppWidget(id, build(ctx))
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        when (intent.action) {
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> refresh(ctx)
        }
    }

    companion object {
        const val CHANNEL = "toris/home_widget"
        private const val PREFS = "toris_home_widget"

        private fun today(): String =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        /** 全ウィジェットを、保存してある内容で描き直す。置かれていなければ何もしない。 */
        fun refresh(ctx: Context) {
            val mgr = AppWidgetManager.getInstance(ctx)
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, TodayGuestWidget::class.java))
            if (ids.isEmpty()) return
            val views = build(ctx)
            for (id in ids) mgr.updateAppWidget(id, views)
        }

        private fun build(ctx: Context): RemoteViews {
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(ctx.packageName, R.layout.widget_today_guest)
            val bird = p.getString("birdId", null)
            val sameDay = p.getString("day", null) == today()
            val title = if (bird == null) p.getString("titleEmpty", "") else
                if (sameDay) p.getString("title", "") else p.getString("titleEarlier", "")
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_name, if (bird == null) "" else p.getString("name", ""))
            views.setTextViewText(R.id.widget_line,
                if (bird == null) p.getString("emptyLine", "") else p.getString("line", ""))
            // 絵の順: ちびドット(chibi/)→ 64px のドット絵 → その鳥の色の小鳥(代役)。
            // 鳥が決まっているのに絵が出ない種を作らない(ランチャーアイコンは出さない)。
            val bmp = if (bird == null) null
                else (chibi(ctx, bird) ?: sprite(ctx, bird)
                    ?: fallbackBird(p.getString("color", null)))
            if (bmp != null) views.setImageViewBitmap(R.id.widget_bird, bmp)
            else views.setImageViewResource(R.id.widget_bird, R.mipmap.ic_launcher)

            val open = Intent(ctx, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    ctx, 5501, open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            return views
        }

        /**
         * ちびドット(`flutter_assets/assets/sprites/chibi/<id>.png`。18〜25 ドット幅)。
         * 長辺が 256px に収まる最大の整数倍に拡大する(補間なし=ドットのまま)。
         */
        private fun chibi(ctx: Context, id: String): Bitmap? {
            if (!Regex("^[a-z0-9_]+$").matches(id)) return null
            return try {
                ctx.assets.open("flutter_assets/assets/sprites/chibi/$id.png").use { s ->
                    val src = BitmapFactory.decodeStream(s) ?: return null
                    val k = maxOf(1, 256 / maxOf(src.width, src.height))
                    Bitmap.createScaledBitmap(src, src.width * k, src.height * k, false)
                }
            } catch (e: Exception) {
                null
            }
        }

        /** 絵がどこにも無いときの代役。その鳥の色の小鳥(`lib/ui/bird_mark.dart` と同じかたち)。 */
        private fun fallbackBird(hex: String?): Bitmap {
            val c = try {
                if (hex != null && hex.length == 7 && hex[0] == '#')
                    Color.parseColor(hex) else Color.parseColor("#8A9A7B")
            } catch (e: Exception) {
                Color.parseColor("#8A9A7B")
            }
            val n = 256
            val w = n.toFloat()
            val bmp = Bitmap.createBitmap(n, n, Bitmap.Config.ARGB_8888)
            val cv = Canvas(bmp)
            val body = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = c }
            cv.drawOval(RectF(w * 0.14f, w * 0.34f, w * 0.74f, w * 0.80f), body)
            cv.drawCircle(w * 0.66f, w * 0.34f, w * 0.20f, body)
            cv.drawPath(Path().apply {
                moveTo(w * 0.20f, w * 0.52f); lineTo(w * 0.02f, w * 0.44f)
                lineTo(w * 0.18f, w * 0.70f); close()
            }, body)
            cv.drawPath(Path().apply {
                moveTo(w * 0.84f, w * 0.32f); lineTo(w * 0.99f, w * 0.37f)
                lineTo(w * 0.84f, w * 0.42f); close()
            }, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#C98A3C") })
            cv.drawCircle(w * 0.72f, w * 0.30f, w * 0.045f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
            cv.drawCircle(w * 0.73f, w * 0.30f, w * 0.025f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#2A2A2A") })
            val leg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#7A6A50"); strokeWidth = w * 0.05f
                strokeCap = Paint.Cap.ROUND
            }
            cv.drawLine(w * 0.38f, w * 0.78f, w * 0.38f, w * 0.93f, leg)
            cv.drawLine(w * 0.52f, w * 0.78f, w * 0.52f, w * 0.93f, leg)
            return bmp
        }

        /** 英数字と _ だけの鍵だけ受ける(パス操作を防ぐ)。 */
        private fun sprite(ctx: Context, id: String): Bitmap? {
            if (!Regex("^[a-z0-9_]+$").matches(id)) return null
            return try {
                ctx.assets.open("flutter_assets/assets/sprites/$id.png").use { s ->
                    val src = BitmapFactory.decodeStream(s) ?: return null
                    // 64px → 256px(4倍)。補間しない=ドットのまま。
                    Bitmap.createScaledBitmap(src, src.width * 4, src.height * 4, false)
                }
            } catch (e: Exception) {
                null
            }
        }

        fun handle(ctx: Context, call: MethodCall, result: MethodChannel.Result) {
            when (call.method) {
                "update" -> {
                    val e = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    val bird = call.argument<String>("birdId")
                    if (bird == null) e.remove("birdId") else e.putString("birdId", bird)
                    for (k in listOf("color", "name", "line", "title", "titleEarlier",
                        "titleEmpty", "emptyLine")) {
                        e.putString(k, call.argument<String>(k) ?: "")
                    }
                    // 日付は端末側で刻む(Dart と端末の日付の食い違いを避ける)。
                    e.putString("day", today())
                    e.apply()
                    refresh(ctx)
                    result.success(null)
                }
                "isPlaced" -> {
                    val mgr = AppWidgetManager.getInstance(ctx)
                    result.success(mgr.getAppWidgetIds(
                        ComponentName(ctx, TodayGuestWidget::class.java)).isNotEmpty())
                }
                else -> result.notImplemented()
            }
        }
    }
}
