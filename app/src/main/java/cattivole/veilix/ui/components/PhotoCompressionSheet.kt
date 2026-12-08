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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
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
import androidx.compose.ui.unit.dp
import cattivole.veilix.R
import cattivole.veilix.core.image.PhotoCompressionSettings
import cattivole.veilix.core.image.PhotoFitSearch
import cattivole.veilix.ui.theme.BrandColors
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

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = BrandColors.Surface
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Text(
                text = stringResource(R.string.photo_sheet_title),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.SemiBold,
                color = BrandColors.TextPrimary
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(240.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(BrandColors.SurfaceElevated),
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
                        color = BrandColors.Cyan,
                        strokeWidth = 3.dp,
                        modifier = Modifier
                            .align(if (preview == null) Alignment.Center else Alignment.TopEnd)
                            .padding(10.dp)
                            .size(24.dp)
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
                            activeContainerColor = BrandColors.Violet.copy(alpha = 0.35f),
                            activeContentColor = BrandColors.TextPrimary,
                            activeBorderColor = BrandColors.Cyan.copy(alpha = 0.55f),
                            inactiveContainerColor = BrandColors.SurfaceElevated,
                            inactiveContentColor = BrandColors.TextSecondary,
                            inactiveBorderColor = BrandColors.Cyan.copy(alpha = 0.25f)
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
                colors = SliderDefaults.colors(
                    thumbColor = BrandColors.Cyan,
                    activeTrackColor = BrandColors.Violet,
                    inactiveTrackColor = BrandColors.SurfaceElevated
                )
            )

            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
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
                            color = BrandColors.TextPrimary
                        )
                        when {
                            !fits -> Text(
                                text = stringResource(R.string.photo_does_not_fit),
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.SemiBold,
                                color = BrandColors.Error
                            )
                            hasCarrier -> Text(
                                // Rounded up, so a payload that's there never reads as 0 %.
                                text = stringResource(R.string.photo_result_share, ceil(ratio * 100).toInt()),
                                style = MaterialTheme.typography.bodyMedium,
                                color = if (ratio > 0.9) BrandColors.Warning else BrandColors.TextSecondary
                            )
                        }
                    }
                }
                if (warnsAboutDetectability && fits && ratio > PhotoFitSearch.DETECTABLE_RATIO) {
                    Text(
                        text = stringResource(R.string.capacity_detectable),
                        style = MaterialTheme.typography.labelSmall,
                        color = BrandColors.Warning
                    )
                }
                if (fitFailed) {
                    Text(
                        text = stringResource(R.string.photo_fit_failed),
                        style = MaterialTheme.typography.bodySmall,
                        color = BrandColors.Error
                    )
                }
                Text(
                    text = stringResource(R.string.photo_metadata_note),
                    style = MaterialTheme.typography.labelSmall,
                    color = BrandColors.TextSecondary
                )
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(IntrinsicSize.Min),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                ExportActionButton(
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
            fontWeight = FontWeight.SemiBold,
            color = BrandColors.TextPrimary
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodyMedium,
            color = BrandColors.TextSecondary
        )
    }
}
