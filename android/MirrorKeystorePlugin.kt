package com.mirrorapp.keystore

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Reviewed Android Keystore AES-256-GCM plugin for MirrorApp Production_Mode persistence.
 *
 * Security invariants (Requirements 21.2, 21.3, 21.5, 21.8):
 * - Key material is generated and held exclusively inside AndroidKeyStore (never exported).
 * - Authenticated encryption uses AES/GCM/NoPadding with 256-bit key, 12-byte randomized IV,
 *   and 128-bit authentication tag.
 * - Fails closed on any encryption, decryption, tag-verification, or key-retrieval error:
 *   returns ok = false with zero plaintext bytes and logs zero Teen content.
 */
class MirrorKeystorePlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val PLUGIN_NAME = "MirrorKeystorePlugin"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "mirror_app_graph_aes256_gcm_v1"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val ENVELOPE_VERSION: Byte = 1
        private const val IV_LENGTH_BYTES = 12
        private const val TAG_LENGTH_BITS = 128
        private const val MIN_BLOB_BYTES = 1 + IV_LENGTH_BYTES + (TAG_LENGTH_BITS / 8)
    }

    override fun getPluginName(): String = PLUGIN_NAME

    @UsedByGodot
    fun hasKey(): Boolean {
        return try {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE)
            keyStore.load(null)
            keyStore.containsAlias(KEY_ALIAS)
        } catch (_: Exception) {
            false
        }
    }

    @UsedByGodot
    fun encrypt(plaintext: ByteArray): Dictionary {
        return try {
            val secretKey = getOrCreateKey()
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, secretKey)

            val iv = cipher.iv
            if (iv == null || iv.size != IV_LENGTH_BYTES) {
                return failureResult("invalid_iv", "Encryption IV generation failed.")
            }

            val ciphertextAndTag = cipher.doFinal(plaintext)
            val envelope = ByteArray(1 + IV_LENGTH_BYTES + ciphertextAndTag.size)
            envelope[0] = ENVELOPE_VERSION
            System.arraycopy(iv, 0, envelope, 1, IV_LENGTH_BYTES)
            System.arraycopy(ciphertextAndTag, 0, envelope, 1 + IV_LENGTH_BYTES, ciphertextAndTag.size)

            successBytesResult(envelope)
        } catch (_: Exception) {
            failureResult("encrypt_failed", "Data could not be encrypted safely.")
        }
    }

    @UsedByGodot
    fun decrypt(blob: ByteArray): Dictionary {
        return try {
            if (blob.size < MIN_BLOB_BYTES) {
                return failureResult("invalid_blob", "Encrypted data is invalid.")
            }
            if (blob[0] != ENVELOPE_VERSION) {
                return failureResult("unsupported_envelope", "Encrypted data format is unsupported.")
            }

            val secretKey = getExistingKey()
                ?: return failureResult("key_missing", "Encryption key is not available.")

            val iv = blob.copyOfRange(1, 1 + IV_LENGTH_BYTES)
            val ciphertextAndTag = blob.copyOfRange(1 + IV_LENGTH_BYTES, blob.size)

            val cipher = Cipher.getInstance(TRANSFORMATION)
            val spec = GCMParameterSpec(TAG_LENGTH_BITS, iv)
            cipher.init(Cipher.DECRYPT_MODE, secretKey, spec)

            val plaintext = cipher.doFinal(ciphertextAndTag)
            successBytesResult(plaintext)
        } catch (_: AEADBadTagException) {
            failureResult("auth_tag_invalid", "Data authentication verification failed.")
        } catch (_: Exception) {
            failureResult("decrypt_failed", "Data could not be decrypted safely.")
        }
    }

    @UsedByGodot
    fun deleteKey(): Dictionary {
        return try {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE)
            keyStore.load(null)
            if (keyStore.containsAlias(KEY_ALIAS)) {
                keyStore.deleteEntry(KEY_ALIAS)
            }
            val result = Dictionary()
            result["ok"] = true
            result
        } catch (_: Exception) {
            failureResult("delete_key_failed", "Encryption key could not be deleted.")
        }
    }

    private fun getExistingKey(): SecretKey? {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE)
        keyStore.load(null)
        if (!keyStore.containsAlias(KEY_ALIAS)) {
            return null
        }
        val entry = keyStore.getEntry(KEY_ALIAS, null)
        return (entry as? KeyStore.SecretKeyEntry)?.secretKey
    }

    private fun getOrCreateKey(): SecretKey {
        getExistingKey()?.let { return it }

        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()

        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun successBytesResult(bytes: ByteArray): Dictionary {
        val result = Dictionary()
        result["ok"] = true
        result["data"] = bytes
        return result
    }

    private fun failureResult(code: String, message: String): Dictionary {
        val result = Dictionary()
        result["ok"] = false
        result["error_code"] = code
        result["error_message"] = message
        return result
    }
}
