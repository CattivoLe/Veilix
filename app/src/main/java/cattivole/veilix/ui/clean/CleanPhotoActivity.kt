package cattivole.veilix.ui.clean

import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import cattivole.veilix.hideFromRecents
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * "Clean photo" as a screen of its own, so the share sheet can offer it next
 * to Veilix itself. Shared photos open it on top of the app they came from,
 * and Back returns there.
 */
class CleanPhotoActivity : ComponentActivity() {

    private val vm: CleanPhotoViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT)
        )
        hideFromRecents()
        // The view model outlives rotation and theme changes, so the shared
        // photos are taken once, or again if the process was killed.
        if (vm.phase == CleanPhotoViewModel.Phase.EMPTY) vm.onPhotosSelected(sharedPhotos(intent))
        setContent {
            VeilixTheme {
                CleanPhotoScreen(vm = vm, onClose = ::finish)
            }
        }
    }

    /** Only `content:` links: a `file:` one from another app could point into our own storage. */
    @Suppress("DEPRECATION")
    private fun sharedPhotos(intent: Intent): List<Uri> {
        val isTyped = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val uris: List<Uri?> = when (intent.action) {
            Intent.ACTION_SEND -> listOf(
                if (isTyped) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
            )
            Intent.ACTION_SEND_MULTIPLE ->
                if (isTyped) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
                else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
            else -> emptyList()
        }
        return uris.filterNotNull().filter { it.scheme == "content" }
    }
}
