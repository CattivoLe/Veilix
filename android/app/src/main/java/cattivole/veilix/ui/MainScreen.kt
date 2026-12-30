package cattivole.veilix.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.lifecycle.viewmodel.compose.viewModel
import cattivole.veilix.R
import cattivole.veilix.core.format.Payload
import cattivole.veilix.ui.clean.CleanPhotoActivity
import cattivole.veilix.ui.components.ActionDock
import cattivole.veilix.ui.components.AppBackground
import cattivole.veilix.ui.components.CarrierFill
import cattivole.veilix.ui.components.CleanPhotoCard
import cattivole.veilix.ui.components.DockAction
import cattivole.veilix.ui.components.ExportWarningSheet
import cattivole.veilix.ui.components.ExtractedFileSection
import cattivole.veilix.ui.components.ExtractedTextSection
import cattivole.veilix.ui.components.ImagePickerCard
import cattivole.veilix.ui.components.ImageSourceChooser
import cattivole.veilix.ui.components.LoadingOverlay
import cattivole.veilix.ui.components.LockoutBanner
import cattivole.veilix.ui.components.MessageCard
import cattivole.veilix.ui.components.PasswordCard
import cattivole.veilix.ui.components.PhotoCompressionSheet
import cattivole.veilix.ui.components.SettingsCard
import cattivole.veilix.ui.components.StagedAttachment
import cattivole.veilix.ui.components.StatusBannerView
import cattivole.veilix.ui.components.TertiaryActionButton
import cattivole.veilix.ui.components.VoiceNoteSheet
import cattivole.veilix.ui.components.veilixFieldColors
import cattivole.veilix.ui.theme.Spacing
import cattivole.veilix.ui.theme.VeilixShapes
import cattivole.veilix.ui.theme.VeilixTheme
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType

