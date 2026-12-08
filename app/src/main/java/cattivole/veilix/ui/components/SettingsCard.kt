package cattivole.veilix.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import cattivole.veilix.R
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.ImageSizePolicy
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/**
 * "Settings" row: a summary of the current choice ("AES-256-GCM · Zlib
 * (Deflate) · 2048") with a chevron, opening into the three pickers with
 * their ⓘ notes. Collapsed by default; the password lives in its own card.
 */
@Composable
fun SettingsCard(
    encryption: EncryptionAlgorithm,
    onEncryptionChange: (EncryptionAlgorithm) -> Unit,
    compression: CompressionAlgorithm,
    onCompressionChange: (CompressionAlgorithm) -> Unit,
    imageSize: ImageSizePolicy,
    onImageSizeChange: (ImageSizePolicy) -> Unit,
    expanded: Boolean,
    onToggleExpanded: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colors = VeilixTheme.colors
    val rotation by animateFloatAsState(if (expanded) 180f else 0f, animationSpec = motion(), label = "chevron")
    val summary = collapsedSummary(encryption, compression, imageSize)
    val stateText = stringResource(if (expanded) R.string.state_expanded else R.string.state_collapsed)
    var infoDialog by remember { mutableStateOf<InfoDialogTarget?>(null) }

    Column(modifier = modifier.fillMaxWidth().veilixCard()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = onToggleExpanded)
                .semantics { stateDescription = stateText }
                .padding(horizontal = Spacing.cardInner, vertical = Spacing.m),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.m)
        ) {
            Icon(
                imageVector = Icons.Filled.Tune,
                contentDescription = null,
                tint = colors.accent,
                modifier = Modifier.size(Sizes.icon)
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = stringResource(R.string.settings_title),
                    style = MaterialTheme.typography.titleSmall,
                    color = colors.textPrimary,
                    maxLines = 1
                )
                Text(
                    text = summary,
                    style = MaterialTheme.typography.bodySmall,
                    color = colors.textSecondary,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Icon(
                imageVector = Icons.Filled.ExpandMore,
                contentDescription = null,
                tint = colors.textSecondary,
                modifier = Modifier.rotate(rotation)
            )
        }

        AnimatedVisibility(visible = expanded, enter = expandEnter(), exit = shrinkExit()) {
            Column(modifier = Modifier.padding(start = Spacing.cardInner, end = Spacing.xs, bottom = Spacing.s)) {
                HorizontalDivider(
                    thickness = Sizes.hairline,
                    color = colors.surfaceStroke,
                    modifier = Modifier.padding(end = Spacing.s, bottom = Spacing.xs)
                )
                LabeledPicker(
                    label = stringResource(R.string.settings_encryption),
                    selected = encryption,
                    items = EncryptionAlgorithm.entries,
                    onSelected = onEncryptionChange,
                    labelFor = { encryptionLabel(it) },
                    onInfo = { infoDialog = InfoDialogTarget.Encryption }
                )
                LabeledPicker(
                    label = stringResource(R.string.settings_compression),
                    selected = compression,
                    // Only NONE + ZLIB — LZFSE/LZMA are recognised on the
                    // decode side (so iOS-encoded images surface a clear
                    // "unsupported algorithm" error) but hidden from the
                    // encoder picker because we can't actually produce them.
                    items = CompressionAlgorithm.encodableEntries,
                    onSelected = onCompressionChange,
                    labelFor = { compressionLabel(it) },
                    onInfo = { infoDialog = InfoDialogTarget.Compression }
                )
                LabeledPicker(
                    // The short "Size": "Image size" with "Standard (2048)"
                    // doesn't fit one line at 360 dp in every language.
                    label = stringResource(R.string.settings_image_size_short),
                    selected = imageSize,
                    items = ImageSizePolicy.entries,
                    onSelected = onImageSizeChange,
                    labelFor = { imageSizeLabel(it) },
                    onInfo = { infoDialog = InfoDialogTarget.ImageSize }
                )
            }
        }
    }

    infoDialog?.let { target ->
        InfoPopover(
            title = stringResource(target.titleRes),
            summary = stringResource(target.summaryRes),
            options = target.options(),
            onDismiss = { infoDialog = null }
        )
    }
}

private enum class InfoDialogTarget(val titleRes: Int, val summaryRes: Int) {
    Encryption(R.string.settings_encryption, R.string.info_encryption_summary),
    Compression(R.string.settings_compression, R.string.info_compression_summary),
    ImageSize(R.string.settings_image_size, R.string.info_image_size_summary);

