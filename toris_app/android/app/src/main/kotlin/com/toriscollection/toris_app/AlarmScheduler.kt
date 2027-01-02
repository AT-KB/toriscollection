package com.toriscollection.toris_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

/**
 * 目覚ましの登録を1か所にまとめたもの。
 *
 * ## なぜ分けたか(2026-11-08)
 * 前は `AlarmChannel`(画面から呼ぶ窓口)の中だけに登録の処理があった。
 * そのため次の2つの穴があった(HANDOFF_00 §7-3「目覚ましの穴」)。
 *  1. **一度鳴ったら終わり。** 翌日の分を誰も登録しない。
 *  2. **再起動で消える。** Android は再起動で AlarmManager の登録を全部捨てる。
 *
 * 説明戦略(2026-11-08)で、目覚ましを「毎朝アプリに触れる理由」にした。
 * 毎朝鳴らなければ、その戦略が成り立たない。
 * → **鳴ったら翌日の同じ時刻を登録し直す**(`BirdAlarmReceiver`)。
 *   **再起動・アプリ更新・時刻変更のあとも登録し直す**(`AlarmRestoreReceiver`)。
 */
object AlarmScheduler {
    const val PREFS = "toris_alarm"
    const val K_ENABLED = "enabled"
    const val K_HOUR = "hour"
    const val K_MIN = "min"
    const val K_FIRST = "first"
    const val K_MET = "met"

    /** 鳥の前に流れる音(ラジオの環境音のキー)。"none" なら前置きなし。既定は lake。 */
    const val K_PRELUDE = "prelude"
    const val PRELUDE_DEFAULT = "lake"
    private val PRELUDES = setOf("rain", "wind", "stream", "waves", "lake", "fire", "drips", "none")

    @JvmStatic
    fun prelude(ctx: Context): String {
        val v = prefs(ctx).getString(K_PRELUDE, PRELUDE_DEFAULT) ?: PRELUDE_DEFAULT
        return if (v in PRELUDES) v else PRELUDE_DEFAULT
    }

    /** 前置きの音を変える。**登録し直さなくても次の朝から効く**(鳴らすときに読む)。 */
    @JvmStatic
    fun setPrelude(ctx: Context, key: String) {
        if (key in PRELUDES) prefs(ctx).edit().putString(K_PRELUDE, key).apply()
    }

    /**
     * 「鳥の声で止めた朝」の台帳(issue #148)。**止めるボタンを押した日**(yyyy-MM-dd)の集合。
     * 自動停止(約15分)では書かない。同じ日は集合なので何度止めても1朝。
     * 連続・途切れ・起きられなかった日は持たない。保存開始前の朝は数えない。
     * 既存の `m`(Dart 側「たねを渡した日」)とは別物。
     */
    const val K_STOPPED_DAYS = "stopped_days"

    /**
     * 今日を「止めた朝」に1件足す。**例外は全部握りつぶす**(書けなくても止まる)。
     * `apply()` は非同期で、停止をディスク書き込みで待たせない。
     * getStringSet が返す集合は書き換えてはいけないので、必ずコピーしてから足す。
     */
    @JvmStatic
    fun recordStoppedToday(ctx: Context) {
        try {
            val p = prefs(ctx)
            val next = HashSet(p.getStringSet(K_STOPPED_DAYS, emptySet()) ?: emptySet())
            next.add(dayKey(Calendar.getInstance()))
            p.edit().putStringSet(K_STOPPED_DAYS, next).apply()
        } catch (_: Throwable) {
        }
    }

    /**
     * 件数・最初の記録日・**昇順の日付一覧**(`days`、yyyy-MM-dd は文字列順=日付順)。
     * 昇順の N 番目が「N回目に止めた日」(節目の日付の元。issue #154)。読むだけ。
     * 記録なし・読めないときは 0 と null と空(画面を壊さない)。`count`/`first` は従来のまま。
     */
    @JvmStatic
    fun stoppedMornings(ctx: Context): Map<String, Any?> {
        return try {
            val days = prefs(ctx).getStringSet(K_STOPPED_DAYS, emptySet()) ?: emptySet()
            mapOf("count" to days.size, "first" to days.minOrNull(), "days" to days.sorted())
        } catch (_: Throwable) {
            mapOf("count" to 0, "first" to null, "days" to emptyList<String>())
        }
    }

    /**
     * 「止めた朝に実際に鳴いていた鳥」(issue #211)。`yyyy-MM-dd|鳥のキー,鳥のキー` の1本だけ。
     * **最後に止めた朝の分だけ**持つ(上書き)。過去の朝は持たない=さかのぼって写真を作らない。
     * 書くのは、鳴き始めた鳥が**実際にいたとき**だけ(前置きの環境音だけの間に止めたら書かない)。
     * 例外は握りつぶす(書けなくても止まる)。
     */
    const val K_STOPPED_BIRDS = "stopped_birds"

