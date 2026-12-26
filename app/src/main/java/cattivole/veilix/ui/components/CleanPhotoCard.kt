package cattivole.veilix.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CleaningServices
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import cattivole.veilix.R
import cattivole.veilix.ui.theme.Sizes
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/** Way from the main screen to "Clean photo", shown while no image is chosen. */
@Composable
fun CleanPhotoCard(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val colors = VeilixTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .veilixCard()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(Spacing.cardInner),
        horizontalArrangement = Arrangement.spacedBy(Spacing.m),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = Icons.Filled.CleaningServices,
            contentDescription = null,
            tint = colors.accent,
            modifier = Modifier.size(Sizes.icon)
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = stringResource(R.string.clean_card_title),
                style = MaterialTheme.typography.titleMedium,
                color = colors.textPrimary
            )
            Text(
                text = stringResource(R.string.clean_card_subtitle),
                style = MaterialTheme.typography.bodySmall,
                color = colors.textSecondary
            )
        }
        Icon(
            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = colors.textSecondary,
            modifier = Modifier.size(Sizes.icon)
        )
    }
}
