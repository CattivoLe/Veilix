package cattivole.veilix.ui

import android.app.Application
import android.content.ContentResolver
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.SystemClock
import android.util.Base64
import android.webkit.MimeTypeMap
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import cattivole.veilix.R
import cattivole.veilix.core.AttemptDelay
import cattivole.veilix.core.PasswordGenerator
import cattivole.veilix.core.audio.VoiceNoteBudget
import cattivole.veilix.core.bitmap.BitmapPixels
import cattivole.veilix.core.bitmap.RgbaBuffer
import cattivole.veilix.core.compression.CompressionService
import cattivole.veilix.core.crypto.PairingSession
import cattivole.veilix.core.format.AudioNoteCompactor
import cattivole.veilix.core.format.AudioNoteFormat
import cattivole.veilix.core.format.ImageSourceFormat
import cattivole.veilix.core.format.Payload
import cattivole.veilix.core.format.PayloadEnvelope
import cattivole.veilix.core.format.PayloadHeader
import cattivole.veilix.core.format.ZipArchive
import cattivole.veilix.core.image.PhotoCompressionSettings
import cattivole.veilix.core.image.PhotoFitSearch
import cattivole.veilix.core.image.PreviewPolicy
import cattivole.veilix.core.stego.CompressionAlgorithm
import cattivole.veilix.core.stego.ContactDirection
import cattivole.veilix.core.stego.EncryptionAlgorithm
import cattivole.veilix.core.stego.ImageSizePolicy
import cattivole.veilix.core.stego.StegoError
import cattivole.veilix.core.stego.StegoOptions
import cattivole.veilix.core.stego.StegoSecret
import cattivole.veilix.core.stego.SteganographyService
import cattivole.veilix.data.CleanedCopies
import cattivole.veilix.data.ContactStore
import cattivole.veilix.data.ContactsAttempts
import cattivole.veilix.data.DirectoryFiles
import cattivole.veilix.data.DuressGuard
import cattivole.veilix.data.KeystoreOwnerKey
import cattivole.veilix.data.PhotoExport
import cattivole.veilix.data.UserPrefs
import cattivole.veilix.ui.audio.AudioNotePlayer
import cattivole.veilix.ui.audio.VoiceRecorder
import cattivole.veilix.ui.contacts.ContactsModel
import cattivole.veilix.ui.contacts.OwnerPrompt
import cattivole.veilix.ui.image.CarrierDecoder
import cattivole.veilix.ui.image.ImagePreviewDecoder
import cattivole.veilix.ui.image.PhotoAttachmentCompressor
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID

/**
 * Single source of truth for the main screen. Holds Compose-observable
 * state, runs all stego/io work off the main thread, and persists user
 * preferences and decode back-off state through [UserPrefs].
 */
class MainViewModel(application: Application) : AndroidViewModel(application) {

    private val prefs = UserPrefs(application)

    // ─── Image state ──────────────────────────────────────────────────
    var selectedBitmap by mutableStateOf<Bitmap?>(null)
        private set
    /** What the picked file really is; drives the "compression destroyed it" notice. */
    var selectedFormat by mutableStateOf(ImageSourceFormat.UNKNOWN)
        private set
    var encodedBitmap by mutableStateOf<Bitmap?>(null)
        private set
    /** The exact PNG bytes checked after embedding — exported as is. */
    private var encodedPng: ByteArray? = null
    /** The new image is for a contact, who has Veilix already. */
    var isEncodedForContact by mutableStateOf(false)
        private set
    var probe by mutableStateOf<SteganographyService.ProbeResult?>(null)
        private set

    // ─── Contacts ─────────────────────────────────────────────────────
    /** The system screen where the owner confirms who they are. */
    val ownerPrompt = OwnerPrompt(application)
    val contacts: ContactsModel
    /** Chosen on the card: a password, or a key shared with a contact. */
    var closesWithContact by mutableStateOf(false)
        private set
    /** An old image whose readable header says it takes a password. */
    private var isPasswordImage by mutableStateOf(false)

    // ─── Form state ───────────────────────────────────────────────────
    var message by mutableStateOf("")
    var password by mutableStateOf("")
    var isPasswordVisible by mutableStateOf(false)
    var encryption by mutableStateOf(EncryptionAlgorithm.AES_GCM)
    var compression by mutableStateOf(CompressionAlgorithm.ZLIB)
    var imageSize by mutableStateOf(ImageSizePolicy.fromRaw(prefs.imageSizeRaw))
        private set
    /** "Settings" row; collapsed by default, kept for the session only. */
    var settingsExpanded by mutableStateOf(false)

    // A typo in a hidden password would make the message unrecoverable, so
    // it's typed twice unless the user could see it or it was generated.
    var showPasswordConfirmation by mutableStateOf(false)
        private set
    var repeatedPassword by mutableStateOf("")
    private var confirmedPassword: String? = null

    // ─── Attachment (file payload) ────────────────────────────────────
    var attachedFile by mutableStateOf<AttachedFile?>(null)
        private set

    // ─── Photo attachment ─────────────────────────────────────────────
    /** Compression screen for a photo from the gallery; null while closed. */
    var photoSheet by mutableStateOf<PhotoSheet?>(null)
        private set
    /** Last used, so the next photo starts with the same choice. */
    private var photoSettings: PhotoCompressionSettings
        get() = PhotoCompressionSettings.fromStored(prefs.photoAttachmentMaxEdge, prefs.photoAttachmentQuality)
        set(value) {
            prefs.photoAttachmentMaxEdge = value.maxEdge
            prefs.photoAttachmentQuality = value.quality
        }

    // ─── Voice note ───────────────────────────────────────────────────
    /** Recording screen; null while closed. */
    var voiceSheet by mutableStateOf<VoiceSheet?>(null)
        private set
    /** Plays the recording on the voice note screen. */
    val voicePlayer = AudioNotePlayer(viewModelScope)
    private val recorder = VoiceRecorder(application)
    /**
     * Refused once already: Android may not show the dialog again, so the
     * next tap explains where to allow it instead of silently doing nothing.
     */
    private var microphoneDenied = false

