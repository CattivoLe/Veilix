package cattivole.veilix.ui.contacts

import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import cattivole.veilix.core.qr.QrCodes
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Camera preview that reports the first QR code it sees, once. The camera
 * permission must be granted. Frames are looked at in memory and dropped.
 */
@Composable
fun QrScanner(onFound: (String) -> Unit, onUnavailable: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val currentOnFound by rememberUpdatedState(onFound)
    val currentOnUnavailable by rememberUpdatedState(onUnavailable)
    val previewView = remember {
        PreviewView(context).apply {
            // Drawn with the rest of the UI, so corners and overlays work.
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        }
    }

    DisposableEffect(lifecycleOwner) {
        val mainExecutor = ContextCompat.getMainExecutor(context)
        val frames = Executors.newSingleThreadExecutor()
        val isDone = AtomicBoolean(false)
        val pending = ProcessCameraProvider.getInstance(context)
        pending.addListener({
            if (isDone.get()) return@addListener
            try {
                val preview = Preview.Builder().build().apply { surfaceProvider = previewView.surfaceProvider }
                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .build()
                analysis.setAnalyzer(frames) { frame ->
                    val text = frame.use(::readQrCode)
                    if (text != null && isDone.compareAndSet(false, true)) {
                        mainExecutor.execute { currentOnFound(text) }
                    }
                }
                val provider = pending.get()
                val camera = listOf(CameraSelector.DEFAULT_BACK_CAMERA, CameraSelector.DEFAULT_FRONT_CAMERA)
                    .first(provider::hasCamera)
                provider.bindToLifecycle(lifecycleOwner, camera, preview, analysis)
            } catch (_: Exception) {
                // No camera, or another app holds it.
                currentOnUnavailable()
            }
        }, mainExecutor)

        onDispose {
            isDone.set(true)
            pending.addListener({ runCatching { pending.get().unbindAll() } }, mainExecutor)
            frames.shutdown()
        }
    }

    AndroidView(factory = { previewView }, modifier = modifier)
}

/** The first plane of a YUV frame is its brightness, all a QR code needs. */
private fun readQrCode(frame: ImageProxy): String? {
    val plane = frame.planes[0]
    val luma = ByteArray(plane.buffer.remaining())
    plane.buffer.get(luma)
    // The last row may come without its padding.
    val needed = plane.rowStride * frame.height
    return QrCodes.decode(
        luma = if (luma.size < needed) luma.copyOf(needed) else luma,
        rowStride = plane.rowStride,
        width = frame.width,
        height = frame.height
    )
}
