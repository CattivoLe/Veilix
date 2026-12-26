package cattivole.veilix

import android.app.Activity
import android.os.Build
import android.view.WindowManager

/**
 * Keeps the recent-apps thumbnail from showing a password, a decrypted
 * message or someone's photos. Android 13+ can drop just the thumbnail;
 * before that the only way is FLAG_SECURE, which also blocks screenshots of
 * the app.
 */
internal fun Activity.hideFromRecents() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        setRecentsScreenshotEnabled(false)
    } else {
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
    }
}
