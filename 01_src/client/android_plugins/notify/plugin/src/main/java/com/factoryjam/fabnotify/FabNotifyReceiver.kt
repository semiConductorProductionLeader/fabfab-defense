package com.factoryjam.fabnotify

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * 예약한 때 알림을 띄운다 (구현사항 343 §5-1). 채널 reminders (이름은 기기 언어, 중요도 기본).
 * 누르면 앱 실행 인텐트 (런처에서 누른 것처럼 — 떠 있는 앱이 있으면 그것을 앞으로).
 */
class FabNotifyReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "FabNotify"
        const val CHANNEL = "reminders"
        const val EXTRA_ID = "fab_notify_id"
        const val EXTRA_TITLE = "fab_notify_title"
        const val EXTRA_BODY = "fab_notify_body"

        fun intent(ctx: Context): Intent = Intent(ctx, FabNotifyReceiver::class.java)
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(EXTRA_ID, 0)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: return
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            ensureChannel(context)
            val builder = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.fab_notify_icon)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setAutoCancel(true)
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
                builder.setContentIntent(
                    PendingIntent.getActivity(
                        context, id, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                )
            }
            NotificationManagerCompat.from(context).notify(id, builder.build())
        } catch (e: Exception) {
            Log.w(TAG, "notify failed", e)
        }
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) {
            return
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL) != null) {
            return
        }
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.fab_notify_channel), NotificationManager.IMPORTANCE_DEFAULT)
        )
    }
}
