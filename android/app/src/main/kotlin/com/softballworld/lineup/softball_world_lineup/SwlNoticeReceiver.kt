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
import android.media.AudioAttributes
import android.provider.Settings
import android.os.Handler
import android.os.Looper
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection

internal const val SWL_NOTICE_CHANNEL = "swl_sports_notices_v592"

internal fun ensureSwlNoticeChannel(context: Context) {
    if (Build.VERSION.SDK_INT >= 26) {
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(SWL_NOTICE_CHANNEL, "Avisos deportivos SWL",
                NotificationManager.IMPORTANCE_DEFAULT).apply {
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(Settings.System.DEFAULT_NOTIFICATION_URI,
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            }
        )
    }
}

private fun noticePreferences(context: Context) =
    context.getSharedPreferences("swl_notice_binding", Context.MODE_PRIVATE)

private fun nowSeconds() = System.currentTimeMillis() / 1000

internal fun clearSwlNotices(context: Context): Boolean {
    val cleared = noticePreferences(context).edit().clear().commit()
    context.getSystemService(NotificationManager::class.java).cancelAll()
    return cleared
}

internal fun bindSwlNotices(context: Context, session: String, account: String, token: String): Boolean {
    if (session.isBlank() || account.isBlank() || token.isBlank()) return false
    val hash = MessageDigest.getInstance("SHA-256").digest(token.toByteArray())
        .joinToString("") { "%02x".format(it) }
    val binding = noticePreferences(context)
    if (acceptsSwlNotice(context, session, account) && binding.getString("device", null) == hash) {
        return true
    }
    if (!clearSwlNotices(context)) return false
    return binding.edit().putString("session", session).putString("account", account)
        .putString("device", hash).commit()
}

internal fun acceptsSwlNotice(context: Context, session: String?, account: String?): Boolean {
    val binding = noticePreferences(context)
    return session != null && account != null && session == binding.getString("session", null)
        && account == binding.getString("account", null) && binding.contains("device")
}

// The device stores a digest and routing IDs. Auth session validity is checked online
// on every delivery, even after the foreground access JWT has expired.
private data class Receipt(val proof: String, val notice: String, val account: String,
                           val session: String, val device: String, val expires: Long) {
    fun matches(context: Context) = expires > nowSeconds() &&
        acceptsSwlNotice(context, session, account) &&
        device == noticePreferences(context).getString("device", null)

    companion object {
        private val format = Regex(
            "[0-9a-f-]{36}\\.[0-9a-f-]{36}\\.[0-9a-f-]{36}\\.[0-9a-f]{64}\\.[0-9]{10}\\.[0-9a-f]{64}"
        )

        fun parse(proof: String?): Receipt? {
            if (proof == null || !format.matches(proof)) return null
            val parts = proof.split('.')
            return Receipt(proof, parts[0], parts[1], parts[2], parts[3], parts[4].toLong())
        }
    }
}

class SwlNoticeReceiver : BroadcastReceiver() {
    companion object {
        private val executor = ThreadPoolExecutor(0, 4, 30, TimeUnit.SECONDS, SynchronousQueue<Runnable>())
        private val main = Handler(Looper.getMainLooper())
        private val endpoint = URL(
            "https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch?receipt=1"
        )
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != "com.google.android.c2dm.intent.RECEIVE" ||
            intent.getStringExtra("screen") != "notifications") return
        val receipt = Receipt.parse(intent.getStringExtra("receipt")) ?: return
        val app = context.applicationContext
        if (!receipt.matches(app) || !notificationsEnabled(app)) return

        val pending = goAsync()
        var finished = false
        // Bound the broadcast lifetime even if DNS or the network exceeds its timeouts.
        val finish = Runnable {
            if (!finished) {
                finished = true
                pending.finish()
            }
        }
        main.postDelayed(finish, 7000)
        try {
            executor.execute {
                val valid = checkReceipt(receipt)
                main.post {
                    try {
                        if (!finished && valid && receipt.matches(app) && notificationsEnabled(app)) {
                            publish(app, receipt)
                        }
                    } finally {
                        main.removeCallbacks(finish)
                        finish.run()
                    }
                }
            }
        } catch (_: RejectedExecutionException) {
            main.removeCallbacks(finish)
            finish.run()
        }
    }

    private fun checkReceipt(receipt: Receipt): Boolean {
        return try {
            val connection = endpoint.openConnection() as HttpsURLConnection
            try {
                connection.requestMethod = "POST"
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 2500
                connection.readTimeout = 2500
                connection.setRequestProperty("Authorization", "Bearer ${receipt.proof}")
                connection.responseCode == 204
            } finally {
                connection.disconnect()
            }
        } catch (_: Exception) {
            false // If validation is unavailable, the in-app inbox remains available.
        }
    }

    private fun notificationsEnabled(context: Context): Boolean =
        Build.VERSION.SDK_INT < 24 ||
            context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    private fun publish(context: Context, receipt: Receipt) {
        val binding = noticePreferences(context)
        val seen = binding.getStringSet("seen", emptySet()).orEmpty()
            .filterTo(mutableSetOf()) { it.substringBefore(':').toLongOrNull()?.let { expiry ->
                expiry > nowSeconds()
            } == true }
        if (seen.any { it.substringAfter(':') == receipt.notice }) return
        if (seen.size >= 256) return
        seen.add("${receipt.expires}:${receipt.notice}")
        if (!binding.edit().putStringSet("seen", seen).commit()) return

        val manager = context.getSystemService(NotificationManager::class.java)
        ensureSwlNoticeChannel(context)
        val launch = Intent(context, MainActivity::class.java).apply {
            action = "swl.notice.OPEN"
            putExtra("session", receipt.session)
            putExtra("account", receipt.account)
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val tap = PendingIntent.getActivity(context, 712, launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, SWL_NOTICE_CHANNEL)
            else Notification.Builder(context).setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
        val notice = builder.setSmallIcon(R.drawable.ic_swl_notice)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.mipmap.ic_launcher))
            .setContentTitle("Aviso deportivo de SWL")
            .setContentText("Abre SWL para consultar tu centro de notificaciones.")
            .setAutoCancel(true).setVisibility(Notification.VISIBILITY_PUBLIC).setContentIntent(tap)
            .build()
        try {
            manager.notify(712, notice)
        } catch (_: SecurityException) {
            // The Android permission can change after the receiver starts.
        }
    }
}