    @Composable
    fun options(): List<InfoOption> = when (this) {
        Encryption  -> EncryptionAlgorithm.entries.map { it.toInfoOption() }
        // Mirror what the picker shows — don't tease the user with
        // LZFSE/LZMA when they can't actually pick them.
        Compression -> CompressionAlgorithm.encodableEntries.map { it.toInfoOption() }
        ImageSize   -> ImageSizePolicy.entries.map { it.toInfoOption() }
    }
}

@Composable
private fun EncryptionAlgorithm.toInfoOption(): InfoOption = InfoOption(
    name = encryptionLabel(this),
    description = stringResource(
        when (this) {
            EncryptionAlgorithm.NONE        -> R.string.enc_none_desc
            EncryptionAlgorithm.AES_GCM     -> R.string.enc_aes_desc
            EncryptionAlgorithm.CHACHA_POLY -> R.string.enc_chacha_desc
        }
    ),
    warning = when (this) {
        EncryptionAlgorithm.CHACHA_POLY -> stringResource(R.string.enc_chacha_note)
        else -> null
    }
)

@Composable
private fun CompressionAlgorithm.toInfoOption(): InfoOption = InfoOption(
    name = compressionLabel(this),
    description = stringResource(
        when (this) {
            CompressionAlgorithm.NONE  -> R.string.comp_none_desc
            CompressionAlgorithm.ZLIB  -> R.string.comp_zlib_desc
            CompressionAlgorithm.LZFSE -> R.string.comp_lzfse_desc
            CompressionAlgorithm.LZMA  -> R.string.comp_lzma_desc
        }
    ),
    warning = when (this) {
        CompressionAlgorithm.LZFSE -> stringResource(R.string.comp_lzfse_note)
        CompressionAlgorithm.LZMA  -> stringResource(R.string.comp_lzma_note)
        else -> null
    }
)

@Composable
private fun ImageSizePolicy.toInfoOption(): InfoOption = InfoOption(
    name = imageSizeLabel(this),
    description = stringResource(
        when (this) {
            ImageSizePolicy.COMPACT  -> R.string.size_compact_desc
            ImageSizePolicy.STANDARD -> R.string.size_standard_desc
            ImageSizePolicy.LARGE    -> R.string.size_large_desc
            ImageSizePolicy.ORIGINAL -> R.string.size_original_desc
        }
    ),
    warning = null
)

@Composable
private fun <T : Any> LabeledPicker(
    label: String,
    selected: T,
    items: List<T>,
    onSelected: (T) -> Unit,
    labelFor: @Composable (T) -> String,
    onInfo: () -> Unit
) {
    val colors = VeilixTheme.colors
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = colors.textPrimary,
            maxLines = 1,
            softWrap = false,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        AlgorithmPicker(
            title = label,
            items = items,
            selected = selected,
            onSelected = onSelected,
            label = labelFor
        )
        IconButton(onClick = onInfo) {
            Icon(
                imageVector = Icons.Outlined.Info,
                contentDescription = stringResource(R.string.info_more_about, label),
                tint = colors.textSecondary,
                modifier = Modifier.size(Sizes.iconSmall + Spacing.xxs)
            )
        }
    }
}

@Composable
private fun collapsedSummary(enc: EncryptionAlgorithm, comp: CompressionAlgorithm, size: ImageSizePolicy): String {
    val e = encryptionLabel(enc)
    val c = compressionLabel(comp)
    val s = size.maxEdge?.toString() ?: stringResource(R.string.size_original)
    return "$e · $c · $s"
}

@Composable
fun encryptionLabel(algo: EncryptionAlgorithm): String = stringResource(
    when (algo) {
        EncryptionAlgorithm.NONE        -> R.string.enc_none
        EncryptionAlgorithm.AES_GCM     -> R.string.enc_aes
        EncryptionAlgorithm.CHACHA_POLY -> R.string.enc_chacha
    }
)

@Composable
fun compressionLabel(algo: CompressionAlgorithm): String = stringResource(
    when (algo) {
        CompressionAlgorithm.NONE  -> R.string.comp_none
        CompressionAlgorithm.ZLIB  -> R.string.comp_zlib
        CompressionAlgorithm.LZFSE -> R.string.comp_lzfse
        CompressionAlgorithm.LZMA  -> R.string.comp_lzma
    }
)

@Composable
fun imageSizeLabel(policy: ImageSizePolicy): String = stringResource(
    when (policy) {
        ImageSizePolicy.COMPACT  -> R.string.size_compact
        ImageSizePolicy.STANDARD -> R.string.size_standard
        ImageSizePolicy.LARGE    -> R.string.size_large
        ImageSizePolicy.ORIGINAL -> R.string.size_original
    }
)
