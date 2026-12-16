package com.sahaay.authority.sahaay_authority

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hosts SAHAAY Authority Portal UI and provides:
 * - Hardware-backed Android Keystore AES-256-GCM encrypted vault for officer sessions
 * - Native SQLite WAL-mode offline cache + command sync queue
 * - ConnectivityManager.NetworkCallback connectivity stream
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val SECURE_CHANNEL = "com.sahaay.authority/secure_storage"
        private const val DB_CHANNEL = "com.sahaay.authority/offline_db"
        private const val CONN_CHANNEL = "com.sahaay.authority/connectivity"
        private const val CONN_EVENT_CHANNEL = "com.sahaay.authority/connectivity_events"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "sahaay_authority_auth_aes_key"
        private const val PREFS_NAME = "sahaay_authority_secure_vault"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH = 12
        private const val GCM_TAG_LENGTH_BITS = 128
    }

    private val storageExecutor = Executors.newSingleThreadExecutor()
    private val dbExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var offlineDbHelper: SahaayAuthoritySqliteHelper? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    @Volatile
    private var cachedSecretKey: SecretKey? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        offlineDbHelper = SahaayAuthoritySqliteHelper(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURE_CHANNEL)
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
                    "deleteAll" -> {
                        runOffMainThread(result) {
                            prefs().edit().clear().apply()
                            null
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DB_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "putCache" -> {
                        val cacheKey = call.argument<String>("cacheKey") ?: ""
                        val userScope = call.argument<String>("userScope") ?: "authority"
                        val category = call.argument<String>("category") ?: "general"
                        val payloadJson = call.argument<String>("payloadJson") ?: ""
                        val syncedAtMs = (call.argument<Number>("syncedAtMs")?.toLong()) ?: System.currentTimeMillis()
                        val expiresAtMs = (call.argument<Number>("expiresAtMs")?.toLong()) ?: Long.MAX_VALUE
                        if (cacheKey.isBlank()) {
                            result.error("INVALID_ARGS", "cacheKey required", null)
                        } else {
                            runDbTask(result) {
                                offlineDbHelper?.putCache(cacheKey, userScope, category, payloadJson, syncedAtMs, expiresAtMs)
                                null
                            }
                        }
                    }
                    "getCache" -> {
                        val cacheKey = call.argument<String>("cacheKey") ?: ""
                        val userScope = call.argument<String>("userScope") ?: "authority"
                        runDbTask(result) {
                            offlineDbHelper?.getCache(cacheKey, userScope)
                        }
                    }
                    "deleteCacheByKey" -> {
                        val cacheKey = call.argument<String>("cacheKey") ?: ""
                        runDbTask(result) {
                            offlineDbHelper?.deleteCacheByKey(cacheKey)
                            null
                        }
                    }
                    "deleteCacheByScope" -> {
                        val userScope = call.argument<String>("userScope") ?: ""
                        runDbTask(result) {
                            offlineDbHelper?.deleteCacheByScope(userScope)
                            null
                        }
                    }
                    "pruneExpired" -> {
                        val nowMs = (call.argument<Number>("nowMs")?.toLong()) ?: System.currentTimeMillis()
                        runDbTask(result) {
                            offlineDbHelper?.pruneExpired(nowMs)
                            null
                        }
                    }
                    "enqueueOp" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                        runDbTask(result) {
                            offlineDbHelper?.upsertOperation(args)
                            null
                        }
                    }
                    "updateOpStatus" -> {
                        val requestId = call.argument<String>("requestId") ?: ""
                        val status = call.argument<String>("status") ?: "pending"
                        val retryCount = (call.argument<Number>("retryCount")?.toInt()) ?: 0
                        val nextRetryAtMs = (call.argument<Number>("nextRetryAtMs")?.toLong()) ?: 0L
                        val lastError = call.argument<String>("lastError")
                        val remoteId = call.argument<String>("remoteId")
                        val updatedAtMs = (call.argument<Number>("updatedAtMs")?.toLong()) ?: System.currentTimeMillis()
                        runDbTask(result) {
                            offlineDbHelper?.updateOperationStatus(
                                requestId, status, retryCount, nextRetryAtMs, lastError, remoteId, updatedAtMs
                            )
                            null
                        }
                    }
                    "listOps" -> {
                        val userId = call.argument<String>("userId") ?: ""
                        val opType = call.argument<String>("opType")
                        runDbTask(result) {
                            offlineDbHelper?.listOperations(userId, opType)
                        }
                    }
                    "deleteOp" -> {
                        val requestId = call.argument<String>("requestId") ?: ""
                        runDbTask(result) {
                            offlineDbHelper?.deleteOperation(requestId)
                            null
                        }
                    }
                    "clearUserData" -> {
                        val userId = call.argument<String>("userId") ?: ""
                        runDbTask(result) {
                            offlineDbHelper?.clearUserData(userId)
                            null
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isOnline" -> result.success(checkCurrentOnline())
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CONN_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    registerNetworkObserver(events)
                }

                override fun onCancel(arguments: Any?) {
                    unregisterNetworkObserver()
                }
            })
    }

    override fun onDestroy() {
        unregisterNetworkObserver()
        offlineDbHelper?.close()
        dbExecutor.shutdown()
        storageExecutor.shutdown()
        super.onDestroy()
    }

    private fun runDbTask(result: MethodChannel.Result, block: () -> Any?) {
        dbExecutor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("OFFLINE_DB_ERROR", e.message ?: "SQLite operation failed.", null)
                }
            }
        }
    }

    private fun checkCurrentOnline(): Boolean {
        val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        val network = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(network) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    private fun registerNetworkObserver(events: EventChannel.EventSink?) {
        val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return
        unregisterNetworkObserver()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                mainHandler.post { events?.success(true) }
            }

            override fun onLost(network: Network) {
                mainHandler.post { events?.success(checkCurrentOnline()) }
            }

            override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
                val online = networkCapabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                mainHandler.post { events?.success(online) }
            }
        }
        networkCallback = cb
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        cm.registerNetworkCallback(request, cb)
        mainHandler.post { events?.success(checkCurrentOnline()) }
    }

    private fun unregisterNetworkObserver() {
        val cb = networkCallback ?: return
        val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        try {
            cm?.unregisterNetworkCallback(cb)
        } catch (_: Exception) {}
        networkCallback = null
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
            prefs().edit().remove(key).apply()
            null
        }
    }
}

