package cattivole.veilix.ui.contacts

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import cattivole.veilix.R
import cattivole.veilix.ui.components.ActionDock
import cattivole.veilix.ui.components.AppBackground
import cattivole.veilix.ui.components.DockAction
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

/** Frame shared by the contacts screens: title, Back, scrolling content, dock. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ContactsScaffold(
    title: String,
    onBack: () -> Unit,
    dockActions: List<DockAction> = emptyList(),
    content: @Composable ColumnScope.() -> Unit
) {
    val colors = VeilixTheme.colors
    val focusManager = LocalFocusManager.current
    Box(Modifier.fillMaxSize()) {
        AppBackground()
        Scaffold(
            containerColor = Color.Transparent,
            contentColor = colors.textPrimary,
            topBar = {
                CenterAlignedTopAppBar(
                    title = { Text(text = title, style = MaterialTheme.typography.titleLarge) },
                    navigationIcon = {
                        IconButton(onClick = onBack) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                                contentDescription = stringResource(R.string.clean_back)
                            )
                        }
                    },
                    colors = TopAppBarDefaults.centerAlignedTopAppBarColors(
                        containerColor = colors.bar,
                        scrolledContainerColor = colors.bar,
                        titleContentColor = colors.textPrimary,
                        navigationIconContentColor = colors.textPrimary
                    )
                )
            },
            bottomBar = { ActionDock(actions = dockActions) }
        ) { innerPadding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding)
                    .consumeWindowInsets(innerPadding)
                    .imePadding()
                    .pointerInput(Unit) { detectTapGestures(onTap = { focusManager.clearFocus() }) }
                    .verticalScroll(rememberScrollState())
                    .padding(Spacing.screen),
                verticalArrangement = Arrangement.spacedBy(Spacing.cardGap),
                content = content
            )
        }
    }
}

/** Small explanatory text between the cards. */
@Composable
internal fun ScreenNote(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodySmall,
        color = VeilixTheme.colors.textSecondary,
        modifier = Modifier.padding(horizontal = Spacing.xs)
    )
}