    // ─── Result + status ──────────────────────────────────────────────
    var extractedPayload by mutableStateOf<Payload?>(null)
        private set
    /** "From: Masha" or "You → Masha" for a message a contact's key opened. */
    var extractedOrigin by mutableStateOf<String?>(null)
        private set
    /** Picture of an extracted file whose bytes are an image; decoded in the background. */
    var extractedPreview by mutableStateOf<Bitmap?>(null)
        private set
    /** Player for an extracted file that turns out to be a voice note; shown once loaded. */
    val extractedPlayer = AudioNotePlayer(viewModelScope)
    var statusBanner by mutableStateOf<StatusBanner?>(null)
        private set

    // ─── Loader ───────────────────────────────────────────────────────
    var isLoading by mutableStateOf(false)
        private set
    var loadingTitleRes by mutableStateOf(R.string.status_processing)
        private set

    // ─── Capacity & used bytes ────────────────────────────────────────
    var capacityBytes by mutableStateOf(0)
        private set
    var usedBytes by mutableStateOf(0)
        private set

    // ─── Decode back-off (persisted) ──────────────────────────────────
    // This slows down guessing on this device only: anyone who has the image
    // can attack it elsewhere, so the real protection against brute force is
    // the key derivation. It therefore applies per image and forgets old
    // failures rather than locking the user out of everything.
    var decodeLockedUntilMs by mutableStateOf(prefs.decodeLockedUntilMs)
        private set
    val isDecodeLocked: Boolean
        get() = decodeLockedUntilMs > System.currentTimeMillis() &&
            currentImageId == prefs.decodeFailureImageId

    // ─── Export ───────────────────────────────────────────────────────
    var showExportWarning by mutableStateOf(false)
        private set
    /** System share sheet for the ZIP; the UI launches it and reports back. */
    var pendingShareIntent by mutableStateOf<Intent?>(null)
        private set
    var hideExportWarning by mutableStateOf(prefs.hideExportWarning)

    private var probeJob: Job? = null
    private var usageJob: Job? = null
    private var photoJob: Job? = null
    private var previewJob: Job? = null
    private var voiceJob: Job? = null
    private var backgroundedAtMs: Long? = null

    init {
        val files = DirectoryFiles(File(application.noBackupFilesDir, "contacts"))
        val store = ContactStore(files)
        val attempts = ContactsAttempts(prefs.contactsAttempts)
        val ownerKey = KeystoreOwnerKey(application, ownerPrompt::confirm)
        val guard = DuressGuard(files, object : DuressGuard.Storage {
            override fun deleteKey() = ownerKey.delete()
            override fun deleteFiles() {
                store.delete()
                attempts.clear()
                application.cacheDir.listFiles()?.forEach { it.deleteRecursively() }
                VoiceRecorder.clearLeftovers(application)
            }
        })
        // Before anything else: this may be the rest of an interrupted wipe.
        guard.prepare()
        contacts = ContactsModel(
            scope = viewModelScope,
            store = store,
            ownerKey = ownerKey,
            guard = guard,
            attempts = attempts,
            newSession = { PairingSession(clock = SystemClock::elapsedRealtime) },
            clearOpenSecrets = { withContext(Dispatchers.Main.immediate) { eraseOpenSecrets(keepsPassword = false) } }
        )

        // Nothing can be mid-share at launch, so whatever is here was orphaned
        // when the app was killed with a share sheet open.
        viewModelScope.launch(Dispatchers.IO) {
            exportsDir().deleteRecursively()
            CleanedCopies.clearLeftovers(application)
        }
        // Left by a recording the app died in. Done right here rather than in
        // the background, so it can't race a recording started straight away.
        VoiceRecorder.clearLeftovers(application)
        forgetExpiredDecodeFailures()
    }

    override fun onCleared() {
        recorder.cancel()
        voicePlayer.release()
        extractedPlayer.release()
    }

    // ─── Derived UI state ─────────────────────────────────────────────

    /** An unmarked image while the user isn't composing anything of their own. */
    private val isIdleOnUnmarkedImage: Boolean
        get() = probe?.hasHiddenData == false && message.isEmpty() &&
            attachedFile == null && extractedPayload == null

    /**
     * A password-protected image gives no sign of what it holds, so any image
     * in a format that could carry data might be one.
     */
    val mayHoldProtectedData: Boolean
        get() = isIdleOnUnmarkedImage && encryption.requiresPassword && selectedFormat.canCarryData

    val canDecode: Boolean
        get() = probe?.hasHiddenData == true || mayHoldProtectedData

    val decodeNeedsPassword: Boolean
        get() = !usesContact && (probe?.hasHiddenData != true || probe?.requiresPassword == true)

    /** An old marked image can only be opened with its password, so there's no choice. */
    val canChooseContact: Boolean get() = !isPasswordImage

    val usesContact: Boolean
        get() = closesWithContact && canChooseContact && encryption.requiresPassword

    /** Text shown under Decrypt, or null. */
    fun decodeHint(): String? {
        if (!isIdleOnUnmarkedImage) return null
        // The contact card says it already.
        if (mayHoldProtectedData && usesContact) return null
        if (mayHoldProtectedData) return ctxStr(R.string.status_stealth_hint)
        return selectedFormat.lossyName?.let {
            getApplication<Application>().getString(R.string.status_cannot_carry_data, it)
        }
    }

    private val currentImageId: String
        get() = probe?.salt?.let { Base64.encodeToString(it, Base64.NO_WRAP) } ?: ""

    // ─── Setters that persist or recompute side-effects ───────────────

    fun updateImageSize(p: ImageSizePolicy) {
        imageSize = p
        prefs.imageSizeRaw = p.rawValue
        recomputeCapacity()
    }

    fun updateHideExportWarning(value: Boolean) {
        hideExportWarning = value
        prefs.hideExportWarning = value
    }

    fun onClosesWithContactChange(value: Boolean) {
        closesWithContact = value
        statusBanner = null
        contacts.clearNotice()
    }

    fun onClearStatus()    { statusBanner = null }
    fun onClearExtracted() { showExtracted(null) }
    fun onLockoutExpired() {
        prefs.decodeLockedUntilMs = 0L
        decodeLockedUntilMs = 0L
    }

    // ─── App lifecycle ────────────────────────────────────────────────

