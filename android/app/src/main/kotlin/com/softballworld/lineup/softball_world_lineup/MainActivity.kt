package com.softballworld.lineup.softball_world_lineup

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val stadiumGps by lazy { SwlStadiumGps(this) }
    private var noticeChannel: MethodChannel? = null

    private fun takeNotice(): Map<String, String>? {
        val source = intent
        if (source.action != "swl.notice.OPEN") return null
        val session = source.getStringExtra("session")
        val account = source.getStringExtra("account")
        source.action = null
        source.removeExtra("session")
        source.removeExtra("account")
        if (!acceptsSwlNotice(this, session, account)) return null
        return mapOf("session" to session!!, "account" to account!!)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "swl/stadium_gps")
            .setMethodCallHandler { call, result ->
                if (call.method == "locate") stadiumGps.locate(result)
                else result.notImplemented()
            }
        noticeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "swl/android_notices")
        noticeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "clear" -> result.success(clearSwlNotices(this))
                "bind" -> {
                    val session = call.argument<String>("session")
                    val account = call.argument<String>("account")
                    val token = call.argument<String>("token")
                    result.success(session != null && account != null && token != null &&
                        bindSwlNotices(this, session, account, token))
                }
                "takeOpen" -> result.success(takeNotice())
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        stadiumGps.permissionsResolved(requestCode)
    }

    override fun onDestroy() {
        stadiumGps.close()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == "swl.notice.OPEN")
            noticeChannel?.invokeMethod("noticeAvailable", null)
    }
}
