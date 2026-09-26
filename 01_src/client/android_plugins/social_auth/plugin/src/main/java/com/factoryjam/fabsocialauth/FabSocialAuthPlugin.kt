package com.factoryjam.fabsocialauth

import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * 구글 로그인 (구현사항 187 §2): Credential Manager "Sign in with Google" 창 → ID 토큰.
 * 결과는 sign_in_done(ok, token, code) 신호로 한 번.
 */
class FabSocialAuthPlugin(godot: Godot) : GodotPlugin(godot) {

    override fun getPluginName() = "FabSocialAuth"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("sign_in_done", java.lang.Boolean::class.java, String::class.java, String::class.java)
    )

    @UsedByGodot
    fun signInGoogle(serverClientId: String, nonce: String) {
        val act = activity
        if (act == null) {
            done(false, "", "NO_ACTIVITY")
            return
        }
        act.runOnUiThread {
            val option = GetSignInWithGoogleOption.Builder(serverClientId).setNonce(nonce).build()
            val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
            CredentialManager.create(act).getCredentialAsync(
                act, request, CancellationSignal(), ContextCompat.getMainExecutor(act),
                object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                    override fun onResult(result: GetCredentialResponse) {
                        val c = result.credential
                        if (c is CustomCredential && c.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                            try {
                                done(true, GoogleIdTokenCredential.createFrom(c.data).idToken, "")
                            } catch (e: Exception) {
                                done(false, "", "SIGN_IN_FAILED")
                            }
                        } else {
                            done(false, "", "SIGN_IN_FAILED")
                        }
                    }

                    override fun onError(e: GetCredentialException) {
                        done(false, "", when (e) {
                            is GetCredentialCancellationException -> "CANCELLED"
                            is NoCredentialException -> "NO_CREDENTIAL"
                            else -> "SIGN_IN_FAILED"
                        })
                    }
                })
        }
    }

    /** 신호는 Godot 스레드에서 */
    private fun done(ok: Boolean, token: String, code: String) {
        runOnRenderThread { emitSignal("sign_in_done", ok, token, code) }
    }
}
