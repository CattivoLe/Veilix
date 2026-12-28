package cattivole.veilix.ui.components

import android.text.format.Formatter
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import cattivole.veilix.R
import cattivole.veilix.core.audio.VoiceNoteBudget
import cattivole.veilix.ui.MainViewModel.VoicePhase
import cattivole.veilix.ui.MainViewModel.VoiceSheet
import cattivole.veilix.ui.audio.AudioNotePlayer
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import kotlin.math.ceil
import kotlin.math.sqrt

/**
 * Recording screen for a voice note. Before: how long a note fits the
 * carrier, and how long stays undetectable. During: timer, microphone level
 * and a fill bar with the detectability mark. After: listening, length,
 * size and share of the carrier, "Record again" and "Attach".
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VoiceNoteSheet(
    sheet: VoiceSheet,
    /** 0 when no carrier image is picked yet. */
    capacityBytes: Int,
    /** Undetectable length; null without a password or a carrier. */
    quietSeconds: Int?,
    hasPassword: Boolean,
    player: AudioNotePlayer,
    onStart: () -> Unit,
    onStop: () -> Unit,
    onRerecord: () -> Unit,
    onAttach: () -> Unit,
    onDismiss: () -> Unit
) {
    val isRecording by rememberUpdatedState(sheet.phase == VoicePhase.RECORDING)
    // Swiping away mid-sentence would lose the recording; "Stop" comes first.
    val sheetState = rememberModalBottomSheetState(
        skipPartiallyExpanded = true,
        confirmValueChange = { it != SheetValue.Hidden || !isRecording }
    )

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = VeilixTheme.colors.sheet
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = Spacing.xxl, end = Spacing.xxl, top = Spacing.xs, bottom = Spacing.xxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.cardInner)
        ) {
            Text(
                text = stringResource(R.string.voice_sheet_title),
                style = MaterialTheme.typography.titleLarge,
                color = VeilixTheme.colors.textPrimary,
                maxLines = 1
            )
            when (sheet.phase) {
                VoicePhase.READY -> ReadyContent(sheet, capacityBytes, quietSeconds, onStart, onDismiss)
                VoicePhase.RECORDING -> RecordingContent(sheet, capacityBytes, quietSeconds, hasPassword, onStop)
                VoicePhase.RECORDED -> RecordedContent(sheet, capacityBytes, hasPassword, player, onRerecord, onAttach, onDismiss)
            }
        }
    }
}

@Composable
private fun ReadyContent(
    sheet: VoiceSheet,
    capacityBytes: Int,
    quietSeconds: Int?,
    onStart: () -> Unit,
    onDismiss: () -> Unit
) {
    val colors = VeilixTheme.colors
    val hasCarrier = capacityBytes > 0
    val fitsAny = sheet.maxSeconds >= 1
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Text(
            text = when {
                !hasCarrier -> stringResource(R.string.voice_no_carrier_limit)
                fitsAny -> stringResource(R.string.voice_fits_up_to, VoiceNoteBudget.formatDuration(sheet.maxSeconds))
                else -> stringResource(R.string.voice_does_not_fit)
            },
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.Medium,
            color = if (fitsAny) colors.textPrimary else colors.danger
        )
        if (quietSeconds != null && fitsAny) {
            Text(
                text = stringResource(R.string.voice_quiet_up_to, VoiceNoteBudget.formatDuration(quietSeconds)),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.textSecondary
            )
        }
        if (!hasCarrier) {
            Text(
                text = stringResource(R.string.voice_choose_carrier_hint),
                style = MaterialTheme.typography.bodySmall,
                color = colors.textSecondary
            )
        }
    }
    sheet.notice?.let {
        Text(text = stringResource(it), style = MaterialTheme.typography.bodyMedium, color = colors.danger)
    }
    PrimaryActionButton(
        label = stringResource(R.string.voice_start),
        onClick = onStart,
        enabled = fitsAny,
        modifier = Modifier.fillMaxWidth()
    )
    CancelButton(onDismiss)
}

