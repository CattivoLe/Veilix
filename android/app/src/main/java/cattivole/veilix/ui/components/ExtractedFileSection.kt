package cattivole.veilix.ui.components

import android.graphics.Bitmap
import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Description
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import cattivole.veilix.R
import cattivole.veilix.ui.audio.AudioNotePlayer
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import cattivole.veilix.ui.theme.ViewerColors

/**
 * "Hidden message" card for a decoded file payload, everything in one card:
 * an image [preview] (tap opens it full screen) or the voice-note
 * [audioPlayer], then the file once — name, size and "Save file".
 */
@Composable
fun ExtractedFileSection(
    name: String,
    sizeBytes: Long,
    onSave: () -> Unit,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
    preview: Bitmap? = null,
    audioPlayer: AudioNotePlayer? = null,
    /** Whose message it is, if a contact's key opened it. */
    origin: String? = null
) {
    val context = LocalContext.current
    val colors = VeilixTheme.colors
    var showFullScreen by rememberSaveable { mutableStateOf(false) }

    VeilixCard(modifier = modifier, spacing = Spacing.m) {
        ResultHeader(onClear = onClear)
        origin?.let { CardCaption(it) }

        if (preview != null) {
            Image(
                bitmap = preview.asImageBitmap(),
                contentDescription = stringResource(R.string.photo_preview),
                contentScale = ContentScale.Fit,
                // Sized from the bitmap: full width, or less tall for portrait shots.
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = Sizes.previewMax)
                    .clip(VeilixShapes.field)
                    .background(colors.field)
                    .clickable { showFullScreen = true }
            )
        }

        if (audioPlayer != null && audioPlayer.isLoaded) {
            AudioPlayerRow(
                isPlaying = audioPlayer.isPlaying,
                positionMs = audioPlayer.positionMs,
                durationMs = audioPlayer.durationMs,
                onToggle = audioPlayer::toggle,
                onSeek = audioPlayer::seekTo
            )
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(Spacing.m),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                imageVector = Icons.Filled.Description,
                contentDescription = null,
                tint = colors.accent,
                modifier = Modifier.size(Sizes.icon)
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = name,
                    style = MaterialTheme.typography.bodyLarge,
                    color = colors.textPrimary,
                    overflow = TextOverflow.Ellipsis,
                    maxLines = 1
                )
                Text(
                    text = Formatter.formatShortFileSize(context, sizeBytes),
                    style = MaterialTheme.typography.labelSmall,
                    color = colors.textSecondary
                )
            }
        }

        SecondaryActionButton(
            label = stringResource(R.string.action_save_file),
            onClick = onSave
        )
    }

    if (showFullScreen && preview != null) {
        ImagePreviewDialog(bitmap = preview, onDismiss = { showFullScreen = false })
    }
}

/** The extracted picture on a black full-screen backdrop, with a close button. */
@Composable
private fun ImagePreviewDialog(bitmap: Bitmap, onDismiss: () -> Unit) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(ViewerColors.backdrop)
        ) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = stringResource(R.string.photo_preview),
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize()
            )
            IconButton(
                onClick = onDismiss,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .systemBarsPadding()
                    .padding(Spacing.s)
                    .background(ViewerColors.control, VeilixShapes.capsule)
            ) {
                Icon(
                    imageVector = Icons.Filled.Close,
                    contentDescription = stringResource(R.string.info_close),
                    tint = ViewerColors.onControl
                )
            }
        }
    }
}
