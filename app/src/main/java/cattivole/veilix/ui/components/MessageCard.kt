package cattivole.veilix.ui.components

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.AttachFile
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme

/** A file staged for embedding, as [MessageCard] shows it. */
data class StagedAttachment(
    val name: String,
    val sizeBytes: Long,
    val thumbnail: Bitmap?,
    val voiceDurationMs: Long?,
    val onClick: (() -> Unit)?,
    val onRemove: () -> Unit
)

/** Carrier fill shown in the card's footer. */
data class CarrierFill(
    val usedBytes: Int,
    val capacityBytes: Int,
    val approxCharsRemaining: Int?,
    val warnsAboutDetectability: Boolean
)

/**
 * "Message" card: the text field, or the staged attachment in its place,
 * the "File · Photo · Voice" chips, and the carrier fill at the bottom.
 */
@Composable
fun MessageCard(
    message: String,
    onMessageChange: (String) -> Unit,
    attachment: StagedAttachment?,
    fill: CarrierFill?,
    onAttachFile: () -> Unit,
    onAttachPhoto: () -> Unit,
    onRecordVoice: () -> Unit,
    modifier: Modifier = Modifier
) {
    VeilixCard(modifier = modifier) {
        CardCaption(stringResource(R.string.message_title))
        if (attachment != null) {
            AttachmentRow(
                name = attachment.name,
                sizeBytes = attachment.sizeBytes,
                onRemove = attachment.onRemove,
                thumbnail = attachment.thumbnail,
                voiceDurationMs = attachment.voiceDurationMs,
                onClick = attachment.onClick
            )
        } else {
            MessageField(
                value = message,
                onValueChange = onMessageChange,
                modifier = Modifier.fillMaxWidth()
            )
            AttachChips(
                onAttachFile = onAttachFile,
                onAttachPhoto = onAttachPhoto,
                onRecordVoice = onRecordVoice
            )
        }
        if (fill != null) {
            CapacityIndicator(
                usedBytes = fill.usedBytes,
                capacityBytes = fill.capacityBytes,
                approxCharsRemaining = fill.approxCharsRemaining,
                warnsAboutDetectability = fill.warnsAboutDetectability
            )
        }
    }
}

/** "File · Photo · Voice" in one row; TalkBack reads the full actions. */
@Composable
private fun AttachChips(
    onAttachFile: () -> Unit,
    onAttachPhoto: () -> Unit,
    onRecordVoice: () -> Unit
) {
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
        AttachChip(
            icon = Icons.Filled.AttachFile,
            label = stringResource(R.string.chip_file),
            description = stringResource(R.string.action_attach),
            onClick = onAttachFile
        )
        AttachChip(
            icon = Icons.Filled.AddPhotoAlternate,
            label = stringResource(R.string.chip_photo),
            description = stringResource(R.string.action_attach_photo),
            onClick = onAttachPhoto
        )
        AttachChip(
            icon = Icons.Filled.Mic,
            label = stringResource(R.string.chip_voice),
            description = stringResource(R.string.action_record_voice),
            onClick = onRecordVoice
        )
    }
}

@Composable
private fun AttachChip(icon: ImageVector, label: String, description: String, onClick: () -> Unit) {
    val colors = VeilixTheme.colors
    AssistChip(
        onClick = onClick,
        label = {
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge,
                maxLines = 1,
                softWrap = false
            )
        },
        leadingIcon = {
            Icon(
                imageVector = icon,
                contentDescription = null,
                modifier = Modifier.size(Sizes.iconSmall)
            )
        },
        shape = VeilixShapes.capsule,
        colors = AssistChipDefaults.assistChipColors(
            containerColor = colors.chip,
            labelColor = colors.accent,
            leadingIconContentColor = colors.accent
        ),
        border = AssistChipDefaults.assistChipBorder(enabled = true, borderColor = Color.Transparent),
        modifier = Modifier.semantics { contentDescription = description }
    )
}
