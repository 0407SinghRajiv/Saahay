package com.sahaay.citizen.sahaay_citizen

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hosts Flutter UI and provides hardware-backed Android Keystore AES-256-GCM
 * encrypted storage for authentication tokens and session payloads.
 *
 * Keystore and SharedPreferences I/O run on a dedicated background executor so
 * the Android main UI thread is never blocked during app startup.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.sahaay.citizen/secure_storage"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "sahaay_citizen_auth_aes_key"
        private const val PREFS_NAME = "sahaay_secure_vault"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH = 12
        private const val GCM_TAG_LENGTH_BITS = 128
    }

    private val storageExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var cachedSecretKey: SecretKey? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "write" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key.isNullOrBlank() || value == null) {
                            result.error("INVALID_ARGS", "Key and value are required.", null)
                        } else {
                            runOffMainThread(result) {
                                writeEncrypted(key, value)
                                null
                            }
                        }
                    }
                    "read" -> {
                        val key = call.argument<String>("key")
                        if (key.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Key is required.", null)
                        } else {
                            runOffMainThread(result) { readDecrypted(key) }
                        }
                    }
                    "delete" -> {
                        val key = call.argument<String>("key")
                        if (key.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Key is required.", null)
                        } else {
                            runOffMainThread(result) {
                                prefs().edit().remove(key).apply()
                                null
                            }
                        }
                    }
                    "containsKey" -> {
                        val key = call.argument<String>("key")
                        if (key.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            runOffMainThread(result) { prefs().contains(key) }
                        }
                    }
                    "deleteAll" -> {
                        runOffMainThread(result) {
                            prefs().edit().clear().apply()
                            null
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        storageExecutor.shutdown()
        super.onDestroy()
    }

    private fun runOffMainThread(result: MethodChannel.Result, block: () -> Any?) {
        storageExecutor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("KEYSTORE_ERROR", "Secure storage operation failed.", null)
                }
            }
        }
    }

    private fun prefs() = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    private fun getOrCreateSecretKey(): SecretKey {
        cachedSecretKey?.let { return it }

        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) {
            cachedSecretKey = existing.secretKey
            return existing.secretKey
        }

        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEYSTORE
        )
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
        val created = keyGenerator.generateKey()
        cachedSecretKey = created
        return created
    }

    private fun writeEncrypted(key: String, plainText: String) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
        val iv = cipher.iv
        val cipherBytes = cipher.doFinal(plainText.toByteArray(StandardCharsets.UTF_8))

        val combined = ByteArray(iv.size + cipherBytes.size)
        System.arraycopy(iv, 0, combined, 0, iv.size)
        System.arraycopy(cipherBytes, 0, combined, iv.size, cipherBytes.size)

        val encoded = Base64.encodeToString(combined, Base64.NO_WRAP)
        prefs().edit().putString(key, encoded).apply()
    }

    private fun readDecrypted(key: String): String? {
        val encoded = prefs().getString(key, null) ?: return null
        return try {
            val combined = Base64.decode(encoded, Base64.NO_WRAP)
            if (combined.size <= GCM_IV_LENGTH) {
                prefs().edit().remove(key).apply()
                return null
            }
            val iv = combined.copyOfRange(0, GCM_IV_LENGTH)
            val cipherBytes = combined.copyOfRange(GCM_IV_LENGTH, combined.size)

            val cipher = Cipher.getInstance(TRANSFORMATION)
            val spec = GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv)
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateSecretKey(), spec)
            val plainBytes = cipher.doFinal(cipherBytes)
            String(plainBytes, StandardCharsets.UTF_8)
        } catch (e: Exception) {
            // Corrupted or invalidated ciphertext — purge safely
            prefs().edit().remove(key).apply()
            null
        }
    }
}
