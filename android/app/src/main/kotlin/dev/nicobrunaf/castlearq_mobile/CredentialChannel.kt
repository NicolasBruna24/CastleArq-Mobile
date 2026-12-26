package dev.nicobrunaf.castlearq_mobile

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.UserManager
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/** La cola de este canal serializa lectura, escritura y borrado. */
internal class CredentialChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private val alias = "castlearq.lan.device.v1"
    private val provider = "AndroidKeyStore"

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29) return result.error("unsupported", null, null)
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
            check(context.getSystemService(UserManager::class.java)?.isUserUnlocked == true)
            check(context.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == false)
            val keys = KeyStore.getInstance(provider).apply { load(null) }
            val file = AtomicFile(File(context.noBackupFilesDir, alias))
            when (call.method) {
                "read" -> {
                    if (!file.baseFile.exists() && !keys.containsAlias(alias)) return result.success(null)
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
