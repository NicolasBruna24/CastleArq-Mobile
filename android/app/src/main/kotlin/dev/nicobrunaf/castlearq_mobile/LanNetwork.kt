package dev.nicobrunaf.castlearq_mobile

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

internal fun NetworkCapabilities.isLan() =
    hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN) &&
        (hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
         hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET))

/** Solo cambios de red, nunca supone que la workstation está disponible. */
internal class LanNetwork(private val manager: ConnectivityManager?) : EventChannel.StreamHandler {
    private var observer: ConnectivityManager.NetworkCallback? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val connectivity = manager ?: return events.endOfStream()
        val callback = object : ConnectivityManager.NetworkCallback() {
            private var current: Network? = null
            private var enabled: Boolean? = null

            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                if (observer !== this) return
                val next = caps.isLan()
                if (current == network && enabled == next) return
                if (enabled == true && current != network && next) events.success(false)
                current = network
                enabled = next
                events.success(next)
            }

            override fun onLost(network: Network) {
                if (observer !== this || network != current) return
                current = null
                enabled = false
                events.success(false)
            }
        }
        observer = callback
        try {
            connectivity.registerDefaultNetworkCallback(callback, Handler(Looper.getMainLooper()))
        } catch (_: RuntimeException) {
            observer = null
            events.endOfStream()
        }
    }

    override fun onCancel(arguments: Any?) {
        val callback = observer ?: return
        observer = null
        manager?.unregisterNetworkCallback(callback)
    }
}
