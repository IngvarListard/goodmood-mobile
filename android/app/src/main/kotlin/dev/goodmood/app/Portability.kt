package dev.goodmood.app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.net.Uri
import android.provider.DocumentsContract
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.security.keystore.UserNotAuthenticatedException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class Portability(private val activity: MainActivity, messenger: BinaryMessenger) {
    private var transfer: Uri? = null
    private var writable = false
    private var pending: MethodChannel.Result? = null
    private var pendingRequest = 0
    private var authorizedUntil = 0L
    private var authorizationEpoch = 0L
    private var started = false
    private val active = mutableSetOf<MethodChannel.Result>()
    private val channel = MethodChannel(messenger, "dev.goodmood.app/portability")
    private val executor = java.util.concurrent.Executors.newSingleThreadExecutor()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "chooseTransfer", "chooseBackup" -> {
                    if (pending != null || active.isNotEmpty()) { result.error("busy", null, null); return@setMethodCallHandler }
                    transfer = null
                    writable = false
                    launch(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        if (call.method == "chooseBackup") putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }, PICK, result)
                }
                "createBackup" -> {
                    if (pending != null || active.isNotEmpty()) { result.error("busy", null, null); return@setMethodCallHandler }
                    transfer = null
                    writable = false
                    launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/octet-stream"
                        putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        putExtra(Intent.EXTRA_TITLE, if (call.argument<Boolean>("safety") == true)
                            "goodmood-safety.gmbackup" else "goodmood-backup.gmbackup")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    }, CREATE, result)
                }
                "forgetTransfer" -> { transfer = null; writable = false; result.success(null) }
                "readTransfer" -> {
                    val password = call.argument<String>("password")
                    val uri = transfer
                    if (password == null) result.error("invalid_arguments", null, null)
                    else if (uri == null) result.error("no_transfer", null, null)
                    else background(result) { decryptTransfer(uri, password) }
                }
                "readBackup" -> {
                    val uri = transfer
                    if (uri == null) result.error("no_transfer", null, null)
                    else background(result) { readBackup(uri) }
                }
                "writeBackup" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val uri = transfer
                    if (bytes == null) result.error("invalid_arguments", null, null)
                    else if (uri == null || !writable) result.error("no_transfer", null, null)
                    else {
                        writable = false
                        background(result, voidResult = true) {
                            try { writeBackup(uri, bytes) } finally { bytes.fill(0) }
                        }
                    }
                }
                "authorizeArchive" -> {
                    if (pending != null) { result.error("busy", null, null); return@setMethodCallHandler }
                    authorizedUntil = 0
                    authorizationEpoch++
                    val manager = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    if (!manager.isDeviceSecure) { result.error("screen_lock_required", null, null); return@setMethodCallHandler }
                    val intent = manager.createConfirmDeviceCredentialIntent(null, null)
                    if (intent == null) result.error("unavailable", null, null) else launch(intent, AUTH, result)
                }
                "sealArchive", "openArchive" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val context = call.argument<ByteArray>("context")
                    val seal = call.method == "sealArchive"
                    val allowCreate = seal && call.argument<Boolean>("allowCreate") == true
                    if (bytes == null || context == null) result.error("invalid_arguments", null, null)
                    else if (!authorized()) result.error("auth_required", null, null)
                    else background(result, authorizationEpoch) { archive(bytes, context, seal, allowCreate) }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun launch(intent: Intent, request: Int, result: MethodChannel.Result) {
        pending = result
        pendingRequest = request
        try { activity.startActivityForResult(intent, request) }
        catch (_: Exception) { pending = null; result.error("unavailable", null, null) }
    }

    fun onActivityResult(request: Int, resultCode: Int, data: Intent?) {
        if (request != pendingRequest ||
            (request != PICK && request != CREATE && request != AUTH)) return
        val result = pending ?: return
        pending = null
        pendingRequest = 0
        if (request == PICK || request == CREATE) {
            if (resultCode != Activity.RESULT_OK) { result.success(false); return }
            val uri = data?.data
            if (uri == null || uri.scheme != "content") result.error("invalid_transfer", null, null)
            else if (request == CREATE && protectedDocuments.any { sameDocument(it, uri) }) {
                result.error("backup_destination_exists", null, null)
            } else {
                protectedDocuments.add(uri)
                transfer = uri
                writable = request == CREATE
                result.success(true)
            }
        } else if (resultCode == Activity.RESULT_OK && started && !deviceLocked()) {
            authorizedUntil = SystemClock.elapsedRealtime() + 60_000
            authorizationEpoch++
            result.success(true)
        } else result.error("auth_cancelled", null, null)
    }

    private fun sameDocument(first: Uri, second: Uri): Boolean {
        if (first == second) return true
        if (first.authority != second.authority) return false
        return try {
            DocumentsContract.getDocumentId(first) == DocumentsContract.getDocumentId(second)
        } catch (_: Exception) { false }
    }

    private class Failure(val code: String) : Exception()

    private fun deviceLocked(): Boolean =
        (activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isDeviceLocked

    private fun authorized(): Boolean =
        authorizedUntil > SystemClock.elapsedRealtime() && !deviceLocked()

    fun onStart() { started = true }

    fun onStop() {
        started = false
        authorizedUntil = 0
        authorizationEpoch++
    }

    fun close() {
        onStop()
        channel.setMethodCallHandler(null)
        pending?.error("unavailable", null, null)
        pending = null
        pendingRequest = 0
        active.forEach { it.error("unavailable", null, null) }
        active.clear()
        transfer = null
        writable = false
        executor.shutdownNow()
    }

    private fun background(result: MethodChannel.Result, epoch: Long? = null, voidResult: Boolean = false, work: () -> ByteArray) {
        active.add(result)
        executor.execute {
            try {
                val value = work()
                activity.runOnUiThread {
                    if (active.remove(result)) {
                        if (epoch != null && (epoch != authorizationEpoch || !authorized())) {
                            value.fill(0)
                            result.error("auth_required", null, null)
                        } else if (voidResult) {
                            value.fill(0)
                            result.success(null)
                        } else result.success(value)
                    } else value.fill(0)
                }
            } catch (error: Exception) {
                val code = when (error) {
                    is Failure -> error.code
                    is UserNotAuthenticatedException -> "auth_required"
                    else -> "archive_error"
                }
                activity.runOnUiThread {
                    if (active.remove(result)) result.error(code, null, null)
                }
            }
        }
    }

    private fun readDocument(uri: Uri): ByteArray = try {
        activity.contentResolver.openInputStream(uri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var total = 0
            while (true) {
                val count = input.read(buffer, 0, minOf(buffer.size, MAX_BACKUP + 1 - total))
                if (count < 0) break
                total += count
                if (total > MAX_BACKUP) throw Failure("size")
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        } ?: throw Failure("io")
    } catch (e: Failure) { throw e } catch (_: Exception) { throw Failure("io") }

    private fun decryptEnvelope(
        uri: Uri,
        password: String,
        magic: String,
        prefix: String,
    ): ByteArray {
        val bytes = try { readDocument(uri) }
        catch (error: Failure) {
            throw Failure(if (prefix == "transfer" && error.code == "size") "transfer_too_large" else "${prefix}_${error.code}")
        }
        if (bytes.size < 53 || !bytes.copyOfRange(0, 8).contentEquals(magic.toByteArray(Charsets.US_ASCII))) {
            throw Failure("invalid_$prefix")
        }
        if (bytes[8] != 1.toByte()) throw Failure("${prefix}_version")
        val keyBytes = pbkdf2(password, bytes.copyOfRange(9, 25))
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(keyBytes, "AES"),
                GCMParameterSpec(128, bytes, 25, 12))
            cipher.updateAAD(bytes, 0, 37)
            return cipher.doFinal(bytes, 37, bytes.size - 37)
        } catch (_: AEADBadTagException) { throw Failure("${prefix}_auth_failed") }
        finally { keyBytes.fill(0) }
    }

    private fun decryptTransfer(uri: Uri, password: String): ByteArray =
        decryptEnvelope(uri, password, "GMLEGACY", "transfer")

    private fun readBackup(uri: Uri): ByteArray {
        val bytes = try { readDocument(uri) }
        catch (error: Failure) { throw Failure("backup_${error.code}") }
        try {
            val magic = "GMBACKUP".toByteArray(Charsets.US_ASCII)
            if (bytes.size < 9 || !bytes.copyOfRange(0, 8).contentEquals(magic)) {
                throw Failure("backup_invalid")
            }
            if (bytes[8] != 2.toByte()) throw Failure("backup_version")
            if (bytes.size <= 41) throw Failure("backup_invalid")
            val digest = MessageDigest.getInstance("SHA-256")
            digest.update(bytes, 41, bytes.size - 41)
            if (!MessageDigest.isEqual(bytes.copyOfRange(9, 41), digest.digest())) {
                throw Failure("backup_invalid")
            }
            return bytes.copyOfRange(41, bytes.size)
        } finally { bytes.fill(0) }
    }

    private fun writeBackup(uri: Uri, plaintext: ByteArray): ByteArray {
        if (plaintext.size > MAX_BACKUP - 41) throw Failure("backup_size")
        if (plaintext.isEmpty()) throw Failure("backup_invalid")
        val checksum = MessageDigest.getInstance("SHA-256").digest(plaintext)
        try {
            activity.contentResolver.openInputStream(uri)?.use { input ->
                if (input.read() != -1) throw Failure("backup_destination_exists")
            } ?: throw Failure("backup_io")
            activity.contentResolver.openOutputStream(uri, "wt")?.use { output ->
                output.write("GMBACKUP".toByteArray(Charsets.US_ASCII))
                output.write(2)
                output.write(checksum)
                output.write(plaintext)
                output.flush()
            } ?: throw Failure("backup_io")
        } catch (error: Failure) { throw error }
        catch (_: Exception) { throw Failure("backup_io") }
        return ByteArray(0)
    }

    private fun pbkdf2(password: String, salt: ByteArray): ByteArray {
        if (Build.VERSION.SDK_INT >= 26) {
            val chars = password.toCharArray()
            val spec = PBEKeySpec(chars, salt, 600000, 256)
            chars.fill('\u0000')
            try {
                return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
            } finally { spec.clearPassword() }
        }
        val encoded = password.toByteArray(Charsets.UTF_8)
        try {
            val mac = Mac.getInstance("HmacSHA256")
            // HMAC defines an empty key as a block of zeroes; SecretKeySpec rejects an empty array.
            mac.init(SecretKeySpec(if (encoded.isEmpty()) ByteArray(64) else encoded, "HmacSHA256"))
            mac.update(salt)
            mac.update(byteArrayOf(0, 0, 0, 1))
            var u = ByteArray(32)
            var next = ByteArray(32)
            mac.doFinal(u, 0)
            val out = u.clone()
            repeat(599999) {
                mac.update(u)
                mac.doFinal(next, 0)
                for (i in out.indices) out[i] = (out[i].toInt() xor next[i].toInt()).toByte()
                val previous = u
                u = next
                next = previous
            }
            u.fill(0)
            next.fill(0)
            return out
        } finally { encoded.fill(0) }
    }

    private fun archive(bytes: ByteArray, context: ByteArray, seal: Boolean, allowCreate: Boolean): ByteArray {
        val manager = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!manager.isDeviceSecure) throw Failure("screen_lock_required")
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        var key = store.getKey(KEY_ALIAS, null) as? SecretKey
        if (key == null) {
            if (!allowCreate) throw Failure("archive_key_missing")
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            generator.init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setUserAuthenticationRequired(true)
                .setUserAuthenticationValidityDurationSeconds(60)
                .build())
            key = generator.generateKey()
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        if (seal) {
            cipher.init(Cipher.ENCRYPT_MODE, key)
            cipher.updateAAD(context)
            return byteArrayOf(1) + cipher.iv + cipher.doFinal(bytes)
        }
        if (bytes.size < 29 || bytes[0] != 1.toByte()) throw Failure("archive_invalid")
        try {
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes, 1, 12))
            cipher.updateAAD(context)
            return cipher.doFinal(bytes, 13, bytes.size - 13)
        } catch (_: AEADBadTagException) { throw Failure("archive_invalid") }
    }

    companion object {
        private val protectedDocuments = mutableSetOf<Uri>()
        private const val PICK = 342
        private const val AUTH = 343
        private const val CREATE = 344
        private const val MAX_BACKUP = 32 * 1024 * 1024
        private const val KEY_ALIAS = "goodmood.archive.v1"
    }
}