    /** Secrets are wiped if the app stays in the background this long. */
    fun onAppBackgrounded() {
        if (backgroundedAtMs == null) backgroundedAtMs = System.currentTimeMillis()
        // No recording in the background; what's been said so far is kept.
        onVoiceStop()
        voicePlayer.pause()
        extractedPlayer.pause()
        // Unlike what's on this screen, contacts don't wait a minute.
        contacts.onBackground()
    }

    fun onAppForegrounded() {
        contacts.onForeground()
        val since = backgroundedAtMs
        backgroundedAtMs = null
        if (since != null && System.currentTimeMillis() - since >= SECRETS_CLEAR_DELAY_MS) clearSecrets()
        // Back from the share sheet: the ZIP has been handed over or dropped.
        if (pendingShareIntent == null) viewModelScope.launch(Dispatchers.IO) { exportsDir().deleteRecursively() }
    }

    private fun clearSecrets() {
        val hadSecrets = password.isNotEmpty() || message.isNotEmpty() ||
            attachedFile != null || extractedPayload != null || photoSheet != null || voiceSheet != null
        if (!hadSecrets) return
        password = ""
        isPasswordVisible = false
        clearTypedAndOpened()
        statusBanner = StatusBanner(StatusBanner.Kind.Info, ctxStr(R.string.status_secrets_cleared))
    }

    private fun clearTypedAndOpened() {
        confirmedPassword = null
        repeatedPassword = ""
        showPasswordConfirmation = false
        message = ""
        attachedFile = null
        closePhotoSheet()
        closeVoiceSheet()
        showExtracted(null)
        recomputeUsedBytes()
    }

    /**
     * This screen's part of a wipe. It says nothing about it, and what it
     * leaves alone is left on purpose: an ordinary mistake wouldn't change
     * the picture, the status or the password being typed.
     */
    private fun eraseOpenSecrets(keepsPassword: Boolean) {
        if (!keepsPassword) password = ""
        clearTypedAndOpened()
        SensitiveClipboard.clear(getApplication())
    }

    // ─── Intents from UI ──────────────────────────────────────────────

    /** Photo Picker / SAF result OR incoming Intent VIEW/SEND uri. */
    fun onImageSelected(uri: Uri, fromCamera: Boolean = false) {
        probeJob?.cancel()
        val ctx = getApplication<Application>()
        encodedBitmap = null
        encodedPng = null
        showExtracted(null)
        statusBanner = null
        contacts.clearNotice()
        probe = null
        isPasswordImage = false

        probeJob = viewModelScope.launch {
            startLoading(R.string.status_analyzing)
            val loaded = loadImage(ctx.contentResolver, uri)
            selectedBitmap = loaded?.first
            selectedFormat = when {
                fromCamera -> ImageSourceFormat.CAMERA
                else -> loaded?.second ?: ImageSourceFormat.UNKNOWN
            }
            recomputeCapacity()
            recomputeUsedBytes()
            val bmp = loaded?.first
            if (bmp == null) {
                stopLoading()
                statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_image_process))
                return@launch
            }

            val result = withContext(Dispatchers.Default) {
                val rgba = BitmapPixels.toRgba(bmp)
                SteganographyService.probe(rgba.pixels, rgba.width, rgba.height)
            }
            stopLoading()
            probe = result
            isPasswordImage = result.requiresPassword

