package dev.nicobrunaf.castlearq_mobile

import android.Manifest
import android.app.Dialog
import android.content.pm.PackageManager
import android.graphics.Color
import android.util.Size
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal class PairingCamera(private val activity: MainActivity) {
    companion object { const val PERMISSION = 2902 }
    private var pending: MethodChannel.Result? = null
    private var dialog: Dialog? = null

    fun scan(result: MethodChannel.Result) {
        if (pending != null) return result.error("busy", null, null)
        pending = result
        if (activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            permission(true)
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), PERMISSION)
        }
    }

    fun permission(granted: Boolean) {
        if (pending == null) return
        if (!granted) return finish(error = "denied")
        try {
            open()
        } catch (_: Exception) {
            finish(error = "camera")
        }
    }

    private fun open() {
        val window = Dialog(activity, android.R.style.Theme_Material_NoActionBar)
        dialog = window
        window.window?.addFlags(FLAG_SECURE)
        val view = PreviewView(activity).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FIT_CENTER
        }
        val layout = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(36, 96, 36, 96)
            addView(TextView(activity).apply {
                setText(R.string.pairing_scan)
                textSize = 18f
                setTextColor(Color.WHITE)
            })
            addView(view, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(Button(activity).apply {
                setText(R.string.pairing_cancel)
                setOnClickListener { finish() }
            })
        }
        window.setContentView(layout)
        window.setOnCancelListener { finish() }
        window.show()
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            if (dialog !== window) return@addListener
            try {
                val provider = future.get()
                val preview = Preview.Builder().build().also { it.surfaceProvider = view.surfaceProvider }
                val resolution = ResolutionSelector.Builder().setResolutionStrategy(
                    ResolutionStrategy(Size(1280, 720), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)
                ).build()
                val analysis = ImageAnalysis.Builder().setResolutionSelector(resolution)
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                val worker = Executors.newSingleThreadExecutor()
                val observer = androidx.lifecycle.Observer<androidx.camera.core.CameraState> { state ->
                    if (dialog === window && state.error != null) finish(error = "camera")
                }
                var camera: androidx.camera.core.Camera? = null
                window.setOnDismissListener {
                    camera?.cameraInfo?.cameraState?.removeObserver(observer)
                    analysis.clearAnalyzer()
                    provider.unbind(preview, analysis)
                    worker.shutdown()
                }
                analysis.setAnalyzer(worker) { image ->
                    try {
                        val plane = image.planes[0]
                        val bytes = ByteArray(plane.buffer.remaining())
                        plane.buffer.get(bytes)
                        val text = PairingQr.decode(bytes, plane.rowStride, image.width, image.height)
                        if (text != null) activity.runOnUiThread {
                            if (dialog === window) finish(text)
                        }
                    } catch (_: Exception) {
                        activity.runOnUiThread { if (dialog === window) finish(error = "camera") }
                    } finally {
                        image.close()
                    }
                }
                camera = provider.bindToLifecycle(activity, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
                camera.cameraInfo.cameraState.observe(activity, observer)
            } catch (_: Exception) {
                finish(error = "camera")
            }
        }, androidx.core.content.ContextCompat.getMainExecutor(activity))
    }

    fun finish(text: String? = null, error: String? = null) {
        val result = pending ?: return
        pending = null
        dialog?.dismiss()
        dialog = null
        if (error == null) result.success(text) else result.error(error, null, null)
    }
}
