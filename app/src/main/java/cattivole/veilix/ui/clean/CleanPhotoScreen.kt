package cattivole.veilix.ui.clean

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import cattivole.veilix.R
import cattivole.veilix.ui.clean.CleanPhotoViewModel.Phase
import cattivole.veilix.ui.components.ActionDock
import cattivole.veilix.ui.components.AppBackground
import cattivole.veilix.ui.components.DockAction
import cattivole.veilix.ui.components.ImageSourceChooser
import cattivole.veilix.ui.components.LoadingOverlay
import cattivole.veilix.ui.components.PickerPlaceholder
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixTheme

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CleanPhotoScreen(vm: CleanPhotoViewModel, onClose: () -> Unit) {
    val colors = VeilixTheme.colors
    var showSourceChooser by remember { mutableStateOf(false) }

    val galleryPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickMultipleVisualMedia()
    ) { uris -> vm.onPhotosSelected(uris) }
    val filePicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenMultipleDocuments()
    ) { uris -> vm.onPhotosSelected(uris) }

    val shareLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { /* the copies stay until the screen closes */ }
    LaunchedEffect(vm.pendingShareIntent) {
        val intent = vm.pendingShareIntent ?: return@LaunchedEffect
        shareLauncher.launch(intent)
        vm.onShareIntentLaunched()
    }

    val dockActions = when (vm.phase) {
        Phase.READY -> if (vm.photos.any { it.findings != null }) {
            listOf(DockAction(stringResource(R.string.clean_action), vm::onClean, true, DockAction.Style.Primary))
        } else emptyList()
        Phase.DONE -> listOf(
            DockAction(stringResource(R.string.clean_share), vm::onShare, !vm.isSaving, DockAction.Style.Primary),
            DockAction(stringResource(R.string.clean_save), vm::onSave, !vm.isSaving, DockAction.Style.Tonal)
        )
        else -> emptyList()
    }

    Box(Modifier.fillMaxSize()) {
        AppBackground()

        Scaffold(
            containerColor = Color.Transparent,
            contentColor = colors.textPrimary,
            topBar = {
                CenterAlignedTopAppBar(
                    title = {
                        Text(text = stringResource(R.string.clean_title), style = MaterialTheme.typography.titleLarge)
                    },
                    navigationIcon = {
                        IconButton(onClick = onClose) {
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
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding)
                    .consumeWindowInsets(innerPadding),
                contentPadding = PaddingValues(Spacing.screen),
                verticalArrangement = Arrangement.spacedBy(Spacing.cardGap)
            ) {
                if (vm.phase == Phase.EMPTY) {
                    item {
                        PickerPlaceholder(
                            label = stringResource(R.string.clean_choose),
                            onTap = { showSourceChooser = true }
                        )
                    }
                    item { Note(stringResource(R.string.clean_intro)) }
                }

                // The outcome comes first: with many photos the end is far away.
                vm.banner?.let { banner -> item { StatusBannerView(banner = banner) } }

                itemsIndexed(vm.photos) { _, photo -> PhotoReportCard(photo) }

                if (vm.phase != Phase.DONE) {
                    item { Note(stringResource(R.string.clean_hidden_message_warning)) }
                }
                item { Note(stringResource(R.string.clean_visible_note)) }

                if (vm.phase == Phase.READY || vm.phase == Phase.DONE) {
                    item {
                        TertiaryActionButton(
                            label = stringResource(R.string.clean_choose_other),
                            onClick = { showSourceChooser = true },
                            enabled = !vm.isSaving,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }
        }

        when {
            vm.phase == Phase.READING -> LoadingOverlay(title = stringResource(R.string.clean_reading))
            vm.phase == Phase.CLEANING -> LoadingOverlay(title = stringResource(R.string.clean_cleaning))
            vm.isSaving -> LoadingOverlay(title = stringResource(R.string.status_processing))
        }
    }

    if (showSourceChooser) {
        ImageSourceChooser(
            onPickGallery = {
                galleryPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
            },
            onPickFile = { filePicker.launch(arrayOf("image/*")) },
            onDismiss = { showSourceChooser = false }
        )
    }
}

@Composable
private fun Note(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodySmall,
        color = VeilixTheme.colors.textSecondary,
        modifier = Modifier.padding(horizontal = Spacing.xs)
    )
}
