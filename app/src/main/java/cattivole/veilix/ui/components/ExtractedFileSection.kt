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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Clear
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import cattivole.veilix.R
import cattivole.veilix.ui.audio.AudioNotePlayer
import cattivole.veilix.ui.theme.BrandColors

/**
 * Result card for a decoded file payload. Shows filename + size, a Save
 * button (parent hands off to the system file-creator), and a Clear button.
 * When the file is an image the parent passes a [preview]; tapping it opens
 * the picture full screen. When it's a voice note the system player accepted,
 * the parent passes its [audioPlayer] instead.
 */
@Composable
fun ExtractedFileSection(
    name: String,
    sizeBytes: Long,
    onSave: () -> Unit,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
    preview: Bitmap? = null,
    audioPlayer: AudioNotePlayer? = null
) {
    val context = LocalContext.current
    var showFullScreen by rememberSaveable { mutableStateOf(false) }
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.result_label),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                color = BrandColors.TextPrimary,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = onClear) {
                Icon(
                    imageVector = Icons.Filled.Clear,
                    contentDescription = stringResource(R.string.action_clear_result),
                    tint = BrandColors.TextSecondary
                )
            }
        }

        if (preview != null) {
            Image(
                bitmap = preview.asImageBitmap(),
                contentDescription = stringResource(R.string.photo_preview),
                contentScale = ContentScale.Fit,
                // Sized from the bitmap: full width, or less tall for portrait shots.
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 360.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(BrandColors.Surface)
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
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(BrandColors.Surface)
                .padding(14.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                imageVector = Icons.Filled.Description,
                contentDescription = null,
                tint = BrandColors.Cyan,
                modifier = Modifier.size(36.dp)
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = name,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                    color = BrandColors.TextPrimary,
                    overflow = TextOverflow.Ellipsis,
                    maxLines = 1
                )
                Text(
                    text = Formatter.formatShortFileSize(context, sizeBytes),
                    style = MaterialTheme.typography.labelSmall,
                    color = BrandColors.TextSecondary
                )
            }
        }

        ExportActionButton(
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
                .background(Color.Black)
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
                    .padding(8.dp)
                    .background(Color.Black.copy(alpha = 0.5f), CircleShape)
            ) {
                Icon(
                    imageVector = Icons.Filled.Close,
                    contentDescription = stringResource(R.string.info_close),
                    tint = Color.White
                )
            }
        }
    }
}