@Composable
private fun RecordingContent(
    sheet: VoiceSheet,
    capacityBytes: Int,
    quietSeconds: Int?,
    hasPassword: Boolean,
    onStop: () -> Unit
) {
    val colors = VeilixTheme.colors
    val seconds = sheet.elapsedMs / 1000.0
    val hasCarrier = capacityBytes > 0
    // Past the mark the note is still recorded, only easier to detect.
    val pastQuiet = quietSeconds != null && seconds > quietSeconds
    val accent = if (pastQuiet) colors.warning else colors.accent
    val fill = if (hasCarrier) {
        (VoiceNoteBudget.estimatedUsedBytes(seconds, hasPassword) / capacityBytes).toFloat()
    } else {
        (seconds / sheet.maxSeconds).toFloat()
    }
    val level by animateFloatAsState(sqrt(sheet.level), animationSpec = motion(), label = "level")

    Text(
        text = VoiceNoteBudget.formatDuration(seconds.toInt()) + " / " + VoiceNoteBudget.formatDuration(sheet.maxSeconds),
        style = MaterialTheme.typography.displaySmall.copy(fontFeatureSettings = "tnum"),
        fontWeight = FontWeight.SemiBold,
        color = accent,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth()
    )
    LinearProgressIndicator(
        progress = { level },
        color = colors.accentSecondary,
        trackColor = colors.track,
        strokeCap = StrokeCap.Round,
        drawStopIndicator = {},
        modifier = Modifier.fillMaxWidth()
    )
    MarkedFillBar(
        fraction = fill,
        marker = if (hasCarrier && hasPassword) VoiceNoteBudget.DETECTABLE_RATIO.toFloat() else null,
        brush = if (pastQuiet) SolidColor(colors.warning) else fillBrush(fill, colors)
    )
    PrimaryActionButton(
        label = stringResource(R.string.voice_stop),
        onClick = onStop,
        modifier = Modifier.fillMaxWidth()
    )
}

@Composable
private fun RecordedContent(
    sheet: VoiceSheet,
    capacityBytes: Int,
    hasPassword: Boolean,
    player: AudioNotePlayer,
    onRerecord: () -> Unit,
    onAttach: () -> Unit,
    onDismiss: () -> Unit
) {
    val colors = VeilixTheme.colors
    val context = LocalContext.current
    val recording = sheet.recording
    if (sheet.isPacking || recording == null) {
        Box(modifier = Modifier.fillMaxWidth().height(Sizes.primaryButton), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = colors.accent, trackColor = colors.track, modifier = Modifier.size(Sizes.icon))
        }
    } else {
        if (player.isLoaded) {
            AudioPlayerRow(
                isPlaying = player.isPlaying,
                positionMs = player.positionMs,
                durationMs = player.durationMs,
                onToggle = player::toggle,
                onSeek = player::seekTo
            )
        }
        val hasCarrier = capacityBytes > 0
        val used = VoiceNoteBudget.usedBytes(recording.data.size, hasPassword)
        val ratio = if (hasCarrier) used.toDouble() / capacityBytes else 0.0
        val fits = !hasCarrier || used <= capacityBytes
        val summary = stringResource(
            R.string.voice_attachment_summary,
            VoiceNoteBudget.formatDuration(roundedSeconds(recording.durationMs)),
            Formatter.formatShortFileSize(context, recording.data.size.toLong())
        )
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(
                    // Rounded up, as on the photo screen, so a note never reads as 0 %.
                    text = if (hasCarrier && fits) {
                        stringResource(R.string.voice_result_share, summary, ceil(ratio * 100).toInt())
                    } else {
                        summary
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                    color = colors.textPrimary
                )
                if (!fits) {
                    Text(
                        text = stringResource(R.string.voice_does_not_fit),
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = colors.danger
                    )
                }
            }
            if (hasPassword && fits && ratio > VoiceNoteBudget.DETECTABLE_RATIO) {
                Text(
                    text = stringResource(R.string.capacity_detectable),
                    style = MaterialTheme.typography.labelSmall,
                    color = colors.warning
                )
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(IntrinsicSize.Min),
            horizontalArrangement = Arrangement.spacedBy(Spacing.m)
        ) {
            SecondaryActionButton(
                label = stringResource(R.string.voice_rerecord),
                onClick = onRerecord,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
            )
            PrimaryActionButton(
                label = stringResource(R.string.voice_attach),
                onClick = onAttach,
                enabled = fits,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
            )
        }
    }
    CancelButton(onDismiss)
}

@Composable
private fun CancelButton(onClick: () -> Unit) {
    TertiaryActionButton(
        label = stringResource(R.string.voice_cancel),
        onClick = onClick,
        color = VeilixTheme.colors.textSecondary,
        modifier = Modifier.fillMaxWidth()
    )
}

/** How full the carrier would be, with a tick at the detectability threshold. */
@Composable
private fun MarkedFillBar(fraction: Float, marker: Float?, brush: Brush) {
    val markerColor = VeilixTheme.colors.textPrimary
    Box(modifier = Modifier.fillMaxWidth()) {
        FillBar(fraction = fraction, brush = brush, height = Sizes.barThick)
        marker?.let {
            Canvas(modifier = Modifier.matchParentSize()) {
                val x = size.width * it
                drawLine(markerColor, Offset(x, 0f), Offset(x, size.height), strokeWidth = Sizes.marker.toPx())
            }
        }
    }
}
