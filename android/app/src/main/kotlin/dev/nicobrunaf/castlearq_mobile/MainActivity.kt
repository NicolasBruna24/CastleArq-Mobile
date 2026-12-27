package dev.nicobrunaf.castlearq_mobile

import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    private val channels = mutableListOf<MethodChannel>()
    private val camera = PairingCamera(this)
    private lateinit var lan: LanChannel
    private lateinit var stream: LanChannel
    private lateinit var networks: LanNetwork
    private lateinit var events: EventChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        fun background(name: String, handler: MethodChannel.MethodCallHandler) {
            channels += MethodChannel(
                messenger, "dev.nicobrunaf.castlearq_mobile/$name",
                StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue()
            ).also { it.setMethodCallHandler(handler) }
        }
        val manager = getSystemService(ConnectivityManager::class.java)
        val credentials = CredentialChannel(applicationContext)
        lan = LanChannel(manager, credentials)
        stream = LanChannel(manager, credentials, LanFragments(messenger))
        networks = LanNetwork(manager)
        events = EventChannel(messenger, "dev.nicobrunaf.castlearq_mobile/network")
        events.setStreamHandler(networks)
        background("lan", lan)
        background("lan_stream", stream)
        background("credentials", credentials)
        // La cancelación no puede esperar en la cola que atiende el socket.
        val controls = MethodChannel(messenger, "dev.nicobrunaf.castlearq_mobile/pairing")
        channels += controls
        controls.setMethodCallHandler { call, result ->
            when (call.method) {
                "scan" -> {
                    window.addFlags(FLAG_SECURE)
                    camera.scan(result)
                }
                "leave" -> {
                    camera.finish()
                    window.clearFlags(FLAG_SECURE)
                    result.success(null)
                }
                "cancel", "abortStream" -> {
                    val target = if (call.method == "cancel") lan else stream
                    target.cancel((call.arguments as Number).toLong())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        if (code == PairingCamera.PERMISSION) {
            camera.permission(grants.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        } else {
            super.onRequestPermissionsResult(code, permissions, grants)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        networks.onCancel(null)
        events.setStreamHandler(null)
        camera.finish()
        lan.close()
        stream.close()
        channels.forEach { it.setMethodCallHandler(null) }
        channels.clear()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
