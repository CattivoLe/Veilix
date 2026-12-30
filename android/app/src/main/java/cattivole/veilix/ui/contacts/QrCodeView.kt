package cattivole.veilix.ui.contacts

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.core.qr.QrMatrix
import cattivole.veilix.ui.theme.VeilixShapes

/** Black on white in both themes: scanners expect dark modules on a light field. */
@Composable
fun QrCodeView(matrix: QrMatrix, description: String, modifier: Modifier = Modifier) {
    Canvas(
        modifier = modifier
            .aspectRatio(1f)
            .clip(VeilixShapes.field)
            .semantics {
                contentDescription = description
                role = Role.Image
            }
    ) {
        drawRect(Color.White)
        // Whole pixels per module, so there are no hairlines between them.
        val module = (size.minDimension / (matrix.size + 2 * QUIET_ZONE)).toInt().coerceAtLeast(1)
        val origin = ((size.minDimension - module * matrix.size) / 2).toInt()
        for (y in 0 until matrix.size) for (x in 0 until matrix.size) {
            if (matrix.isDark(x, y)) {
                drawRect(
                    color = Color.Black,
                    topLeft = Offset((origin + x * module).toFloat(), (origin + y * module).toFloat()),
                    size = Size(module.toFloat(), module.toFloat())
                )
            }
        }
    }
}

/** Blank modules the standard asks for around a code. */
private const val QUIET_ZONE = 4
