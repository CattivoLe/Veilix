package cattivole.veilix.ui.components

import android.graphics.Bitmap
import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.R
import cattivole.veilix.core.audio.VoiceNoteBudget
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * Compact card shown while a file is staged for embedding (in place of the
 * message text field). Filename + size + remove button. An attached photo
 * shows its [thumbnail], and [onClick] reopens its compression screen. A
 * voice note recorded here ([voiceDurationMs]) shows a waveform icon and its
 * length, and [onClick] reopens it for listening.
 */
@Composable
fun AttachmentRow(
    name: String,
    sizeBytes: Long,
    onRemove: () -> Unit,
    modifier: Modifier = Modifier,
    thumbnail: Bitmap? = null,
    voiceDurationMs: Long? = null,
    onClick: (() -> Unit)? = null
) {
    val context = LocalContext.current
    val colors = VeilixTheme.colors
    val clickLabel = stringResource(if (voiceDurationMs != null) R.string.voice_sheet_title else R.string.photo_sheet_title)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(VeilixShapes.field)
            .background(colors.field)
            .then(
                if (onClick != null) Modifier.clickable(onClickLabel = clickLabel, onClick = onClick)
                else Modifier
            )
            .padding(start = Spacing.m, top = Spacing.s, bottom = Spacing.s),
        horizontalArrangement = Arrangement.spacedBy(Spacing.m),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (thumbnail != null) {
            Image(
                bitmap = thumbnail.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(Sizes.thumbnail)
                    .clip(VeilixShapes.thumb)
            )
        } else {
            Icon(
                imageVector = if (voiceDurationMs != null) Icons.Filled.GraphicEq else Icons.Filled.Description,
                contentDescription = null,
                tint = colors.accent,
                modifier = Modifier.size(Sizes.icon)
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = name,
                style = MaterialTheme.typography.bodyLarge,
                color = colors.textPrimary,
                overflow = TextOverflow.Ellipsis,
                maxLines = 1
            )
            val size = Formatter.formatShortFileSize(context, sizeBytes)
            Text(
                text = if (voiceDurationMs != null) {
                    stringResource(
                        R.string.voice_attachment_summary,
                        VoiceNoteBudget.formatDuration(roundedSeconds(voiceDurationMs)),
                        size
                    )
                } else {
                    size
                },
                style = MaterialTheme.typography.labelSmall,
                color = colors.textSecondary
            )
        }
        IconButton(onClick = onRemove) {
            Icon(
                imageVector = Icons.Filled.Clear,
                contentDescription = stringResource(R.string.action_remove_attachment),
                tint = colors.textSecondary
            )
        }
    }
}
