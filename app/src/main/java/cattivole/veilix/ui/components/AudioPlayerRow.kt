package cattivole.veilix.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import cattivole.veilix.R
import cattivole.veilix.core.audio.VoiceNoteBudget
import cattivole.veilix.ui.theme.BrandColors

/**
 * Play/pause, a seek slider and the time, for a voice note on its recording
 * screen and for one extracted from an image.
 */
@Composable
fun AudioPlayerRow(
    isPlaying: Boolean,
    positionMs: Long,
    durationMs: Long,
    onToggle: () -> Unit,
    onSeek: (Long) -> Unit,
    modifier: Modifier = Modifier
) {
    // While the thumb is dragged it follows the finger, not the player.
    var dragging by remember { mutableStateOf<Float?>(null) }
    val duration = durationMs.coerceAtLeast(1)
    val shown = dragging ?: (positionMs.toFloat() / duration).coerceIn(0f, 1f)

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(BrandColors.SurfaceElevated)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        FilledIconButton(
            onClick = onToggle,
            shape = CircleShape,
            colors = IconButtonDefaults.filledIconButtonColors(
                containerColor = BrandColors.Violet,
                contentColor = BrandColors.TextPrimary
            ),
            modifier = Modifier.size(44.dp)
        ) {
            Icon(
                imageVector = if (isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                contentDescription = stringResource(if (isPlaying) R.string.voice_pause else R.string.voice_play)
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Slider(
                value = shown,
                onValueChange = { dragging = it },
                onValueChangeFinished = {
                    dragging?.let { onSeek((it * duration).toLong()) }
                    dragging = null
                },
                colors = SliderDefaults.colors(
                    thumbColor = BrandColors.Cyan,
                    activeTrackColor = BrandColors.Violet,
                    inactiveTrackColor = BrandColors.Surface
                )
            )
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(
                    text = VoiceNoteBudget.formatDuration(((shown * duration) / 1000).toInt()),
                    style = MaterialTheme.typography.labelSmall,
                    color = BrandColors.TextSecondary
                )
                Text(
                    text = VoiceNoteBudget.formatDuration(roundedSeconds(durationMs)),
                    style = MaterialTheme.typography.labelSmall,
                    color = BrandColors.TextSecondary
                )
            }
        }
    }
}

/** Whole seconds for display, so 2.6 s reads as 0:03 like the attachment row. */
internal fun roundedSeconds(ms: Long): Int = ((ms + 500) / 1000).toInt()
