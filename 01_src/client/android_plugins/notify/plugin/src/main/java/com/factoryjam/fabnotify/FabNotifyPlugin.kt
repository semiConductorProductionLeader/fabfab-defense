package com.factoryjam.fabnotify

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * 로컬 알림 (구현사항 343 §5-1): 기기 안에서 예약한다 (서버 푸시 아님).
 *   requestPermission()              → 신호 permission_result(granted). API 33+는 POST_NOTIFICATIONS를 묻고, 그 아래는 알림이 켜져 있나를 바로
 *   schedule(id, atUnix, title, body) → AlarmManager.setAndAllowWhileIdle(RTC_WAKEUP) — 정확한 알람 권한이 필요 없다 (몇 분 늦을 수 있다)
 *   cancelAll()                      → id 1..MAX_ID의 예약 취소 + 떠 있는 알림 지움
 * 때가 되면 FabNotifyReceiver가 알림을 띄운다.
 */
class FabNotifyPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "FabNotify"
        /** 권한 요청 코드 (Godot·다른 플러그인 것과 겹치지 않게) */
        private const val REQUEST_CODE = 0x4E54
        /** cancelAll이 지우는 id 범위 (GDScript NotifyPlan은 1~5를 쓴다) */
        const val MAX_ID = 9
    }

    /** 요청한 권한 답을 기다리는 중 (다른 곳의 권한 결과는 무시) */
    private var waiting = false

    override fun getPluginName() = "FabNotify"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("permission_result", java.lang.Boolean::class.java)
    )

    @UsedByGodot
    fun requestPermission() {
        val act = activity
        if (act == null) {
            result(false)
            return
        }
        if (Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(act, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result(NotificationManagerCompat.from(act).areNotificationsEnabled())
            return
        }
        waiting = true
        act.runOnUiThread {
            try {
                ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE)
            } catch (e: Exception) {
                Log.w(TAG, "requestPermissions failed", e)
                waiting = false
                result(false)
            }
        }
    }

    override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<out String>?, grantResults: IntArray?) {
        super.onMainRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CODE || !waiting) {
            return
        }
        waiting = false
        val granted = grantResults != null && grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        result(granted)
    }

    @UsedByGodot
    fun schedule(id: Int, atUnix: Long, title: String, body: String) {
        val ctx = activity?.applicationContext ?: return
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = FabNotifyReceiver.intent(ctx)
                .putExtra(FabNotifyReceiver.EXTRA_ID, id)
                .putExtra(FabNotifyReceiver.EXTRA_TITLE, title)
                .putExtra(FabNotifyReceiver.EXTRA_BODY, body)
            val pi = PendingIntent.getBroadcast(
                ctx, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atUnix * 1000L, pi)
        } catch (e: Exception) {
            Log.w(TAG, "schedule failed", e)
        }
    }

    @UsedByGodot
    fun cancelAll() {
        val ctx = activity?.applicationContext ?: return
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            for (id in 1..MAX_ID) {
                // 엑스트라는 같은지 볼 때 안 본다 → 같은 요청 코드·같은 받는 곳이면 찾는다
                val pi = PendingIntent.getBroadcast(
                    ctx, id, FabNotifyReceiver.intent(ctx), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                ) ?: continue
                am.cancel(pi)
                pi.cancel()
            }
            NotificationManagerCompat.from(ctx).cancelAll()
        } catch (e: Exception) {
            Log.w(TAG, "cancelAll failed", e)
        }
    }

    /** 신호는 Godot 스레드에서 */
    private fun result(granted: Boolean) {
        runOnRenderThread { emitSignal("permission_result", granted) }
    }
}
