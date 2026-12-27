package dev.nicobrunaf.castlearq_mobile

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.MethodCall
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.spec.ECGenParameterSpec
import java.util.UUID

internal object DeviceKeys {
    fun generate(keys: KeyStore): Map<String, Any> {
        val alias = ClientIdentity.PREFIX + UUID.randomUUID()
        check(!keys.containsAlias(alias))
        val generator = KeyPairGenerator.getInstance("EC", "AndroidKeyStore")
        generator.initialize(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN)
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            // Conscrypt puede pedir la firma de un resumen ya calculado en TLS.
            .setDigests(KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_NONE)
            .build())
        try {
            val pair = generator.generateKeyPair()
            return mapOf("alias" to alias, "csr" to ClientCsr.create(pair),
                "spki" to LanTls.fingerprint(pair.public.encoded))
        } catch (e: Exception) {
            keys.deleteEntry(alias)
            throw e
        }
    }

    fun identity(keys: KeyStore, call: MethodCall): ClientIdentity {
        val ca = LanTls.root(call.argument<ByteArray>("caDer"), call.argument<String>("serverId"))
        return ClientIdentity(keys, call.argument<String>("alias"), call.argument<ByteArray>("leaf"),
            call.argument<String>("deviceId"), requireNotNull(call.argument<Long>("deviceExpiry")), ca)
    }
}
