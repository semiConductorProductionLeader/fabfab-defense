package com.factoryjam.fabanalytics

import android.os.Bundle
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.analytics.FirebaseAnalytics
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot

/**
 * Firebase Analytics (구현사항 337 §2): Google Ads 앱 캠페인이 설치가 아닌 첫 실행·행동으로 입찰하게.
 * Firebase 기본 앱은 FirebaseInitProvider가 AAR 리소스(values/firebase_config.xml)로 먼저 만든다 — first_open은 SDK가 남긴다.
 * 리소스가 없거나 초기화에 실패하면 아무것도 보내지 않는다. 분석 때문에 게임이 죽지 않게 예외는 삼킨다.
 */
class FabAnalyticsPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "FabAnalytics"
    }

    private var analytics: FirebaseAnalytics? = null
    private var tried = false

    override fun getPluginName() = "FabAnalytics"

    /** Firebase 기본 앱이 있으면 Analytics (한 번만 시도) */
    private fun fa(): FirebaseAnalytics? {
        if (tried) return analytics
        tried = true
        val ctx = activity?.applicationContext ?: return null.also { tried = false }
        try {
            if (FirebaseApp.getApps(ctx).isEmpty()) {
                Log.w(TAG, "no default FirebaseApp (firebase_config.xml missing?) — analytics off")
            } else {
                analytics = FirebaseAnalytics.getInstance(ctx)
            }
        } catch (e: Exception) {
            Log.w(TAG, "FirebaseAnalytics unavailable", e)
        }
        return analytics
    }

    @UsedByGodot
    fun isReady(): Boolean = fa() != null

    @UsedByGodot
    fun logEvent(name: String, params: Dictionary) {
        try {
            val a = fa() ?: return
            val b = Bundle()
            for ((k, v) in params) {
                when (v) {
                    is Long -> b.putLong(k, v)
                    is Int -> b.putLong(k, v.toLong())
                    is Double -> b.putDouble(k, v)
                    is Float -> b.putDouble(k, v.toDouble())
                    is Boolean -> b.putLong(k, if (v) 1L else 0L)
                    null -> {}
                    else -> b.putString(k, v.toString())
                }
            }
            a.logEvent(name, b)
        } catch (e: Exception) {
            Log.w(TAG, "logEvent failed: $name", e)
        }
    }
}
