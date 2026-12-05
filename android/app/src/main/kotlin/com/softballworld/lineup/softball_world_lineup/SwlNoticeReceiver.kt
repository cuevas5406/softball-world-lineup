package com.softballworld.lineup.softball_world_lineup

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build

private fun noticePreferences(context: Context) =
    context.getSharedPreferences("swl_notice_binding", Context.MODE_PRIVATE)

internal fun clearSwlNotices(context: Context): Boolean {
    val cleared = noticePreferences(context).edit().clear().commit()
    context.getSystemService(NotificationManager::class.java).cancelAll()
    return cleared
}

internal fun bindSwlNotices(context: Context, session: String, account: String, expires: Long): Boolean {
    if (session.isBlank() || account.isBlank() || expires <= System.currentTimeMillis() / 1000) return false
    val old = noticePreferences(context)
    if ((old.getString("session", null) != session || old.getString("account", null) != account)
        && !clearSwlNotices(context)) return false
    return old.edit().putString("session", session).putString("account", account)
        .putLong("expires", expires).commit()
}

internal fun acceptsSwlNotice(context: Context, session: String?, account: String?): Boolean {
    val binding = noticePreferences(context)
    return session != null && account != null && session == binding.getString("session", null)
        && account == binding.getString("account", null)
        && binding.getLong("expires", 0) > System.currentTimeMillis() / 1000
}

class SwlNoticeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != "com.google.android.c2dm.intent.RECEIVE" ||
            intent.getStringExtra("screen") != "notifications") return
        val session = intent.getStringExtra("session")
        val account = intent.getStringExtra("account")
        if (!acceptsSwlNotice(context, session, account)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return
        val channel = "swl_sports_notices_v592"
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(channel, "Avisos deportivos SWL", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { enableVibration(true); lockscreenVisibility = Notification.VISIBILITY_PUBLIC }
            )
        }
        val launch = Intent(context, MainActivity::class.java).apply {
            action = "swl.notice.OPEN"
            putExtra("session", session)
            putExtra("account", account)
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val tap = PendingIntent.getActivity(context, 712, launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel)
            else Notification.Builder(context).setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
        // Only generic text is ever stored in Android's notification tray.
        val notice = builder.setSmallIcon(R.drawable.ic_swl_notice)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.mipmap.ic_launcher))
            .setContentTitle("Aviso deportivo de SWL")
            .setContentText("Abre SWL para consultar tu centro de notificaciones.")
            .setAutoCancel(true).setVisibility(Notification.VISIBILITY_PUBLIC).setContentIntent(tap)
            .setOnlyAlertOnce(true).build()
        if (acceptsSwlNotice(context, session, account)) {
            try {
                manager.notify(712, notice)
            } catch (_: SecurityException) {
                // The Android permission can change after the receiver starts.
            }
        }
    }
}
