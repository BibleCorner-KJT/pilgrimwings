// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.app.Activity
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The fingerprint does not only say yes or no: the key of the data is locked by a key inside the
 * phone's own chip, and that chip works only after the right finger. A new fingerprint on the phone
 * makes it worthless.
 */
object Finger {
    private const val ALIAS = "safe_travels_finger_key"

    fun there(a: Activity): Boolean {
        if (Build.VERSION.SDK_INT < 28) return false
        if (Build.VERSION.SDK_INT >= 30) {
            return a.getSystemService(BiometricManager::class.java)
                .canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
        }
        return a.packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)
    }

    private fun key(fresh: Boolean): SecretKey? {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (!fresh) return ks.getKey(ALIAS, null) as? SecretKey
        ks.deleteEntry(ALIAS)
        val g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        g.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setUserAuthenticationRequired(true)
                .setInvalidatedByBiometricEnrollment(true)
                .build()
        )
        return g.generateKey()
    }

    private fun ask(
        a: Activity, c: Cipher, title: String, no: String, result: MethodChannel.Result, then: (Cipher) -> ByteArray
    ) {
        if (Build.VERSION.SDK_INT < 28) return result.error("none", null, null)
        var said = false
        fun once(f: () -> Unit) {
            if (!said) {
                said = true
                f()
            }
        }
        BiometricPrompt.Builder(a)
            .setTitle(title)
            .setNegativeButton(no, a.mainExecutor) { _, _ -> once { result.error("cancel", null, null) } }
            .build()
            .authenticate(
                BiometricPrompt.CryptoObject(c), CancellationSignal(), a.mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) = once {
                        try {
                            result.success(then(r.cryptoObject!!.cipher!!))
                        } catch (e: Exception) {
                            result.error("failed", e.javaClass.simpleName, null)
                        }
                    }

                    override fun onAuthenticationError(code: Int, text: CharSequence) =
                        once { result.error("cancel", null, null) }
                }
            )
    }

    fun lock(a: Activity, data: ByteArray, title: String, no: String, result: MethodChannel.Result) {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key(true))
        ask(a, c, title, no, result) { it.iv + it.doFinal(data) }
    }

    fun open(a: Activity, blob: ByteArray, title: String, no: String, result: MethodChannel.Result) {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        try {
            val k = key(false) ?: return result.error("changed", null, null)
            c.init(Cipher.DECRYPT_MODE, k, GCMParameterSpec(128, blob, 0, 12))
        } catch (e: KeyPermanentlyInvalidatedException) {
            return result.error("changed", null, null)
        }
        ask(a, c, title, no, result) { it.doFinal(blob, 12, blob.size - 12) }
    }
}
