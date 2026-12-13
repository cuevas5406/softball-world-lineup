package com.softballworld.lineup.softball_world_lineup

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.Geocoder
import java.util.Locale
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.MethodChannel

internal class SwlStadiumGps(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private var forAds = false
    private var pending: MethodChannel.Result? = null
    private var cancellation: CancellationSignal? = null
    private val deadline = Runnable { finish(null) }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    fun locate(result: MethodChannel.Result, ads: Boolean = false) {
        if (pending != null) {
            result.error("GPS_BUSY", null, null)
            return
        }
        forAds = ads
        pending = result
        if (granted(Manifest.permission.ACCESS_COARSE_LOCATION) ||
            granted(Manifest.permission.ACCESS_FINE_LOCATION)) {
            read()
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION), 1759)
        }
    }

    fun permissionsResolved(code: Int) {
        if (code == 1759 && pending != null) read()
    }

    private fun read() {
        val fine = granted(Manifest.permission.ACCESS_FINE_LOCATION)
        if (!fine && !granted(Manifest.permission.ACCESS_COARSE_LOCATION)) {
            finish(null)
            return
        }
        val manager = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        try {
            val providers = if (fine) listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
                else listOf(LocationManager.NETWORK_PROVIDER)
            val enabled = providers.filter { manager.isProviderEnabled(it) }
            val provider = enabled.firstOrNull()
            if (provider == null) {
                finish(null)
                return
            }
            if (Build.VERSION.SDK_INT >= 30) {
                val signal = CancellationSignal()
                cancellation = signal
                handler.postDelayed(deadline, 12000L)
                manager.getCurrentLocation(provider, signal, activity.mainExecutor) { point ->
                    if (cancellation === signal) finish(point)
                }
            } else {
                val location = enabled.mapNotNull { manager.getLastKnownLocation(it) }
                    .maxByOrNull { it.elapsedRealtimeNanos }
                    ?.takeIf { SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos < 120_000_000_000L }
                finish(location)
            }
        } catch (_: RuntimeException) {
            finish(null)
        }
    }

    private fun finish(point: Location?) {
        val result = pending ?: return
        pending = null
        handler.removeCallbacks(deadline)
        val signal = cancellation
        cancellation = null
        signal?.cancel()
        if (!forAds || point == null) {
            result.success(point?.let { listOf(it.latitude, it.longitude) })
            return
        }
        if (!point.hasAccuracy() || point.accuracy > 250f) {
            result.success(null)
            return
        }
        Thread {
            @Suppress("DEPRECATION")
            val area = try {
                Geocoder(activity, Locale.forLanguageTag("es-DO"))
                    .getFromLocation(point.latitude, point.longitude, 1)?.firstOrNull()
            } catch (_: Exception) { null }
            handler.post {
                result.success(area?.let {
                    mapOf("country" to it.countryCode, "province" to it.adminArea,
                        "municipality" to it.locality, "sector" to it.subLocality,
                        "latitude" to point.latitude, "longitude" to point.longitude,
                        "accuracy" to point.accuracy.toDouble())
                })
            }
        }.start()
    }

    fun close() = finish(null)
}
