package dev.nicobrunaf.castlearq_mobile

import android.net.ConnectivityManager
import android.net.ssl.SSLSockets
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.Socket
import java.net.SocketTimeoutException
import java.nio.ByteBuffer
import java.security.GeneralSecurityException
import javax.net.ssl.SSLException

internal class LanChannel(
    private val connectivity: ConnectivityManager?,
    private val credentials: CredentialChannel
) :
    MethodChannel.MethodCallHandler {
    private var active: Pair<Long, Socket>? = null
    private var cancelledThrough = -1L

    @Synchronized fun cancel(id: Long) {
        cancelledThrough = maxOf(cancelledThrough, id)
        active?.takeIf { it.first == id }?.let { runCatching { it.second.close() } }
    }

    @Synchronized fun close() {
        cancelledThrough = Long.MAX_VALUE
        active?.let { runCatching { it.second.close() } }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "exchange") return result.notImplemented()
        val error = try {
            val response = exchange(call)
            return result.success(response)
        } catch (_: SocketTimeoutException) {
            "timeout"
        } catch (_: LanTls.Expired) {
            "expired"
        } catch (_: LanTls.TooLarge) {
            "tooLarge"
        } catch (_: CredentialChannel.StorageFailure) {
            "storage"
        } catch (_: GeneralSecurityException) {
            "identity"
        } catch (_: SSLException) {
            "identity"
        } catch (_: IllegalArgumentException) {
            "configuration"
        } catch (_: Exception) {
            "disconnected"
        } finally {
            synchronized(this) { active = null }
        }
        result.error(error, null, null)
    }

    private fun exchange(call: MethodCall): ByteArray {
        val ip = requireNotNull(call.argument<String>("ip"))
        val port = requireNotNull(call.argument<Int>("port"))
        val der = requireNotNull(call.argument<ByteArray>("caDer"))
        val pin = requireNotNull(call.argument<String>("serverId"))
        val request = requireNotNull(call.argument<ByteArray>("request"))
        val expiry = requireNotNull(call.argument<Long>("expiresAt"))
        val deadline = requireNotNull(call.argument<Long>("deadline"))
        val approval = requireNotNull(call.argument<Boolean>("approval"))
        require(port in 1024..65535 && request.size in 1..12288)
        val line = String(request, Charsets.US_ASCII).substringBefore("\r\n")
        val route = Regex("""(POST /lan/v[12]/(pairings|connections)|GET /lan/v[12]/(status|capabilities)) HTTP/1\.1""")
        require(route.matches(line) && approval == line.contains("/pairings "))
        val mutual = line.contains("/lan/v2/") && !approval
        require(mutual == call.hasArgument("alias"))
        val client = if (mutual) credentials.forExchange(call) else null
        val octets = ip.split('.')
        require(octets.size == 4)
        val target = InetAddress.getByAddress(ByteArray(4) { octets[it].toInt().toByte() })
        require(target.hostAddress == ip && target.isSiteLocalAddress)

        val network = connectivity?.activeNetwork ?: throw IOException()
        val caps = connectivity.getNetworkCapabilities(network) ?: throw IOException()
        if (!caps.isLan()) throw IOException()
        val links = connectivity.getLinkProperties(network)?.linkAddresses ?: throw IOException()
        val source = links.firstOrNull { sameSubnet(it.address, target, it.prefixLength) }
            ?: throw IOException()
        // Descartar solicitudes que hayan agotado su plazo en la cola del canal.
        fun remaining(limit: Int): Int {
            val left = deadline - System.currentTimeMillis()
            if (left <= 0) throw SocketTimeoutException()
            return minOf(left, limit.toLong()).toInt()
        }
        Socket(Proxy.NO_PROXY).use { raw ->
            val id = requireNotNull(call.argument<Number>("id")).toLong()
            synchronized(this) {
                if (id <= cancelledThrough) throw IOException()
                active = Pair(id, raw)
            }
            network.bindSocket(raw)
            raw.connect(InetSocketAddress(target, port), remaining(6000))
            if (raw.localAddress != source.address) throw IOException()
            return LanTls.exchange(raw, ip, port, der, pin, request, expiry,
                remaining(if (approval) 75000 else 15000), client) { socket ->
                SSLSockets.setUseSessionTickets(socket, false)
            }
        }
    }

    private fun sameSubnet(local: InetAddress, target: InetAddress, prefix: Int): Boolean {
        if (local !is Inet4Address || !local.isSiteLocalAddress || local == target) return false
        val minimum = when (target.address[0].toInt() and 255) {
            10 -> 8
            172 -> 12
            else -> 16
        }
        if (prefix !in minimum..30) return false
        val mask = -1 shl (32 - prefix)
        val base = ByteBuffer.wrap(local.address).int and mask
        val peer = ByteBuffer.wrap(target.address).int
        return (peer and mask) == base && peer != base && peer != (base or mask.inv())
    }
}