private class SahaayAuthoritySqliteHelper(context: Context) :
    SQLiteOpenHelper(context, "sahaay_authority_offline_v1.db", null, 1) {

    init {
        setWriteAheadLoggingEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS kv_cache (
                cache_key TEXT PRIMARY KEY,
                user_scope TEXT NOT NULL,
                category TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                synced_at_ms INTEGER NOT NULL,
                expires_at_ms INTEGER NOT NULL
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_auth_kv_scope ON kv_cache(user_scope)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_auth_kv_expires ON kv_cache(expires_at_ms)")

        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS sync_queue (
                request_id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                op_type TEXT NOT NULL,
                priority INTEGER NOT NULL,
                status TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                retry_count INTEGER NOT NULL DEFAULT 0,
                next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
                last_error TEXT,
                remote_id TEXT,
                created_at_ms INTEGER NOT NULL,
                updated_at_ms INTEGER NOT NULL
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_auth_sync_order ON sync_queue(status, priority ASC, created_at_ms ASC)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_auth_sync_user ON sync_queue(user_id)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {}

    fun putCache(
        cacheKey: String,
        userScope: String,
        category: String,
        payloadJson: String,
        syncedAtMs: Long,
        expiresAtMs: Long
    ) {
        val values = ContentValues().apply {
            put("cache_key", cacheKey)
            put("user_scope", userScope)
            put("category", category)
            put("payload_json", payloadJson)
            put("synced_at_ms", syncedAtMs)
            put("expires_at_ms", expiresAtMs)
        }
        writableDatabase.insertWithOnConflict("kv_cache", null, values, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun getCache(cacheKey: String, userScope: String): Map<String, Any>? {
        readableDatabase.rawQuery(
            "SELECT payload_json, synced_at_ms, expires_at_ms FROM kv_cache WHERE cache_key = ? AND user_scope = ? LIMIT 1",
            arrayOf(cacheKey, userScope)
        ).use { cursor ->
            if (!cursor.moveToFirst()) return null
            return mapOf(
                "payloadJson" to cursor.getString(0),
                "syncedAtMs" to cursor.getLong(1),
                "expiresAtMs" to cursor.getLong(2)
            )
        }
    }

    fun deleteCacheByKey(cacheKey: String) {
        writableDatabase.delete("kv_cache", "cache_key = ?", arrayOf(cacheKey))
    }

    fun deleteCacheByScope(userScope: String) {
        writableDatabase.delete("kv_cache", "user_scope = ?", arrayOf(userScope))
    }

    fun pruneExpired(nowMs: Long) {
        writableDatabase.delete("kv_cache", "expires_at_ms < ?", arrayOf(nowMs.toString()))
    }

    fun upsertOperation(args: Map<*, *>) {
        val values = ContentValues().apply {
            put("request_id", args["requestId"]?.toString() ?: "")
            put("user_id", args["userId"]?.toString() ?: "")
            put("op_type", args["opType"]?.toString() ?: "")
            put("priority", (args["priority"] as? Number)?.toInt() ?: 1)
            put("status", args["status"]?.toString() ?: "pending")
            put("payload_json", args["payloadJson"]?.toString() ?: "{}")
            put("retry_count", (args["retryCount"] as? Number)?.toInt() ?: 0)
            put("next_retry_at_ms", (args["nextRetryAtMs"] as? Number)?.toLong() ?: 0L)
            put("last_error", args["lastError"]?.toString())
            put("remote_id", args["remoteId"]?.toString())
            put("created_at_ms", (args["createdAtMs"] as? Number)?.toLong() ?: System.currentTimeMillis())
            put("updated_at_ms", (args["updatedAtMs"] as? Number)?.toLong() ?: System.currentTimeMillis())
        }
        writableDatabase.insertWithOnConflict("sync_queue", null, values, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun updateOperationStatus(
        requestId: String,
        status: String,
        retryCount: Int,
        nextRetryAtMs: Long,
        lastError: String?,
        remoteId: String?,
        updatedAtMs: Long
    ) {
        val values = ContentValues().apply {
            put("status", status)
            put("retry_count", retryCount)
            put("next_retry_at_ms", nextRetryAtMs)
            put("last_error", lastError)
            put("remote_id", remoteId)
            put("updated_at_ms", updatedAtMs)
        }
        writableDatabase.update("sync_queue", values, "request_id = ?", arrayOf(requestId))
    }

    fun listOperations(userId: String, opType: String?): List<Map<String, Any?>> {
        val where = if (opType.isNullOrBlank()) "user_id = ?" else "user_id = ? AND op_type = ?"
        val args = if (opType.isNullOrBlank()) arrayOf(userId) else arrayOf(userId, opType)
        val out = mutableListOf<Map<String, Any?>>()
        readableDatabase.rawQuery(
            "SELECT request_id, user_id, op_type, priority, status, payload_json, retry_count, next_retry_at_ms, last_error, remote_id, created_at_ms, updated_at_ms FROM sync_queue WHERE $where ORDER BY priority ASC, created_at_ms ASC",
            args
        ).use { cursor ->
            while (cursor.moveToNext()) {
                out.add(
                    mapOf(
                        "requestId" to cursor.getString(0),
                        "userId" to cursor.getString(1),
                        "opType" to cursor.getString(2),
                        "priority" to cursor.getInt(3),
                        "status" to cursor.getString(4),
                        "payloadJson" to cursor.getString(5),
                        "retryCount" to cursor.getInt(6),
                        "nextRetryAtMs" to cursor.getLong(7),
                        "lastError" to cursor.getString(8),
                        "remoteId" to cursor.getString(9),
                        "createdAtMs" to cursor.getLong(10),
                        "updatedAtMs" to cursor.getLong(11)
                    )
                )
            }
        }
        return out
    }

    fun deleteOperation(requestId: String) {
        writableDatabase.delete("sync_queue", "request_id = ?", arrayOf(requestId))
    }

    fun clearUserData(userId: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete("kv_cache", "user_scope = ?", arrayOf(userId))
            db.delete("sync_queue", "user_id = ?", arrayOf(userId))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}
