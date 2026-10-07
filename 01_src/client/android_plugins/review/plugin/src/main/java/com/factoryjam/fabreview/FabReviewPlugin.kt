package com.factoryjam.fabreview

import android.app.Activity
import android.util.Log
import com.google.android.play.core.review.ReviewManagerFactory
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * 구글 플레이 앱 안 평가 (구현사항 313 §5): requestReviewFlow → launchReviewFlow.
 * 창을 띄웠는지는 구글이 알려 주지 않는다 (할당량에 걸리면 조용히 안 띄움) — review_done(ok, code)는 흐름이 끝났다는 뜻일 뿐.
 * 코드: "" (끝남) / NO_ACTIVITY / REQUEST_FAILED (ReviewInfo 못 받음) / FAILED (띄우기 실패)
 */
class FabReviewPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "FabReview"
    }

    override fun getPluginName() = "FabReview"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("review_done", java.lang.Boolean::class.java, String::class.java)
    )

    @UsedByGodot
    fun requestReview() {
        val act = activity
        if (act == null) {
            done(false, "NO_ACTIVITY")
            return
        }
        act.runOnUiThread {
            // UI 스레드에서 던지면 앱이 죽는다 → 실패 신호로
            try {
                start(act)
            } catch (e: Exception) {
                Log.w(TAG, "review start failed", e)
                done(false, "REQUEST_FAILED")
            }
        }
    }

    private fun start(act: Activity) {
        val manager = ReviewManagerFactory.create(act)
        manager.requestReviewFlow().addOnCompleteListener { req ->
            if (!req.isSuccessful) {
                Log.w(TAG, "requestReviewFlow failed", req.exception)
                done(false, "REQUEST_FAILED")
                return@addOnCompleteListener
            }
            try {
                manager.launchReviewFlow(act, req.result).addOnCompleteListener { launch ->
                    if (launch.isSuccessful) {
                        done(true, "")
                    } else {
                        Log.w(TAG, "launchReviewFlow failed", launch.exception)
                        done(false, "FAILED")
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "launchReviewFlow threw", e)
                done(false, "FAILED")
            }
        }
    }

    /** 신호는 Godot 스레드에서 */
    private fun done(ok: Boolean, code: String) {
        runOnRenderThread { emitSignal("review_done", ok, code) }
    }
}
