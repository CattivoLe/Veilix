package cattivole.veilix.ui.components

import android.graphics.Bitmap
import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import cattivole.veilix.R
import cattivole.veilix.core.image.PhotoCompressionSettings
import cattivole.veilix.core.image.PhotoFitSearch
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import kotlin.math.ceil

/**
 * Compression screen for a photo being attached: preview of the actual JPEG,
 * long-edge presets, quality, the resulting size and its share of the
 * carrier, "Fit" and "Attach". The parent re-renders in the background and
 * passes the latest result in.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PhotoCompressionSheet(
    settings: PhotoCompressionSettings,
    preview: Bitmap?,
    /** Size of the latest JPEG, or null before the first one is ready. */
    resultBytes: Int?,
    /** Bytes the result takes in the carrier (envelope, tag), counted like [CapacityIndicator]. */
    usedBytes: Int?,
    /** 0 when no carrier image is picked yet. */
    capacityBytes: Int,
    warnsAboutDetectability: Boolean,
    isRendering: Boolean,
    isFitting: Boolean,
    fitFailed: Boolean,
    onSettingsChange: (PhotoCompressionSettings) -> Unit,
    onFit: () -> Unit,
    onAttach: () -> Unit,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val hasCarrier = capacityBytes > 0
    val ratio = if (hasCarrier && usedBytes != null) usedBytes.toDouble() / capacityBytes else 0.0
    val fits = !hasCarrier || usedBytes == null || usedBytes <= capacityBytes
    val colors = VeilixTheme.colors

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
                text = stringResource(R.string.photo_sheet_title),
                style = MaterialTheme.typography.titleLarge,
                color = VeilixTheme.colors.textPrimary,
                maxLines = 1
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(Sizes.sheetPreview)
                    .clip(VeilixShapes.field)
                    .background(colors.field),
                contentAlignment = Alignment.Center
            ) {
                if (preview != null) {
                    Image(
                        bitmap = preview.asImageBitmap(),
                        contentDescription = stringResource(R.string.photo_preview),
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize()
                    )
                }
                if (isRendering || isFitting || preview == null) {
                    CircularProgressIndicator(
                        color = colors.accent,
                        trackColor = colors.track,
                        strokeWidth = Spacing.xxs + Sizes.hairline,
                        modifier = Modifier
                            .align(if (preview == null) Alignment.Center else Alignment.TopEnd)
                            .padding(Spacing.m)
                            .size(Sizes.icon)
                    )
                }
            }

            LabeledValue(
                label = stringResource(R.string.photo_size),
                value = stringResource(R.string.photo_edge_px, settings.maxEdge)
            )
            val presets = PhotoCompressionSettings.PRESETS
            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                presets.forEachIndexed { index, edge ->
                    SegmentedButton(
                        selected = edge == settings.maxEdge,
                        onClick = { onSettingsChange(settings.copy(maxEdge = edge)) },
                        enabled = !isFitting,
                        shape = SegmentedButtonDefaults.itemShape(index, presets.size),
                        icon = {},
                        colors = SegmentedButtonDefaults.colors(
                            activeContainerColor = colors.chip,
                            activeContentColor = colors.accent,
                            activeBorderColor = colors.accent,
                            inactiveContainerColor = colors.field,
                            inactiveContentColor = colors.textSecondary,
                            inactiveBorderColor = colors.surfaceStroke
                        )
                    ) {
                        Text(edge.toString())
                    }
                }
            }

            LabeledValue(
                label = stringResource(R.string.photo_quality),
                value = stringResource(R.string.photo_quality_percent, settings.quality)
            )
            Slider(
                value = settings.quality.toFloat(),
                onValueChange = {
                    val quality = PhotoCompressionSettings.snapQuality(it)
                    if (quality != settings.quality) onSettingsChange(settings.copy(quality = quality))
                },
                enabled = !isFitting,
                valueRange = PhotoCompressionSettings.MIN_QUALITY.toFloat()..PhotoCompressionSettings.MAX_QUALITY.toFloat(),
                steps = (PhotoCompressionSettings.MAX_QUALITY - PhotoCompressionSettings.MIN_QUALITY) /
                    PhotoCompressionSettings.QUALITY_STEP - 1,
                colors = veilixSliderColors()
            )

            Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
                if (resultBytes != null) {
                    val size = Formatter.formatShortFileSize(context, resultBytes.toLong())
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text(
                            text = stringResource(R.string.photo_result, size),
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.Medium,
                            color = colors.textPrimary
                        )
                        when {
                            !fits -> Text(
                                text = stringResource(R.string.photo_does_not_fit),
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.SemiBold,
                                color = colors.danger
                            )
                            hasCarrier -> Text(
                                // Rounded up, so a payload that's there never reads as 0 %.
                                text = stringResource(R.string.photo_result_share, ceil(ratio * 100).toInt()),
                                style = MaterialTheme.typography.bodyMedium,
                                color = if (ratio > 0.9) colors.warning else colors.textSecondary
                            )
                        }
                    }
                }
                if (warnsAboutDetectability && fits && ratio > PhotoFitSearch.DETECTABLE_RATIO) {
                    Text(
                        text = stringResource(R.string.capacity_detectable),
                        style = MaterialTheme.typography.labelSmall,
                        color = colors.warning
                    )
                }
                if (fitFailed) {
                    Text(
                        text = stringResource(R.string.photo_fit_failed),
                        style = MaterialTheme.typography.bodySmall,
                        color = colors.danger
                    )
                }
                Text(
                    text = stringResource(R.string.photo_metadata_note),
                    style = MaterialTheme.typography.labelSmall,
                    color = colors.textSecondary
                )
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(IntrinsicSize.Min),
                horizontalArrangement = Arrangement.spacedBy(Spacing.m)
            ) {
                SecondaryActionButton(
                    label = stringResource(R.string.photo_fit),
                    onClick = onFit,
                    enabled = hasCarrier && !isFitting,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                )
                PrimaryActionButton(
                    label = stringResource(R.string.photo_attach),
                    onClick = onAttach,
                    enabled = resultBytes != null && fits && !isRendering && !isFitting,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                )
            }
        }
    }
}

@Composable
private fun LabeledValue(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.titleSmall,
            color = VeilixTheme.colors.textPrimary
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
            color = VeilixTheme.colors.textSecondary
        )
    }
}
