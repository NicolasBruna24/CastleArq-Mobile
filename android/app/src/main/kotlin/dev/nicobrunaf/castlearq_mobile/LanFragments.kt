package dev.nicobrunaf.castlearq_mobile

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** La cola TLS espera un acuse por fragmento. El hilo principal solo despacha el mensaje. */
internal class LanFragments(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dev.nicobrunaf.castlearq_mobile/lan_fragments")
    private val main = Handler(Looper.getMainLooper())

    fun sink(id: Long) = LanTls.FragmentSink { bytes ->
        val ack = CountDownLatch(1)
        var accepted = false
        main.post {
            channel.invokeMethod("bytes", listOf(id, bytes), object : MethodChannel.Result {
                override fun success(result: Any?) {
                    accepted = result == true
                    ack.countDown()
                }
                override fun error(code: String, message: String?, details: Any?) = ack.countDown()
                override fun notImplemented() = ack.countDown()
            })
        }
        // Solo limita la entrega local, nunca la espera de bytes del modelo.
        if (!ack.await(5, TimeUnit.SECONDS) || !accepted) throw IOException()
    }
}