    @JvmStatic
    fun recordStoppedBirds(ctx: Context, birds: List<String>) {
        try {
            val clean = birds.filter { it.isNotEmpty() && !it.contains(',') && !it.contains('|') }
            if (clean.isEmpty()) return
            val v = dayKey(Calendar.getInstance()) + "|" + clean.joinToString(",")
            prefs(ctx).edit().putString(K_STOPPED_BIRDS, v).apply()
        } catch (_: Throwable) {
        }
    }

    /** 最後に止めた朝の日付と鳥。記録なし・壊れた値は day=null・birds=空。読むだけ。 */
    @JvmStatic
    fun stoppedBirds(ctx: Context): Map<String, Any?> {
        return try {
            val raw = prefs(ctx).getString(K_STOPPED_BIRDS, null)
            val i = raw?.indexOf('|') ?: -1
            if (raw == null || i <= 0) {
                mapOf("day" to null, "birds" to emptyList<String>())
            } else {
                mapOf(
                    "day" to raw.substring(0, i),
                    "birds" to raw.substring(i + 1).split(',').filter { it.isNotEmpty() }
                )
            }
        } catch (_: Throwable) {
            mapOf("day" to null, "birds" to emptyList<String>())
        }
    }

    private fun dayKey(c: Calendar): String =
        String.format(
            java.util.Locale.US, "%04d-%02d-%02d",
            c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH)
        )

    private const val REQUEST_CODE = 8101

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** 正確なアラームを登録できるか(Android 12+ は許可が要る)。 */
    @JvmStatic
    fun canScheduleExact(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        return am?.canScheduleExactAlarms() ?: false
    }

    /**
     * 画面から設定する。設定を保存してから登録する。
     *
     * @return **正確な時刻で**登録できたら true。正確なアラームが未許可なら false
     *  (画面が案内を出す)。**false でも、時刻は保存して近似の予約を入れる**(issue #95)。
     *  前は何も予約しないまま false を返していて、画面の「鳴ります。少しずれることが
     *  あります」と食い違っていた。許可を強制せず、鳴らない朝を作らないための代替。
     */
    @JvmStatic
    fun set(ctx: Context, hour: Int, minute: Int, first: String?, met: String?): Boolean {
        prefs(ctx).edit()
            .putBoolean(K_ENABLED, true)
            .putInt(K_HOUR, hour)
            .putInt(K_MIN, minute)
            .putString(K_FIRST, first)
            .putString(K_MET, met)
            .apply()
        return scheduleNext(ctx) && canScheduleExact(ctx)
    }

    /**
     * 保存してある設定で、**次に来るその時刻**を登録する。
     * 鳴ったあと・再起動のあと・アプリを開いたときに呼ぶ。オフなら何もしない。
     * 同じ PendingIntent を上書きするので、何度呼んでも予約は1つ。
     *
     * 正確なアラームが未許可(Android 12+)のときは、`setAndAllowWhileIdle`(近似・Doze 中も鳴る)で
     * 予約する。**何も予約しない、にはしない**(issue #95)。許可が後から出れば、
     * `AlarmRestoreReceiver` が正確な予約に置き換える。
     */
    @JvmStatic
    fun scheduleNext(ctx: Context): Boolean {
        val p = prefs(ctx)
        if (!p.getBoolean(K_ENABLED, false)) return false
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return false

        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, p.getInt(K_HOUR, 7))
            set(Calendar.MINUTE, p.getInt(K_MIN, 0))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            // 指定時刻が既に過ぎていれば翌日。鳴った直後に呼ぶと必ず翌日になる。
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        return try {
            val pi = pendingIntent(ctx, p.getString(K_FIRST, null), p.getString(K_MET, null))
            if (canScheduleExact(ctx)) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
            }
            true
        } catch (e: SecurityException) {
            false
        }
    }

    @JvmStatic
    fun cancel(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        am?.cancel(pendingIntent(ctx, null, null))
        prefs(ctx).edit().putBoolean(K_ENABLED, false).apply()
    }

    /** 画面に出すための今の設定。 */
    @JvmStatic
    fun get(ctx: Context): Map<String, Any?> {
        val p = prefs(ctx)
        return mapOf(
            "enabled" to p.getBoolean(K_ENABLED, false),
            "hour" to p.getInt(K_HOUR, 7),
            "minute" to p.getInt(K_MIN, 0),
            "first" to p.getString(K_FIRST, null),
        )
    }

    /**
     * 1羽目と「出会った鳥」を積んだ PendingIntent。
     *
     * ⚠️ extras は PendingIntent の同一判定に**入らない**ので、cancel 側は
     * null で作っても同じものを指す。
     */
    private fun pendingIntent(ctx: Context, first: String?, met: String?): PendingIntent {
        val i = Intent(ctx, BirdAlarmReceiver::class.java).apply {
            action = BirdAlarmReceiver.ACTION_FIRE
            putExtra(BirdAlarmReceiver.EXTRA_FIRST, first)
            putExtra(BirdAlarmReceiver.EXTRA_MET, met)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(ctx, REQUEST_CODE, i, flags)
    }
}