            if (result.hasHiddenData && (result.encryption?.requiresPassword == true)) {
                statusBanner = StatusBanner(StatusBanner.Kind.Info, ctxStr(R.string.status_enter_password))
            }
        }
    }

    /** File-picker result for attachment. */
    fun onAttachmentSelected(uri: Uri, displayName: String) {
        val ctx = getApplication<Application>()
        viewModelScope.launch {
            startLoading(R.string.status_processing)
            val bytes = withContext(Dispatchers.IO) {
                try {
                    ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                } catch (_: Throwable) { null }
            }
            stopLoading()
            if (bytes == null) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_image_process))
                return@launch
            }
            attachedFile = AttachedFile(displayName, bytes)
            message = ""    // mutually exclusive with text
            recomputeUsedBytes()
        }
    }

    fun onRemoveAttachment() {
        attachedFile = null     // the photo's source goes with it
        recomputeUsedBytes()
    }

    // ─── Photo attachment ─────────────────────────────────────────────

    /** Photo Picker result for "Attach photo": opens the compression screen. */
    fun onPhotoPicked(uri: Uri) {
        val ctx = getApplication<Application>()
        viewModelScope.launch {
            startLoading(R.string.status_processing)
            val bytes = withContext(Dispatchers.IO) {
                try {
                    ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                } catch (_: Throwable) { null }
            }
            stopLoading()
            if (bytes == null || bytes.isEmpty()) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_image_process))
                return@launch
            }
            openPhotoSheet(bytes, photoSettings)
        }
    }

    /** Tap on an attached photo: back to its compression screen with the same source. */
    fun onEditPhotoAttachment() {
        val origin = attachedFile?.photo ?: return
        openPhotoSheet(origin.source, origin.settings)
    }

    fun onPhotoSettingsChange(settings: PhotoCompressionSettings) {
        val sheet = photoSheet ?: return
        if (sheet.isFitting || settings == sheet.settings) return
        photoSettings = settings
        photoSheet = sheet.copy(settings = settings, fitFailed = false)
        renderPhoto(PHOTO_DEBOUNCE_MS)
    }

    /** Largest settings that fit the carrier; see [PhotoFitSearch.fit]. */
    fun onPhotoFit() {
        val sheet = photoSheet ?: return
        val capacity = capacityBytes
        if (capacity <= 0 || sheet.isFitting) return
        val hasPassword = encryption.requiresPassword
        photoJob?.cancel()
        photoSheet = sheet.copy(isFitting = true, fitFailed = false)
        photoJob = viewModelScope.launch {
            val fitted = try {
                withContext(Dispatchers.Default) {
                    val job = coroutineContext.job
                    val decoded = HashMap<Int, Bitmap>()
                    try {
                        PhotoFitSearch.fit(sheet.settings, capacity, hasPassword) { edge, quality ->
                            job.ensureActive()
                            val bitmap = decoded.getOrPut(edge) { PhotoAttachmentCompressor.decodeScaled(sheet.source, edge) }
                            PhotoAttachmentCompressor.encodeJpeg(bitmap, quality).size
                        }
                    } finally {
                        decoded.values.forEach(Bitmap::recycle)
                    }
                }
            } catch (e: CancellationException) {
                throw e
            } catch (_: Throwable) {
                onPhotoUnreadable(sheet)
                return@launch
            }
            val current = photoSheet?.takeIf { it.source === sheet.source } ?: return@launch
            if (fitted == null) {
                photoSheet = current.copy(isFitting = false, fitFailed = true)
            } else {
                photoSettings = fitted
                photoSheet = current.copy(settings = fitted, isFitting = false)
            }
            // A pending re-render was cancelled above; this also covers it.
            renderPhoto(delayMs = 0)
        }
    }

    /** "Attach" on the compression screen. */
    fun onPhotoAttach() {
        val sheet = photoSheet ?: return
        val result = sheet.result ?: return
        if (sheet.isBusy || result.settings != sheet.settings || !photoFits(result.jpeg.size)) return
        attachedFile = AttachedFile(
            name = PhotoFitSearch.FILE_NAME,
            data = result.jpeg,
            photo = PhotoOrigin(sheet.source, result.settings, ImagePreviewDecoder.thumbnail(result.preview))
        )
        message = ""    // mutually exclusive with text
        // A JPEG doesn't shrink any further, and zlib would only add bytes.
        compression = CompressionAlgorithm.NONE
        closePhotoSheet()
        recomputeUsedBytes()
    }

    /** Closed without attaching: an attachment opened for editing stays as it was. */
    fun onPhotoSheetDismissed() = closePhotoSheet()

    /** What a photo of [jpegBytes] takes, counted like the capacity bar. */
    fun photoUsedBytes(jpegBytes: Int): Int =
        PhotoFitSearch.usedBytes(jpegBytes, encryption.requiresPassword)

    /** Without a carrier there's nothing to overflow yet. */
    fun photoFits(jpegBytes: Int): Boolean =
        capacityBytes <= 0 || photoUsedBytes(jpegBytes) <= capacityBytes

    private fun openPhotoSheet(source: ByteArray, settings: PhotoCompressionSettings) {
        photoJob?.cancel()
        photoSheet = PhotoSheet(source = source, settings = settings)
        renderPhoto(delayMs = 0)
    }

    private fun closePhotoSheet() {
        photoJob?.cancel()
        photoJob = null
        photoSheet = null
    }

    /**
     * Recompresses with the sheet's current settings after [delayMs] of quiet,
     * replacing any render still waiting or running. The previous result stays
     * on screen meanwhile, with "Attach" held until the new one is in.
     */
    private fun renderPhoto(delayMs: Long) {
        photoJob?.cancel()
        val sheet = photoSheet ?: return
        if (sheet.result?.settings == sheet.settings) {
            photoSheet = sheet.copy(isRendering = false)
            return
        }
        photoSheet = sheet.copy(isRendering = true)
        val source = sheet.source
        val settings = sheet.settings
        photoJob = viewModelScope.launch {
            delay(delayMs)
            val result = try {
                withContext(Dispatchers.Default) {
                    val job = coroutineContext.job
                    PhotoAttachmentCompressor.compress(source, settings) { job.ensureActive() }
                }
            } catch (e: CancellationException) {
                throw e
            } catch (_: Throwable) {
                onPhotoUnreadable(sheet)
                return@launch
            }
            val current = photoSheet?.takeIf { it.source === source } ?: return@launch
            photoSheet = current.copy(result = result, isRendering = current.settings != settings)
        }
    }

    /** Not a picture the system can decode (or too big to): say so and close. */
    private fun onPhotoUnreadable(sheet: PhotoSheet) {
        if (photoSheet?.source !== sheet.source) return
        closePhotoSheet()
        statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_image_process))
    }

    // ─── Voice note ───────────────────────────────────────────────────

    /** Asking for the microphone makes sense; otherwise go to [onMicrophoneDenied]. */
    val shouldRequestMicrophone: Boolean get() = !microphoneDenied

    /** "Record voice" with the microphone already allowed. */
    fun onRecordVoiceTapped() = openVoiceSheet(existing = null)

    fun onMicrophonePermissionResult(granted: Boolean) {
        if (granted) {
            microphoneDenied = false
            openVoiceSheet(existing = null)
        } else {
            onMicrophoneDenied()
        }
    }

    fun onMicrophoneDenied() {
        microphoneDenied = true
        statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_microphone_denied))
    }

    /** Tap on an attached note: back to its screen, ready to listen. */
    fun onEditVoiceAttachment() {
        val attached = attachedFile ?: return
        val origin = attached.voice ?: return
        openVoiceSheet(VoiceRecording(attached.data, origin.durationMs))
    }

    /** Longest note for the current carrier and mode; 0 means nothing fits. */
    fun voiceMaxSeconds(): Int = VoiceNoteBudget.maxSeconds(capacityBytes, encryption.requiresPassword)

    /** Undetectable length, only meaningful with a password and a carrier. */
    fun voiceQuietSeconds(): Int? =
        if (capacityBytes > 0 && encryption.requiresPassword) VoiceNoteBudget.quietSeconds(capacityBytes) else null

    fun voiceUsedBytes(dataBytes: Int): Int = VoiceNoteBudget.usedBytes(dataBytes, encryption.requiresPassword)

    /** Without a carrier there's nothing to overflow yet. */
    fun voiceFits(dataBytes: Int): Boolean = capacityBytes <= 0 || voiceUsedBytes(dataBytes) <= capacityBytes

    fun onVoiceStart() {
        val sheet = voiceSheet ?: return
        if (sheet.phase != VoicePhase.READY) return
        val maxSeconds = voiceMaxSeconds()
        if (maxSeconds < 1) return
        voicePlayer.release()
        try {
            // Reached the limit, silenced or failed: stop and keep what's there.
            recorder.start(maxSeconds) { onVoiceStop() }
        } catch (_: Throwable) {
            voiceSheet = sheet.copy(notice = R.string.voice_record_failed)
            return
        }
        voiceSheet = VoiceSheet(phase = VoicePhase.RECORDING, maxSeconds = maxSeconds)
        voiceJob?.cancel()
        voiceJob = viewModelScope.launch {
            while (isActive) {
                val current = voiceSheet?.takeIf { it.phase == VoicePhase.RECORDING } ?: break
                voiceSheet = current.copy(elapsedMs = recorder.elapsedMs, level = recorder.level())
                delay(VOICE_TICK_MS)
            }
        }
    }

    /**
     * Ends the recording, packs it and loads it for listening. Safe to call
     * when nothing is being recorded, which makes it the background handler.
     */
    fun onVoiceStop() {
        val sheet = voiceSheet ?: return
        if (sheet.phase != VoicePhase.RECORDING) return
        voiceJob?.cancel()
        val raw = recorder.stop()
        if (raw == null) {
            // MediaRecorder fails to stop when no audio was written yet.
            voiceSheet = VoiceSheet(phase = VoicePhase.READY, maxSeconds = sheet.maxSeconds, notice = R.string.voice_too_short)
            return
        }
        voiceSheet = sheet.copy(phase = VoicePhase.RECORDED, level = 0f, isPacking = true)
        voiceJob = viewModelScope.launch {
            val packed = withContext(Dispatchers.Default) {
                AudioNoteCompactor.compact(raw.data).takeIf { it !== raw.data && AudioNoteFormat.isAudioNote(it) }
            }
            // The file knows how much audio it holds; the clock may run ahead
            // of a microphone that started late.
            val durationMs = AudioNoteFormat.durationMs(raw.data) ?: raw.durationMs
            if (durationMs < VoiceNoteBudget.MIN_DURATION_MS) {
                voiceSheet = VoiceSheet(phase = VoicePhase.READY, maxSeconds = voiceMaxSeconds(), notice = R.string.voice_too_short)
                return@launch
            }
            // The packed file is kept only if the system player takes it.
            var data = packed ?: raw.data
            if (!voicePlayer.load(data) && packed != null && voicePlayer.load(raw.data)) data = raw.data
            val current = voiceSheet?.takeIf { it.phase == VoicePhase.RECORDED } ?: return@launch
            voiceSheet = current.copy(recording = VoiceRecording(data, durationMs), isPacking = false)
        }
    }

    /** Drops the recording and goes back to the start. */
    fun onVoiceRerecord() {
        if (voiceSheet?.phase != VoicePhase.RECORDED) return
        voiceJob?.cancel()
        voicePlayer.release()
        voiceSheet = VoiceSheet(phase = VoicePhase.READY, maxSeconds = voiceMaxSeconds())
    }

    fun onVoiceAttach() {
        val sheet = voiceSheet ?: return
        val recording = sheet.recording ?: return
        if (sheet.phase != VoicePhase.RECORDED || sheet.isPacking || !voiceFits(recording.data.size)) return
        attachedFile = AttachedFile(
            name = VoiceNoteBudget.FILE_NAME,
            data = recording.data,
            voice = VoiceOrigin(recording.durationMs)
        )
        message = ""    // mutually exclusive with text
        // AAC doesn't shrink any further, and zlib would only add bytes.
        compression = CompressionAlgorithm.NONE
        closeVoiceSheet()
        recomputeUsedBytes()
    }

    /** Closed without attaching: a recording in progress is dropped, an attached note stays. */
    fun onVoiceSheetDismissed() = closeVoiceSheet()

    private fun openVoiceSheet(existing: VoiceRecording?) {
        closeVoiceSheet()
        if (existing == null) {
            voiceSheet = VoiceSheet(phase = VoicePhase.READY, maxSeconds = voiceMaxSeconds())
            return
        }
        voiceSheet = VoiceSheet(phase = VoicePhase.RECORDED, maxSeconds = voiceMaxSeconds(), recording = existing)
        voiceJob = viewModelScope.launch { voicePlayer.load(existing.data) }
    }

    private fun closeVoiceSheet() {
        voiceJob?.cancel()
        voiceJob = null
        recorder.cancel()
        voicePlayer.release()
        voiceSheet = null
    }

    fun onMessageChange(value: String) {
        message = value
        recomputeUsedBytes()
    }

    fun onEncryptionChange(value: EncryptionAlgorithm) {
        encryption = value
        recomputeUsedBytes()
    }

    fun onCompressionChange(value: CompressionAlgorithm) {
        compression = value
        recomputeUsedBytes()
    }

    // ─── Passwords ────────────────────────────────────────────────────

    fun generatePassword() {
        val generated = PasswordGenerator.generate()
        password = generated
        confirmedPassword = generated
        // Shown so it can be read and copied, because nobody else knows it yet.
        isPasswordVisible = true
        statusBanner = StatusBanner(StatusBanner.Kind.Info, ctxStr(R.string.status_save_password))
    }

    fun onEmbedTapped() {
        if (usesContact) {
            contacts.clearNotice()
            if (contacts.selected == null) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.contact_required))
            } else {
                onEncode()
            }
            return
        }
        val needsConfirmation = encryption.requiresPassword && password.isNotEmpty() &&
            !isPasswordVisible && password != confirmedPassword
        if (needsConfirmation) {
            repeatedPassword = ""
            showPasswordConfirmation = true
        } else {
            onEncode()
        }
    }

    fun onPasswordRepeated() {
        val matches = repeatedPassword == password
        repeatedPassword = ""
        showPasswordConfirmation = false
        if (!matches) {
            statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_passwords_dont_match))
            return
        }
        confirmedPassword = password
        onEncode()
    }

    fun onPasswordConfirmationCancelled() {
        repeatedPassword = ""
        showPasswordConfirmation = false
    }

    // ─── Embed / extract ──────────────────────────────────────────────

    private fun onEncode() {
        val src = selectedBitmap ?: return
        val payload = currentPayload() ?: run {
            statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_empty))
            return
        }
        val secret = if (usesContact) {
            // A copy: locking the contacts wipes the original.
            val key = contacts.selected?.keys?.send?.copyOf() ?: return
            StegoSecret.ContactKey(key)
        } else {
            StegoSecret.Password(password)
        }
        val options = StegoOptions(encryption, compression, secret, maxImageEdge = null)

        viewModelScope.launch {
            startLoading(R.string.status_embedding)
            try {
                val (bitmap, png) = withContext(Dispatchers.Default) {
                    val carrier = BitmapPixels.prepareCarrier(src, imageSize.maxEdge)
                    val rgba = BitmapPixels.toRgba(carrier)
                    val out = SteganographyService.encode(payload, rgba.pixels, rgba.width, rgba.height, options)
                    val bmp = BitmapPixels.fromRgba(RgbaBuffer(out, rgba.width, rgba.height))
                    bmp to verifiedPng(bmp, out)
                }
                encodedBitmap = bitmap
                encodedPng = png
                isEncodedForContact = secret !is StegoSecret.Password
                message = ""
                attachedFile = null
                statusBanner = StatusBanner(StatusBanner.Kind.Success, ctxStr(R.string.status_done_embedded))
                // A protected image can't be recognised by reading it, but
                // here we know what was just embedded.
                val read = withContext(Dispatchers.Default) {
                    val rgba = BitmapPixels.toRgba(bitmap)
                    SteganographyService.probe(rgba.pixels, rgba.width, rgba.height)
                }
                probe = read.copy(hasHiddenData = true, encryption = options.encryption, compression = options.compression)
                settingsExpanded = false
                recomputeUsedBytes()
            } catch (e: StegoError) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, errorText(e))
            } catch (t: Throwable) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, t.message ?: ctxStr(R.string.error_decode))
            } finally {
                (secret as? StegoSecret.ContactKey)?.key?.fill(0)
                stopLoading()
            }
        }
    }

    /**
     * Encodes PNG and reads it back, comparing every carrier bit, so a result
     * the recipient couldn't read is reported here rather than discovered
     * after it has been sent.
     */
    private fun verifiedPng(bitmap: Bitmap, expected: ByteArray): ByteArray {
        val bytes = ByteArrayOutputStream().use { os ->
            if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, os)) throw StegoError.PngExportFailed
            os.toByteArray()
        }
        val reloaded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: throw StegoError.PngExportFailed
        val rgba = BitmapPixels.toRgba(reloaded).pixels
        if (rgba.size != expected.size) throw StegoError.PngExportFailed
        for (i in rgba.indices) {
            if (i and 3 != 3 && (rgba[i].toInt() xor expected[i].toInt()) and 1 != 0) {
                throw StegoError.PngExportFailed
            }
        }
        return bytes
    }

    fun onDecode() {
        // An image without protection opens for anyone, so no keys are needed.
        val isUnprotected = probe?.hasHiddenData == true && probe?.requiresPassword == false
        if (usesContact && !isUnprotected) {
            statusBanner = null
            contacts.unlock(onOpen = ::decodeForContacts)
            return
        }
        if (isDecodeLocked) return     // UI also disables the button; defensive
        val src = encodedBitmap ?: selectedBitmap ?: return

        viewModelScope.launch {
            startLoading(R.string.status_extracting)
            showExtracted(null)
            try {
                val typed = password
                // Comes before everything else. Afterwards the image is read
                // as usual, but with a password nobody has: the answer, its
                // timing and the counter are then those of a mistake.
                val wipe = if (typed.isEmpty()) null else contacts.wipeIfAsked(typed) {
                    withContext(Dispatchers.Main.immediate) { eraseOpenSecrets(keepsPassword = true) }
                }
                val tried = if (wipe != null) PasswordGenerator.generate() else typed
                val decoded = try {
                    withContext(Dispatchers.Default) {
                        val rgba = BitmapPixels.toRgba(src)
                        SteganographyService.decodeDetailed(rgba.pixels, rgba.width, rgba.height, tried)
                    }
                } finally {
                    wipe?.join()
                }
                resetDecodeFailures()
                onDecoded(decoded)
            } catch (_: StegoError.NoHiddenData) {
                statusBanner = StatusBanner(StatusBanner.Kind.Info, ctxStr(R.string.error_no_hidden_data))
            } catch (_: StegoError.WrongPasswordOrCorrupted) {
                applyDecodeFailure()
                statusBanner = StatusBanner(
                    StatusBanner.Kind.Error,
                    ctxStr(if (probe?.hasHiddenData == true) R.string.error_wrong_password else R.string.error_wrong_password_or_no_data)
                )
            } catch (e: StegoError) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, errorText(e))
            } catch (t: Throwable) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, t.message ?: ctxStr(R.string.error_decode))
            } finally {
                stopLoading()
            }
        }
    }

    private fun decodeForContacts() {
        val src = encodedBitmap ?: selectedBitmap ?: return
        if (isLoading) return
        viewModelScope.launch {
            startLoading(R.string.status_extracting)
            showExtracted(null)
            try {
                val reading = contacts.read {
                    val rgba = BitmapPixels.toRgba(src)
                    ContactsModel.ReadableImage(rgba.pixels, rgba.width, rgba.height)
                }
                onDecoded(reading.decoded)
                extractedOrigin = when (reading.direction) {
                    ContactDirection.FROM_CONTACT -> ctxStr(R.string.contact_from, reading.name)
                    ContactDirection.TO_CONTACT -> ctxStr(R.string.contact_sent_to, reading.name)
                    null -> null
                }
            } catch (_: StegoError.NoHiddenData) {
                onNoContactMatched()
            } catch (_: StegoError.WrongPasswordOrCorrupted) {
                onNoContactMatched()
            } catch (e: StegoError) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, errorText(e))
            } catch (e: CancellationException) {
                throw e
            } catch (t: Throwable) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, t.message ?: ctxStr(R.string.error_decode))
            } finally {
                stopLoading()
            }
        }
    }

    /**
     * Not counted as a mistake and not tied to the image: nothing was guessed,
     * and the record would say that this picture was thought to hold something.
     */
    private fun onNoContactMatched() {
        statusBanner = StatusBanner(StatusBanner.Kind.Info, ctxStr(R.string.contact_none_matched))
    }

    private fun onDecoded(decoded: SteganographyService.Decoded) {
        showExtracted(decoded.payload)
        statusBanner = null
        // A protected image is recognized only now: switch to reading
        // it, as for an image whose marker was found on opening.
        if (probe?.hasHiddenData != true) {
            probe = (probe ?: SteganographyService.ProbeResult(hasHiddenData = true)).copy(
                hasHiddenData = true,
                encryption = decoded.encryption,
                compression = decoded.compression
            )
        }
    }

    // ─── Export ───────────────────────────────────────────────────────

    fun onExportRequested() {
        if (hideExportWarning) launchExport() else showExportWarning = true
    }

    fun onExportConfirmed() {
        showExportWarning = false
        launchExport()
    }

    fun onExportCancelled() {
        showExportWarning = false
    }

    /**
     * Direct save into the Downloads/Veilix/ collection via MediaStore. The
     * file name travels with the file, so it mustn't announce what made it.
     */
    private fun launchExport() {
        val png = encodedPng ?: return
        val ctx = getApplication<Application>()

        viewModelScope.launch {
            startLoading(R.string.status_processing)
            val uri = withContext(Dispatchers.IO) {
                PhotoExport.saveToDownloads(ctx, png, PhotoExport.neutralFileName("png"), "image/png")
            }
            stopLoading()
            statusBanner = if (uri != null) {
                StatusBanner(StatusBanner.Kind.Success, ctxStr(R.string.status_saved_to_downloads))
            } else {
                StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_png_export))
            }
        }
    }

    /**
     * Messengers recompress images but deliver files untouched, so the PNG
     * goes inside a ZIP and out through the system share sheet.
     */
    fun onShareZip() {
        val png = encodedPng ?: return
        val ctx = getApplication<Application>()

        viewModelScope.launch {
            startLoading(R.string.status_processing)
            val uri = withContext(Dispatchers.IO) {
                try {
                    val zip = ZipArchive.makeStored(PhotoExport.neutralFileName("png"), png)
                    val dir = File(exportsDir(), UUID.randomUUID().toString()).apply { mkdirs() }
                    val file = File(dir, PhotoExport.neutralFileName("zip")).apply { writeBytes(zip) }
                    FileProvider.getUriForFile(ctx, "${ctx.packageName}.fileprovider", file)
                } catch (_: Throwable) { null }
            }
            stopLoading()
            if (uri == null) {
                statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_png_export))
                return@launch
            }
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "application/zip"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            pendingShareIntent = Intent.createChooser(send, null)
        }
    }

    fun onShareIntentLaunched() {
        pendingShareIntent = null
    }

    /** Direct save of an extracted file payload into Downloads/Veilix/. */
    fun saveExtractedFileToDownloads() {
        val file = (extractedPayload as? Payload.File) ?: return
        val ctx = getApplication<Application>()
        // Already sanitized when decoded; again here because it becomes a path.
        val name = PayloadEnvelope.sanitizedFileName(file.name)
        val mime = guessMimeType(name)

        viewModelScope.launch {
            startLoading(R.string.status_processing)
            val uri = withContext(Dispatchers.IO) {
                PhotoExport.saveToDownloads(ctx, file.data, name, mime)
            }
            stopLoading()
            statusBanner = if (uri != null) {
                StatusBanner(StatusBanner.Kind.Success, ctxStr(R.string.status_saved_to_downloads))
            } else {
                StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_png_export))
            }
        }
    }

    fun currentExtractedFileName(): String? =
        (extractedPayload as? Payload.File)?.name

    // ─── Camera capture URI ───────────────────────────────────────────

    /**
     * Pre-allocates a writable FileProvider URI the camera Intent can dump
     * the captured image into. The Activity result handler then feeds this
     * URI back into [onImageSelected].
     */
    fun prepareCameraOutputUri(): Uri? {
        val ctx = getApplication<Application>()
        return try {
            val dir = File(ctx.cacheDir, "captures").apply { mkdirs() }
            val file = File(dir, "capture-${System.currentTimeMillis()}.jpg")
            file.createNewFile()
            FileProvider.getUriForFile(
                ctx,
                "${ctx.packageName}.fileprovider",
                file
            )
        } catch (_: Throwable) { null }
    }

    fun onCameraPermissionDenied() {
        statusBanner = StatusBanner(StatusBanner.Kind.Error, ctxStr(R.string.error_camera_denied))
    }

    // ─── Internals ────────────────────────────────────────────────────

    /** Sets the extracted payload and, for an image file, starts its preview. */
    private fun showExtracted(payload: Payload?) {
        previewJob?.cancel()
        previewJob = null
        extractedPreview = null
        extractedOrigin = null
        extractedPlayer.release()
        extractedPayload = payload
        val file = payload as? Payload.File ?: return
        previewJob = when {
            PreviewPolicy.isPreviewableFormat(file.data) -> viewModelScope.launch {
                val preview = withContext(Dispatchers.Default) { ImagePreviewDecoder.decode(file.data) }
                if (extractedPayload === payload) extractedPreview = preview
            }
            // By structure, not by name; the player itself has the last word.
            else -> viewModelScope.launch {
                val isAudio = withContext(Dispatchers.Default) { AudioNoteFormat.isAudioNote(file.data) }
                if (isAudio && extractedPayload === payload) extractedPlayer.load(file.data)
            }
        }
    }

    private fun currentPayload(): Payload? {
        attachedFile?.let { return Payload.File(it.name, it.data) }
        if (message.isNotEmpty()) return Payload.Text(message)
        return null
    }

    private fun resetDecodeFailures() {
        prefs.decodeFailures = 0
        prefs.decodeLockedUntilMs = 0L
        prefs.decodeLastFailureMs = 0L
        prefs.decodeFailureImageId = ""
        decodeLockedUntilMs = 0L
    }

    private fun forgetExpiredDecodeFailures() {
        val now = System.currentTimeMillis()
        if (now - prefs.decodeLastFailureMs > AttemptDelay.FORGET_AFTER_MS && prefs.decodeLockedUntilMs < now) {
            resetDecodeFailures()
        }
    }

    private fun applyDecodeFailure() {
        forgetExpiredDecodeFailures()
        val imageId = currentImageId
        if (imageId != prefs.decodeFailureImageId) {
            prefs.decodeFailures = 0
            prefs.decodeFailureImageId = imageId
        }
        prefs.decodeLastFailureMs = System.currentTimeMillis()
        val failures = prefs.decodeFailures + 1
        prefs.decodeFailures = failures
        val delayMs = AttemptDelay.millisAfter(failures)
        val until = if (delayMs > 0) System.currentTimeMillis() + delayMs else 0L
        prefs.decodeLockedUntilMs = until
        decodeLockedUntilMs = until
    }

    private fun recomputeCapacity() {
        val bmp = selectedBitmap
        if (bmp == null) {
            capacityBytes = 0; return
        }
        val maxEdge = imageSize.maxEdge
        val longEdge = maxOf(bmp.width, bmp.height)
        val scale = if (maxEdge != null && longEdge > maxEdge)
            maxEdge.toDouble() / longEdge else 1.0
        val w = (bmp.width * scale).toInt()
        val h = (bmp.height * scale).toInt()
        val rgbBits = w * h * 3
        val bodyBits = (rgbBits - PayloadHeader.BIT_SIZE).coerceAtLeast(0) * 9 / 10
        capacityBytes = bodyBits / 8
    }

    private fun recomputeUsedBytes() {
        usageJob?.cancel()
        val payload = currentPayload()
        if (payload == null || payload.rawByteCount == 0) {
            usedBytes = 0
            return
        }
        val comp = compression
        val enc = encryption
        usageJob = viewModelScope.launch(Dispatchers.Default) {
            val raw = PayloadEnvelope.encode(payload)
            val compressed = try { CompressionService.compress(raw, comp) } catch (_: Throwable) { raw }
            val overhead = if (enc.requiresPassword) 16 else 0
            val total = compressed.size + overhead
            withContext(Dispatchers.Main) { usedBytes = total }
        }
    }

    // Conservative remaining-character estimate (UTF-8 bytes per char from message).
    fun approxCharsRemaining(): Int? {
        if (message.isEmpty() || usedBytes >= capacityBytes) return null
        val avg = (message.toByteArray(Charsets.UTF_8).size.toDouble() / message.length).coerceAtLeast(1.0)
        val remaining = (capacityBytes - usedBytes).toDouble()
        return (remaining / avg).toInt()
    }

    private fun startLoading(titleRes: Int) {
        loadingTitleRes = titleRes
        isLoading = true
    }
    private fun stopLoading() { isLoading = false }

    private fun ctxStr(resId: Int): String =
        getApplication<Application>().getString(resId)

    private fun ctxStr(resId: Int, argument: String?): String =
        getApplication<Application>().getString(resId, argument)

    private fun errorText(e: StegoError): String = when (e) {
        StegoError.MessageTooLarge -> ctxStr(R.string.error_message_too_large)
        StegoError.PasswordRequired -> ctxStr(R.string.error_password_required)
        StegoError.UnsupportedAlgorithm -> ctxStr(R.string.error_unsupported_algorithm)
        StegoError.DecompressionFailed -> ctxStr(R.string.error_decompression)
        StegoError.PngExportFailed -> ctxStr(R.string.error_png_export)
        StegoError.HeaderCorrupted -> ctxStr(R.string.error_header)
        else -> e.message ?: ctxStr(R.string.error_decode)
    }

    private fun exportsDir(): File = File(getApplication<Application>().cacheDir, "exports")

    /**
     * Reads the picked file, takes the PNG out of a ZIP if needed, and
     * reports what format the image bytes really are.
     */
    private suspend fun loadImage(resolver: ContentResolver, uri: Uri): Pair<Bitmap, ImageSourceFormat>? =
        withContext(Dispatchers.IO) {
            try {
                val raw = resolver.openInputStream(uri)?.use { it.readBytes() } ?: return@withContext null
                val bytes = if (ZipArchive.isArchive(raw)) ZipArchive.firstPng(raw) ?: return@withContext null else raw
                val bitmap = CarrierDecoder.decode(bytes) ?: return@withContext null
                bitmap to ImageSourceFormat.sniff(bytes)
            } catch (_: Throwable) { null }
        }

    /** Maps a file extension to a MIME type, falling back to octet-stream. */
    private fun guessMimeType(filename: String): String {
        val ext = filename.substringAfterLast('.', "").lowercase()
        if (ext.isEmpty()) return "application/octet-stream"
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "application/octet-stream"
    }

    data class AttachedFile(
        val name: String,
        val data: ByteArray,
        /** Set for a photo recompressed here, so its screen can be reopened. */
        val photo: PhotoOrigin? = null,
        /** Set for a voice note recorded here. */
        val voice: VoiceOrigin? = null
    ) {
        override fun equals(other: Any?): Boolean {
            if (this === other) return true
            if (other !is AttachedFile) return false
            return name == other.name && data.contentEquals(other.data) && photo === other.photo &&
                voice == other.voice
        }
        override fun hashCode(): Int = 31 * name.hashCode() + data.contentHashCode()
    }

    /** The original photo bytes (kept as bytes, not pixels) and how they were compressed. */
    class PhotoOrigin(
        val source: ByteArray,
        val settings: PhotoCompressionSettings,
        val thumbnail: Bitmap
    )

    /** State of the photo compression screen. */
    data class PhotoSheet(
        val source: ByteArray,
        val settings: PhotoCompressionSettings,
        /** Latest finished compression; may lag behind [settings] while [isRendering]. */
        val result: PhotoAttachmentCompressor.Result? = null,
        val isRendering: Boolean = false,
        val isFitting: Boolean = false,
        /** "Fit" found nothing small enough, even at the minimum. */
        val fitFailed: Boolean = false
    ) {
        val isBusy: Boolean get() = isRendering || isFitting
    }

    /** Length of a voice note recorded here, read from the file. */
    data class VoiceOrigin(val durationMs: Long)

    enum class VoicePhase { READY, RECORDING, RECORDED }

    class VoiceRecording(val data: ByteArray, val durationMs: Long)

    /** State of the voice note screen. */
    data class VoiceSheet(
        val phase: VoicePhase,
        /** Limit the recording runs (or ran) with. */
        val maxSeconds: Int,
        val elapsedMs: Long = 0,
        /** Microphone level, 0..1. */
        val level: Float = 0f,
        /** Set once recorded and packed. */
        val recording: VoiceRecording? = null,
        val isPacking: Boolean = false,
        /** Why the last attempt gave nothing ("too short", "couldn't start"). */
        val notice: Int? = null
    )

    private companion object {
        const val SECRETS_CLEAR_DELAY_MS = 60_000L
        /** Timer and level refresh while recording, 10 Hz. */
        const val VOICE_TICK_MS = 100L
        /** Quiet time after a settings change before the photo is recompressed. */
        const val PHOTO_DEBOUNCE_MS = 250L
    }
}
