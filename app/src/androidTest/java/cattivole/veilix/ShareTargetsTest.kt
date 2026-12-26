package cattivole.veilix

import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import cattivole.veilix.ui.clean.CleanPhotoActivity
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/** What the system offers for a shared photo. */
@RunWith(AndroidJUnit4::class)
class ShareTargetsTest {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    private fun targets(action: String, type: String): Map<String, String> =
        context.packageManager
            .queryIntentActivities(Intent(action).setType(type).setPackage(context.packageName), 0)
            .associate { it.activityInfo.name to it.loadLabel(context.packageManager).toString() }

    @Test
    fun onePhotoGoesToEitherScreenUnderItsOwnName() {
        val targets = targets(Intent.ACTION_SEND, "image/jpeg")
        assertEquals(setOf(MainActivity::class.java.name, CleanPhotoActivity::class.java.name), targets.keys)
        assertEquals("Two different labels", 2, targets.values.toSet().size)
    }

    @Test
    fun severalPhotosGoToCleaning() {
        assertEquals(setOf(CleanPhotoActivity::class.java.name), targets(Intent.ACTION_SEND_MULTIPLE, "image/*").keys)
    }

    @Test
    fun zipAndOpenWithStillGoToTheMainScreen() {
        assertEquals(setOf(MainActivity::class.java.name), targets(Intent.ACTION_SEND, "application/zip").keys)
        assertEquals(setOf(MainActivity::class.java.name), targets(Intent.ACTION_VIEW, "image/png").keys)
    }
}
