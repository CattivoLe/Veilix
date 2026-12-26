package cattivole.veilix.ui.clean

import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import cattivole.veilix.R
import cattivole.veilix.core.photo.PhotoFindings
import cattivole.veilix.ui.components.VeilixCard
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** One photo: what its file gives away, and once cleaned, what became of it. */
@Composable
fun PhotoReportCard(photo: CleanPhotoViewModel.Photo, modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    VeilixCard(modifier = modifier) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.m)) {
            val thumbnail = photo.thumbnail
            if (thumbnail != null) {
                Image(
                    bitmap = thumbnail.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(Sizes.reportThumbnail)
                        .clip(VeilixShapes.thumb)
                )
            } else {
                Box(
                    Modifier
                        .size(Sizes.reportThumbnail)
                        .clip(VeilixShapes.thumb)
                        .background(colors.field)
                )
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Sizes.reportThumbnail),
                verticalArrangement = Arrangement.spacedBy(Spacing.s, Alignment.CenterVertically)
            ) {
                val findings = photo.findings
                val copy = photo.copy
                when {
                    photo.problem != null ->
                        Line(Icons.Filled.Warning, stringResource(photo.problem), null, colors.danger)
                    copy != null -> CopyLines(copy)
                    findings != null -> FindingLines(findings)
                }
            }
        }
    }
}

@Composable
private fun FindingLines(findings: PhotoFindings) {
    val colors = VeilixTheme.colors
    val none = stringResource(R.string.clean_not_found)
    val found = stringResource(R.string.clean_found)
    fun tint(isFound: Boolean): Color = if (isFound) colors.warning else colors.textSecondary

    Line(
        icon = Icons.Filled.Place,
        title = stringResource(R.string.clean_location),
        detail = when {
            findings.hasLocation -> findings.coordinates
                ?.let { "%.4f, %.4f".format(Locale.ROOT, it.latitude, it.longitude) } ?: found
            findings.isLocationWithheld -> stringResource(R.string.clean_location_withheld)
            else -> stringResource(R.string.clean_location_not_found)
        },
        tint = tint(findings.hasLocation || findings.isLocationWithheld)
    )
    Line(
        icon = Icons.Filled.Schedule,
        title = stringResource(R.string.clean_date),
        detail = findings.date?.let { formatted(it) } ?: if (findings.hasDate) found else none,
        tint = tint(findings.hasDate)
    )
    Line(
        icon = Icons.Filled.PhotoCamera,
        title = stringResource(R.string.clean_device),
        detail = findings.device ?: if (findings.hasDevice) found else none,
        tint = tint(findings.hasDevice)
    )
    Line(
        icon = Icons.Filled.Description,
        title = stringResource(R.string.clean_other),
        detail = findings.other.sorted().map { stringResource(label(it)) }
            .joinToString(stringResource(R.string.clean_list_separator)).ifEmpty { none },
        tint = tint(findings.other.isNotEmpty())
    )
}

@Composable
private fun CopyLines(copy: CleanPhotoViewModel.Copy) {
    val colors = VeilixTheme.colors
    Line(
        icon = Icons.Filled.CheckCircle,
        title = stringResource(R.string.clean_copy_ready),
        detail = "${copy.file.name} · ${Formatter.formatShortFileSize(LocalContext.current, copy.sizeBytes)}",
        tint = colors.success
    )
    if (copy.isRecompressed) Line(Icons.Filled.Info, null, stringResource(R.string.clean_recompressed), colors.accent)
    if (copy.lostHdr) Line(Icons.Filled.Info, null, stringResource(R.string.clean_hdr_lost), colors.accent)
}

/** Icon, a name and what's there, read by TalkBack as one item. */
@Composable
private fun Line(icon: ImageVector, title: String?, detail: String?, tint: Color) {
    val colors = VeilixTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(Spacing.s)
    ) {
        Icon(imageVector = icon, contentDescription = null, tint = tint, modifier = Modifier.size(Sizes.iconSmall))
        Column {
            if (title != null) {
                Text(text = title, style = MaterialTheme.typography.labelLarge, color = colors.textPrimary)
            }
            if (detail != null) {
                Text(text = detail, style = MaterialTheme.typography.bodySmall, color = colors.textSecondary)
            }
        }
    }
}

private fun label(kind: PhotoFindings.Other): Int = when (kind) {
    PhotoFindings.Other.AUTHOR -> R.string.clean_other_author
    PhotoFindings.Other.CAPTION -> R.string.clean_other_caption
    PhotoFindings.Other.SOFTWARE -> R.string.clean_other_software
    PhotoFindings.Other.VIDEO -> R.string.clean_other_video
    PhotoFindings.Other.TECHNICAL -> R.string.clean_other_technical
}

/** The camera's local time, written the way the phone's language does it. */
@Composable
private fun formatted(date: LocalDateTime): String {
    val locale = LocalConfiguration.current.locales[0] ?: Locale.getDefault()
    val hasTime = date.toLocalTime().toSecondOfDay() != 0
    val format = if (hasTime) DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
    else DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
    return date.format(format.withLocale(locale))
}
