package dev.nicobrunaf.castlearq_mobile

import android.app.KeyguardManager
import android.content.Context
import android.os.UserManager
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.security.cert.CertificateException
import java.util.Base64
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import org.json.JSONObject

/** La cola de este canal serializa lectura, escritura y borrado. */
internal class CredentialChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private val alias = "castlearq.lan.device.v1"
    private val provider = "AndroidKeyStore"

    class StorageFailure : Exception()

    private fun unlockedKeys(): KeyStore {
        check(context.getSystemService(UserManager::class.java)?.isUserUnlocked == true)
        check(context.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == false)
        return KeyStore.getInstance(provider).apply { load(null) }
    }

    /** El canal de red tiene otra cola. Cotejar el registro bajo el mismo bloqueo
     * que save/delete antes de entregar una identidad a un único socket. */
    @Synchronized fun forExchange(call: MethodCall): ClientIdentity {
        val keys: KeyStore
        val stored: JSONObject
        try {
            keys = unlockedKeys()
            val file = AtomicFile(File(context.noBackupFilesDir, alias))
            val clear = read(file, keys.getKey(alias, null) as SecretKey)
            try {
                stored = JSONObject(String(clear, Charsets.UTF_8))
            } finally {
                clear.fill(0)
            }
        } catch (_: Exception) {
            throw StorageFailure()
        }
        val leaf = requireNotNull(call.argument<ByteArray>("leaf"))
        if (stored.optInt("version") != 2 ||
            stored.optString("ip") != call.argument<String>("ip") ||
            stored.optInt("port") != call.argument<Int>("port") ||
            stored.optString("server_id") != call.argument<String>("serverId") ||
            stored.optString("device_id") != call.argument<String>("deviceId") ||
            stored.optString("alias") != call.argument<String>("alias") ||
            stored.optString("client_cert_der") != Base64.getUrlEncoder().withoutPadding().encodeToString(leaf)
        ) throw CertificateException()
        return DeviceKeys.identity(keys, call)
    }

    @Synchronized override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "verifyRoot") {
            try {
                LanTls.root(call.argument<ByteArray>("caDer"), call.argument<String>("serverId"))
                result.success(null)
            } catch (_: Exception) {
                result.error("identity", null, null)
            }
            return
        }
        try {
            val keys = unlockedKeys()
            val file = AtomicFile(File(context.noBackupFilesDir, alias))
            when (call.method) {
                "generate" -> {
                    check(!file.baseFile.exists() && !keys.containsAlias(alias))
                    ClientIdentity.clear(keys, null)
                    result.success(DeviceKeys.generate(keys))
                }
                "discard" -> {
                    // La escritura pudo confirmarse aunque se perdiera su acuse.
                    if (!file.baseFile.exists()) ClientIdentity.clear(keys, call.arguments as String)
                    result.success(null)
                }
                "verifyClient" -> {
                    try {
                        DeviceKeys.identity(keys, call)
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("identity", null, null)
                    }
                }
                "read" -> {
                    // Si hay AES, dejar que AtomicFile.openRead recupere primero
                    // una eventual escritura interrumpida antes de retirar alias.
                    if (!file.baseFile.exists() && !keys.containsAlias(alias)) {
                        ClientIdentity.clear(keys, null)
                        return result.success(null)
                    }
                    result.success(read(file, keys.getKey(alias, null) as SecretKey))
                }
                "save" -> {
                    val clear = call.arguments as ByteArray
                    try {
                        require(clear.size in 1..8192)
                        val key = if (file.baseFile.exists() || keys.containsAlias(alias)) {
                            val existing = keys.getKey(alias, null) as SecretKey
                            read(file, existing).fill(0) // No sobrescribir un registro ilegible.
                            existing
                        } else {
                            generate()
                        }
                        val ciphertext = CredentialCipher.seal(key, clear)
                        val stream = file.startWrite()
                        try {
                            stream.write(ciphertext)
                            file.finishWrite(stream)
                        } catch (e: Exception) {
                            file.failWrite(stream)
                            throw e
                        }
                        val checkBytes = read(file, key)
                        try { check(clear.contentEquals(checkBytes)) } finally { checkBytes.fill(0) }
                        result.success(null)
                    } finally {
                        clear.fill(0)
                    }
                }
                "delete" -> {
                    ClientIdentity.clear(keys, null)
                    keys.deleteEntry(alias)
                    check(!keys.containsAlias(alias))
                    file.delete()
                    check(!file.baseFile.exists())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("storage", null, null)
        }
    }

    private fun read(file: AtomicFile, key: SecretKey): ByteArray {
        file.openRead().use { check(it.channel.size() in 29L..8220L) }
        return CredentialCipher.open(key, file.readFully())
    }

    private fun generate(): SecretKey {
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, provider)
        generator.init(KeyGenParameterSpec.Builder(alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true)
            .build())
        return generator.generateKey()
    }
}
