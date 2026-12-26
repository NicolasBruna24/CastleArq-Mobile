package dev.nicobrunaf.castlearq_mobile

import android.net.ConnectivityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    private var lan: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        lan = MethodChannel(
            messenger, "dev.nicobrunaf.castlearq_mobile/lan",
            StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue()
        ).also {
            it.setMethodCallHandler(LanChannel(getSystemService(ConnectivityManager::class.java)))
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        lan?.setMethodCallHandler(null)
        lan = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
