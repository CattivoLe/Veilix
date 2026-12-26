package cattivole.veilix.ui.components

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.R
import cattivole.veilix.core.stego.SteganographyService
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * The carrier. Empty: a card with an icon and "Choose an image". With an
 * image: the picture at full width and its own aspect ratio, a round
 * "Replace" button in the top-right corner (a tap on the picture does the
 * same), and, when the image carries data, a "Hidden data" label in the
 * bottom-left corner with the algorithms in a line under the picture.
 */
@Composable
fun ImagePickerCard(
    bitmap: Bitmap?,
    onTap: () -> Unit,
    modifier: Modifier = Modifier,
    hiddenData: SteganographyService.ProbeResult? = null
) {
    val colors = VeilixTheme.colors
    val replaceLabel = stringResource(R.string.action_replace_image)

    if (bitmap == null) {
        PickerPlaceholder(label = stringResource(R.string.picker_choose), onTap = onTap, modifier = modifier)
        return
    }

    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        val ratio = bitmap.width.toFloat() / bitmap.height.toFloat()
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(ratio)
                .clip(VeilixShapes.card)
                .border(Sizes.hairline, colors.surfaceStroke, VeilixShapes.card)
                .clickable(onClickLabel = replaceLabel, onClick = onTap)
        ) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(ratio)
            )
            IconButton(
                onClick = onTap,
                colors = IconButtonDefaults.iconButtonColors(
                    containerColor = colors.sheet.copy(alpha = 0.8f),
                    contentColor = colors.textPrimary
                ),
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(Spacing.s)
                    .size(Sizes.overlayButton)
            ) {
                Icon(
                    imageVector = Icons.Filled.SwapHoriz,
                    contentDescription = replaceLabel,
                    modifier = Modifier.size(Sizes.iconSmall + Spacing.xxs)
                )
            }
            if (hiddenData != null) {
                HiddenDataLabel(
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .padding(Spacing.m)
                )
            }
        }
        if (hiddenData != null) {
            Text(
                text = hiddenDataSummary(hiddenData),
                style = MaterialTheme.typography.bodySmall,
                color = colors.textSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = Spacing.xs)
            )
        }
    }
}

/** Empty state of a picker: a card with an icon and what to choose. */
@Composable
fun PickerPlaceholder(label: String, onTap: () -> Unit, modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    Column(
        modifier = modifier
            .fillMaxWidth()
            .height(Sizes.carrierPlaceholder)
            .veilixCard()
            .clickable(role = Role.Button, onClick = onTap),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.m, Alignment.CenterVertically)
    ) {
        Box(
            modifier = Modifier
                .size(Sizes.overlayButton + Spacing.l)
                .clip(VeilixShapes.capsule)
                .background(colors.chip),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Filled.AddPhotoAlternate,
                contentDescription = null,
                tint = colors.accent,
                modifier = Modifier.size(Sizes.icon + Spacing.xs)
            )
        }
        Text(
            text = label,
            style = MaterialTheme.typography.titleMedium,
            color = colors.textPrimary
        )
    }
}

/** Lock and "Hidden data" over the picture, read by TalkBack as one item. */
@Composable
private fun HiddenDataLabel(modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    val description = stringResource(R.string.status_hidden_detected)
    Row(
        modifier = modifier
            .clip(VeilixShapes.capsule)
            // Opaque enough to stay readable over any picture.
            .background(colors.sheet.copy(alpha = 0.85f))
            .background(colors.tint(colors.accent))
            .semantics(mergeDescendants = true) { contentDescription = description }
            .padding(horizontal = Spacing.m, vertical = Spacing.xs + Spacing.xxs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.xs + Spacing.xxs)
    ) {
        Icon(
            imageVector = Icons.Filled.Lock,
            contentDescription = null,
            tint = colors.accent,
            modifier = Modifier.size(Sizes.iconSmall - Spacing.xxs)
        )
        Text(
            text = stringResource(R.string.hidden_data_label),
            style = MaterialTheme.typography.labelLarge,
            color = colors.textPrimary,
            maxLines = 1
        )
    }
}

@Composable
private fun hiddenDataSummary(probe: SteganographyService.ProbeResult): String {
    val enc = probe.encryption?.let { encryptionLabel(it) } ?: "—"
    val comp = probe.compression?.let { compressionLabel(it) } ?: "—"
    return "$enc · $comp"
}