/** What "Load from files" offers: images and the ZIPs Veilix shares them in. */
private val CARRIER_FILE_TYPES = arrayOf("image/*", "application/zip", "application/x-zip-compressed")

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainScreen(vm: MainViewModel = viewModel(), onInvite: () -> Unit = {}) {
    val context = LocalContext.current

    // Photo Picker — no permission needed, runs out-of-process (Android's
    // equivalent of iOS PHPickerViewController).
    val photoPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickVisualMedia()
    ) { uri ->
        if (uri != null) vm.onImageSelected(uri)
    }

    // SAF picker for opening an image from arbitrary storage (Drive, Files).
    // ZIPs are offered too: "Share as ZIP" wraps the PNG so messengers don't
    // recompress it, and loadImage unpacks it.
    val imageFilePicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) vm.onImageSelected(uri)
    }

    // SAF file picker for attachment payload (any file type).
    val attachmentPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            val name = queryDisplayName(context, uri) ?: "attachment"
            vm.onAttachmentSelected(uri, name)
        }
    }

    // Photo Picker for "Attach photo": the photo is recompressed, not embedded as is.
    val attachPhotoPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickVisualMedia()
    ) { uri ->
        if (uri != null) vm.onPhotoPicked(uri)
    }

    // Camera capture: take photo into a pre-allocated FileProvider URI.
    var pendingCameraUri by remember { mutableStateOf<Uri?>(null) }
    val cameraLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.TakePicture()
    ) { success ->
        val uri = pendingCameraUri
        if (success && uri != null) vm.onImageSelected(uri, fromCamera = true)
        pendingCameraUri = null
    }

    val cameraPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            val uri = vm.prepareCameraOutputUri()
            if (uri != null) {
                pendingCameraUri = uri
                cameraLauncher.launch(uri)
            }
        } else {
            vm.onCameraPermissionDenied()
        }
    }

    fun startCameraCapture() {
        val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
                PackageManager.PERMISSION_GRANTED
        if (granted) {
            val uri = vm.prepareCameraOutputUri()
            if (uri != null) {
                pendingCameraUri = uri
                cameraLauncher.launch(uri)
            }
        } else {
            cameraPermissionLauncher.launch(Manifest.permission.CAMERA)
        }
    }

    // Microphone for "Record voice", asked on first use.
    val microphonePermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted -> vm.onMicrophonePermissionResult(granted) }

    fun startVoiceNote() {
        val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
        when {
            granted -> vm.onRecordVoiceTapped()
            vm.shouldRequestMicrophone -> microphonePermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            else -> vm.onMicrophoneDenied()
        }
    }

    var showSourceChooser by remember { mutableStateOf(false) }

    // Image export and extracted-file save both write directly through
    // MediaStore.Downloads in the view-model. Only the ZIP for messengers
    // goes out through the system share sheet.
    val shareLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { /* ignore result */ }

    LaunchedEffect(vm.pendingShareIntent) {
        val intent = vm.pendingShareIntent ?: return@LaunchedEffect
        shareLauncher.launch(intent)
        vm.onShareIntentLaunched()
    }

    // A tap on empty space or leaving the app drops focus from the message
    // and password fields, so the caret and the keyboard don't linger.
    val focusManager = LocalFocusManager.current
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) focusManager.clearFocus()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    val colors = VeilixTheme.colors
    val hasHiddenData = vm.probe?.hasHiddenData == true
    val canEncode = vm.selectedBitmap != null &&
        (vm.attachedFile != null || vm.message.isNotEmpty()) &&
        !hasHiddenData
    // The wait after wrong passwords is about guessing them; a contact's key
    // can't be guessed.
    val decryptEnabled = !vm.isLoading && !vm.contacts.isBusy &&
        !(vm.decodeNeedsPassword && vm.password.isEmpty()) &&
        (vm.usesContact || !vm.isDecodeLocked)
    val justEmbedded = vm.encodedBitmap != null

    // The dock holds the main action of the current state; the rest of the
    // availability logic is the view-model's, unchanged.
    val dockActions = buildList {
        when {
            justEmbedded -> {
                add(DockAction(stringResource(R.string.action_export), vm::onExportRequested, !vm.isLoading, DockAction.Style.Primary))
                add(DockAction(stringResource(R.string.action_share_zip), vm::onShareZip, !vm.isLoading, DockAction.Style.Tonal))
            }
            canEncode -> add(
                DockAction(
                    label = stringResource(
                        if (vm.attachedFile != null) R.string.action_embed_file else R.string.action_embed_text
                    ),
                    onClick = vm::onEmbedTapped,
                    enabled = !vm.isLoading,
                    style = DockAction.Style.Primary
                )
            )
            vm.canDecode -> add(
                DockAction(
                    label = stringResource(R.string.action_decrypt),
                    onClick = { focusManager.clearFocus(); vm.onDecode() },
                    enabled = decryptEnabled,
                    // Gradient only when the image surely carries data.
                    style = if (hasHiddenData) DockAction.Style.Primary else DockAction.Style.Tonal
                )
            )
        }
    }

    Box(Modifier.fillMaxSize()) {
        AppBackground()

        Scaffold(
            containerColor = Color.Transparent,
            contentColor = colors.textPrimary,
            topBar = {
                CenterAlignedTopAppBar(
                    title = {
                        Text(
                            text = stringResource(R.string.app_name),
                            style = MaterialTheme.typography.titleLarge
                        )
                    },
                    colors = TopAppBarDefaults.centerAlignedTopAppBarColors(
                        containerColor = colors.bar,
                        scrolledContainerColor = colors.bar,
                        titleContentColor = colors.textPrimary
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
                    // The dock rides above the keyboard; without a dock the
                    // content makes room for it itself.
                    .imePadding()
                    .pointerInput(Unit) { detectTapGestures(onTap = { focusManager.clearFocus() }) }
                    .verticalScroll(rememberScrollState())
                    .padding(Spacing.screen),
                verticalArrangement = Arrangement.spacedBy(Spacing.cardGap)
            ) {
                ImagePickerCard(
                    bitmap = vm.encodedBitmap ?: vm.selectedBitmap,
                    onTap = { showSourceChooser = true },
                    hiddenData = vm.probe?.takeIf { it.hasHiddenData }
                )

                if (vm.selectedBitmap == null) {
                    CleanPhotoCard(onClick = { context.startActivity(Intent(context, CleanPhotoActivity::class.java)) })
                }

                // In decrypt mode (image already carries hidden data), skip the
                // embed-side UI entirely.
                if (!hasHiddenData) {
                    val attached = vm.attachedFile
                    MessageCard(
                        message = vm.message,
                        onMessageChange = vm::onMessageChange,
                        attachment = attached?.let {
                            StagedAttachment(
                                name = it.name,
                                sizeBytes = it.data.size.toLong(),
                                thumbnail = it.photo?.thumbnail,
                                voiceDurationMs = it.voice?.durationMs,
                                onClick = when {
                                    it.photo != null -> vm::onEditPhotoAttachment
                                    it.voice != null -> vm::onEditVoiceAttachment
                                    else -> null
                                },
                                onRemove = vm::onRemoveAttachment
                            )
                        },
                        fill = if (vm.capacityBytes > 0) {
                            CarrierFill(
                                usedBytes = vm.usedBytes,
                                capacityBytes = vm.capacityBytes,
                                approxCharsRemaining = vm.approxCharsRemaining(),
                                warnsAboutDetectability = vm.encryption.requiresPassword
                            )
                        } else null,
                        onAttachFile = { attachmentPicker.launch(arrayOf("*/*")) },
                        onAttachPhoto = {
                            attachPhotoPicker.launch(
                                PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                            )
                        },
                        onRecordVoice = ::startVoiceNote
                    )
                }

                val requiresPasswordFromProbe = vm.probe?.requiresPassword == true
                if (vm.encryption.requiresPassword || requiresPasswordFromProbe) {
                    PasswordCard(
                        usesContact = vm.usesContact,
                        onUsesContactChange = if (vm.canChooseContact) vm::onClosesWithContactChange else null,
                        contactName = vm.contacts.selected?.name,
                        onChooseContact = { focusManager.clearFocus(); vm.contacts.showList() },
                        value = vm.password,
                        onValueChange = { vm.password = it },
                        forExtraction = requiresPasswordFromProbe,
                        visible = vm.isPasswordVisible,
                        onVisibleChange = { vm.isPasswordVisible = it },
                        onGenerate = vm::generatePassword
                    )
                }

                SettingsCard(
                    encryption = vm.encryption,
                    onEncryptionChange = vm::onEncryptionChange,
                    compression = vm.compression,
                    onCompressionChange = vm::onCompressionChange,
                    imageSize = vm.imageSize,
                    onImageSizeChange = vm::updateImageSize,
                    expanded = vm.settingsExpanded,
                    onToggleExpanded = { vm.settingsExpanded = !vm.settingsExpanded }
                )

                // Live lockout countdown — replaces the regular statusBanner
                // while a decode lock is in effect.
                val contactsNotice = vm.contacts.screenNotice?.takeIf { vm.usesContact }
                if (contactsNotice != null) {
                    StatusBannerView(StatusBanner(StatusBanner.Kind.Error, stringResource(contactsNotice)))
                } else if (vm.isDecodeLocked && !vm.usesContact) {
                    LockoutBanner(
                        untilMs = vm.decodeLockedUntilMs,
                        onExpire = vm::onLockoutExpired
                    )
                } else {
                    vm.statusBanner?.let { banner -> StatusBannerView(banner = banner) }
                }

                when (val payload = vm.extractedPayload) {
                    is Payload.Text -> ExtractedTextSection(
                        text = payload.text,
                        onClear = vm::onClearExtracted,
                        origin = vm.extractedOrigin
                    )
                    is Payload.File -> ExtractedFileSection(
                        name = payload.name,
                        sizeBytes = payload.data.size.toLong(),
                        onSave = vm::saveExtractedFileToDownloads,
                        onClear = vm::onClearExtracted,
                        preview = vm.extractedPreview,
                        audioPlayer = vm.extractedPlayer,
                        origin = vm.extractedOrigin
                    )
                    null -> Unit
                }

                // Hints that belong to the dock's action stay in the content, just above it.
                if (justEmbedded) {
                    Hint(stringResource(R.string.export_zip_hint))
                    if (!vm.isEncodedForContact) {
                        TertiaryActionButton(
                            label = stringResource(R.string.invite_question),
                            onClick = { focusManager.clearFocus(); onInvite() }
                        )
                    }
                    if (vm.canDecode) {
                        TertiaryActionButton(
                            label = stringResource(R.string.action_decrypt),
                            onClick = { focusManager.clearFocus(); vm.onDecode() },
                            enabled = decryptEnabled
                        )
                    }
                } else {
                    vm.decodeHint()?.let { Hint(it) }
                }
            }
        }

        if (vm.isLoading) {
            LoadingOverlay(title = stringResource(vm.loadingTitleRes))
        }
    }

    if (vm.showExportWarning) {
        ExportWarningSheet(
            dontShowAgain = vm.hideExportWarning,
            onDontShowAgainChange = vm::updateHideExportWarning,
            onCancel = vm::onExportCancelled,
            onContinue = vm::onExportConfirmed
        )
    }

    vm.photoSheet?.let { sheet ->
        val result = sheet.result
        PhotoCompressionSheet(
            settings = sheet.settings,
            preview = result?.preview,
            resultBytes = result?.jpeg?.size,
            usedBytes = result?.let { vm.photoUsedBytes(it.jpeg.size) },
            capacityBytes = vm.capacityBytes,
            warnsAboutDetectability = vm.encryption.requiresPassword,
            isRendering = sheet.isRendering,
            isFitting = sheet.isFitting,
            fitFailed = sheet.fitFailed,
            onSettingsChange = vm::onPhotoSettingsChange,
            onFit = vm::onPhotoFit,
            onAttach = vm::onPhotoAttach,
            onDismiss = vm::onPhotoSheetDismissed
        )
    }

    vm.voiceSheet?.let { sheet ->
        VoiceNoteSheet(
            sheet = sheet,
            capacityBytes = vm.capacityBytes,
            quietSeconds = vm.voiceQuietSeconds(),
            hasPassword = vm.encryption.requiresPassword,
            player = vm.voicePlayer,
            onStart = vm::onVoiceStart,
            onStop = vm::onVoiceStop,
            onRerecord = vm::onVoiceRerecord,
            onAttach = vm::onVoiceAttach,
            onDismiss = vm::onVoiceSheetDismissed
        )
    }

    if (vm.showPasswordConfirmation) {
        AlertDialog(
            onDismissRequest = vm::onPasswordConfirmationCancelled,
            containerColor = colors.sheet,
            title = {
                Text(
                    text = stringResource(R.string.field_repeat_password),
                    style = MaterialTheme.typography.titleLarge,
                    color = colors.textPrimary
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.m)) {
                    Text(
                        text = stringResource(R.string.field_repeat_password_reason),
                        style = MaterialTheme.typography.bodyMedium,
                        color = colors.textSecondary
                    )
                    OutlinedTextField(
                        value = vm.repeatedPassword,
                        onValueChange = { vm.repeatedPassword = it },
                        singleLine = true,
                        placeholder = { Text(stringResource(R.string.field_password)) },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
                        visualTransformation = PasswordVisualTransformation(),
                        shape = VeilixShapes.field,
                        colors = veilixFieldColors()
                    )
                }
            },
            confirmButton = {
                TertiaryActionButton(
                    label = stringResource(R.string.export_continue),
                    onClick = vm::onPasswordRepeated
                )
            },
            dismissButton = {
                TertiaryActionButton(
                    label = stringResource(R.string.export_cancel),
                    onClick = vm::onPasswordConfirmationCancelled,
                    color = colors.textSecondary
                )
            }
        )
    }

    if (showSourceChooser) {
        ImageSourceChooser(
            onPickGallery = {
                photoPicker.launch(
                    PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                )
            },
            onTakePhoto = { startCameraCapture() },
            onPickFile = { imageFilePicker.launch(CARRIER_FILE_TYPES) },
            onDismiss = { showSourceChooser = false }
        )
    }
}

/** Small explanatory text under the cards. */
@Composable
private fun Hint(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodySmall,
        color = VeilixTheme.colors.textSecondary,
        modifier = Modifier.padding(horizontal = Spacing.xs)
    )
}

/** Look up the user-visible filename for an arbitrary content:// URI. */
private fun queryDisplayName(context: android.content.Context, uri: Uri): String? {
    return try {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
    } catch (_: Throwable) { null }
}
