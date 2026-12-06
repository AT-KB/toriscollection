package com.toriscollection.toris_app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.WindowManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * ラジオの「画面を消しても鳴らし続ける」まわりの窓口。
 *
 * 音そのものは Flutter 側(SoLoud)が鳴らす。ここがやるのは3つだけ:
 *   1. 鳴っている間だけフォアグラウンドサービスを立てる(背面で消されないように)
 *   2. 睡眠モードのあいだ画面を暗くする
 *   3. 庭で耳を澄ましている間(最長120秒)だけ、画面を点けたままにする(2026-12-03)
 */
class RadioChannel(private val activity: Activity) {

    companion object {
        const val CHANNEL = "toris/radio"
    }

    /**
     * 耳を澄ましている(出会いの儀式の)間か。UI スレッドでだけ読み書きする。
     *
     * 立っている間は、下の setBrightness が FLAG_KEEP_SCREEN_ON を外さない
     * (ラジオを止めた・睡眠を始めた、で儀式の途中に画面が消えないように)。
     * 儀式は最長120秒で、どの終わり方でも Flutter 側が keepScreenOn(false) を送るので、
     * 睡眠モードの「画面を起こし続けない」は儀式が終われば元どおり効く。
     */
    private var listeningHold = false

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startForeground" -> {
                val i = Intent(activity, RadioService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    activity.startForegroundService(i)
                } else {
                    activity.startService(i)
                }
                result.success(true)
            }
            "stopForeground" -> {
                activity.stopService(Intent(activity, RadioService::class.java))
                result.success(true)
            }
            // 通知の「Stop」が押されたか。Flutter 側が拾って音を止める。
            "stopRequested" -> result.success(RadioService.STOP_REQUESTED)
            "clearStopRequest" -> {
                RadioService.STOP_REQUESTED = false
                result.success(true)
            }
            /**
             * 睡眠モード中の画面の明るさ。
             *
             * `-1` で端末の設定に戻す。0.0 にすると**消灯ではなく最小の明るさ**に
             * なる(Android の仕様)。実際に画面が消えるのは端末のスリープ時間に
             * よるので、こちらからは**画面を起こし続けない**ことが大事
             * (FLAG_KEEP_SCREEN_ON を立てない)。音は上のサービスが守る。
             */
            "setBrightness" -> {
                val v = (call.argument<Double>("value") ?: -1.0).toFloat()
                activity.runOnUiThread {
                    val lp = activity.window.attributes
                    lp.screenBrightness = v
                    activity.window.attributes = lp
                    // 念のため、画面を起こし続ける指定が残っていたら外す。
                    // ただし**耳を澄ましている間は外さない**(儀式の終わりで外れる)。
                    if (!listeningHold) {
                        activity.window.clearFlags(
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        )
                    }
                }
                result.success(true)
            }
            /**
             * 耳を澄ましている間(最長120秒)だけ、画面を点けたままにする(2026-12-03)。
             *
             * 端末の消灯(30秒など)で儀式が途中で止まり、触らずに待つ人ほど会えなかった
             * (出会いまでの平均は約25〜37秒。企画部の案 §11-1)。
             * `on=false` で必ず外す。Flutter 側は、会えた・120秒・やめる・アプリを離れた
             * のどの終わり方でも送る。
             */
            "keepScreenOn" -> {
                val on = call.argument<Boolean>("on") ?: false
                activity.runOnUiThread {
                    listeningHold = on
                    if (on) {
                        activity.window.addFlags(
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        )
                    } else {
                        activity.window.clearFlags(
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        )
                    }
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }
}
