//
//  PhotoCompressionSheet.swift
//  Veilix
//
//  Shrinks a gallery photo into a JPEG small enough to hide in the carrier:
//  long-edge preset, quality slider, live size against the carrier's capacity
//  and a "Fit" button that picks settings for the user.
//

import Combine
import SwiftUI

@MainActor
final class PhotoCompressionModel: ObservableObject, Identifiable {
    let id = UUID()
    /// Original bytes from the gallery, kept so the photo can be recompressed
    /// with other settings later.
    let source: Data
    /// Body bytes the carrier can hold; 0 when no carrier is chosen yet.
    let capacityBytes: Int
    let requiresPassword: Bool

    @Published private(set) var settings: PhotoCompressionSettings
    @Published private(set) var result: Data?
    @Published private(set) var preview: UIImage?
    @Published private(set) var isWorking = false
    @Published private(set) var sourceUnreadable = false
    @Published private(set) var fitFailed = false

    private var task: Task<Void, Never>?

    /// Delay after the last change before recompressing, so dragging the
    /// slider doesn't start a JPEG encode for every step.
    private static let debounce: UInt64 = 250_000_000
    private static let previewEdge = 1024

    init(source: Data, settings: PhotoCompressionSettings, capacityBytes: Int, requiresPassword: Bool) {
        self.source = source
        self.settings = settings
        self.capacityBytes = capacityBytes
        self.requiresPassword = requiresPassword
        recompress(after: 0)
    }

    deinit { task?.cancel() }

    var overhead: Int { PhotoAttachmentCompressor.overhead(requiresPassword: requiresPassword) }

    /// What the photo would take in the carrier, as `CapacityIndicator` counts it.
    var usedBytes: Int? { result.map { $0.count + overhead } }

    var fits: Bool {
        guard let usedBytes else { return false }
        return capacityBytes == 0 || usedBytes <= capacityBytes
    }

    var canAttach: Bool { !isWorking && result != nil && fits }
    var canFit: Bool { capacityBytes > 0 && !isWorking && !sourceUnreadable }

    func setMaxEdge(_ edge: Int) {
        guard edge != settings.maxEdge else { return }
        settings.maxEdge = edge
        fitFailed = false
        recompress(after: Self.debounce)
    }

    func setQuality(_ quality: Int) {
        guard quality != settings.quality else { return }
        settings.quality = quality
        fitFailed = false
        recompress(after: Self.debounce)
    }

    func fit() {
        guard canFit else { return }
        task?.cancel()
        isWorking = true
        fitFailed = false

        let source = source
        let current = settings
        let limit = capacityBytes - overhead
        let previewEdge = Self.previewEdge
        let preferred = requiresPassword
            ? Int(Double(capacityBytes) * Constants.detectableFillRatio) - overhead
            : nil

        task = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> (PhotoAttachmentCompressor.Fit, CGImage?)? in
                guard
                    limit > 0,
                    let fit = try? PhotoAttachmentCompressor.fit(source, from: current, preferredLimit: preferred, limit: limit)
                else {
                    return nil
                }
                return (fit, ImagePreviewDecoder.thumbnail(of: fit.data, maxEdge: previewEdge))
            }.value
            guard let self, !Task.isCancelled else { return }
            if let outcome {
                let (fit, preview) = outcome
                self.settings = fit.settings
                self.result = fit.data
                self.preview = preview.map(UIImage.init(cgImage:))
                self.isWorking = false
            } else {
                self.fitFailed = true
                // The fit may have interrupted a recompression of the current
                // settings; make sure the shown result matches them.
                self.recompress(after: 0)
            }
        }
    }

    private func recompress(after delay: UInt64) {
        task?.cancel()
        isWorking = true
        let source = source
        let settings = settings
        let previewEdge = Self.previewEdge

        task = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled else { return }
            let outcome = await Task.detached(priority: .userInitiated) { () -> (Data, CGImage?)? in
                guard let data = try? PhotoAttachmentCompressor.compress(source, settings: settings) else {
                    return nil
                }
                return (data, ImagePreviewDecoder.thumbnail(of: data, maxEdge: previewEdge))
            }.value
            guard let self, !Task.isCancelled else { return }
            self.isWorking = false
            if let outcome {
                let (data, preview) = outcome
                self.result = data
                self.preview = preview.map(UIImage.init(cgImage:))
                self.sourceUnreadable = false
            } else {
                self.result = nil
                self.preview = nil
                self.sourceUnreadable = true
            }
        }
    }
}

struct PhotoCompressionSheet: View {
    @ObservedObject var model: PhotoCompressionModel
    let onCancel: () -> Void
    let onAttach: (PhotoCompressionSettings, Data) -> Void

    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    previewCard

                    Label {
                        Text(L10n.Photo.metadataRemoved)
                    } icon: {
                        Image(systemName: Icons.metadataRemoved)
                    }
                    .font(.footnote)
                    .foregroundStyle(DS.Palette.textSecondary)

                    edgeSection
                    qualitySection
                    summary

                    Button(L10n.Photo.fit, action: model.fit)
                        .buttonStyle(SecondaryActionStyle())
                        .disabled(!model.canFit)

                    if model.fitFailed {
                        Text(L10n.Photo.doesNotFitMessage)
                            .font(.footnote)
                            .foregroundStyle(DS.Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(DS.Spacing.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(AppBackground())
            .navigationTitle(Text(L10n.Photo.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Icons keep the toolbar narrow so long titles (ru, sr)
                    // fit; the text stays as the VoiceOver label.
                    Button(action: onCancel) {
                        Label(L10n.Export.cancel, systemImage: Icons.close)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let data = model.result { onAttach(model.settings, data) }
                    } label: {
                        Label(L10n.Photo.confirm, systemImage: Icons.confirm)
                    }
                    .disabled(!model.canAttach)
                }
            }
        }
        .tint(DS.Palette.accent)
        .presentationDragIndicator(.visible)
        .dsSheetBackground()
    }

    // MARK: - Sections

    private var previewCard: some View {
        ZStack {
            RoundedRectangle.dsField
                .fill(DS.Palette.field)

            if let preview = model.preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle.dsField)
            } else if model.sourceUnreadable {
                Label {
                    Text(L10n.Error.imageDecodeFailed)
                } icon: {
                    Image(systemName: Icons.warning)
                }
                .font(.callout)
                .foregroundStyle(DS.Palette.textSecondary)
            }

            if model.isWorking {
                ProgressView()
                    .tint(DS.Palette.textPrimary)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 260)
    }

    private var edgeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.Photo.size)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.Palette.textPrimary)

            Picker(selection: Binding(
                get: { model.settings.maxEdge },
                set: { model.setMaxEdge($0) }
            )) {
                ForEach(PhotoCompressionSettings.edgePresets, id: \.self) { edge in
                    Text(verbatim: "\(edge)").tag(edge)
                }
            } label: {
                Text(L10n.Photo.size)
            }
            .pickerStyle(.segmented)
        }
    }

    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.Photo.quality)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.Palette.textPrimary)
                Spacer()
                Text(verbatim: "\(model.settings.quality) %")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(DS.Palette.textSecondary)
            }

            Slider(
                value: Binding(
                    get: { Double(model.settings.quality) },
                    set: { model.setQuality(Int($0.rounded())) }
                ),
                in: Double(PhotoCompressionSettings.qualityRange.lowerBound)...Double(PhotoCompressionSettings.qualityRange.upperBound),
                step: Double(PhotoCompressionSettings.qualityStep)
            ) {
                Text(L10n.Photo.quality)
            }
            .tint(DS.Palette.accent)
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let result = model.result, let used = model.usedBytes {
            let size = Self.byteFormatter.string(fromByteCount: Int64(result.count))
            if model.capacityBytes > 0 {
                let ratio = Double(used) / Double(model.capacityBytes)
                if ratio > 1 {
                    HStack {
                        Text(verbatim: size)
                        Text(verbatim: "·")
                        Text(L10n.Photo.doesNotFit).fontWeight(.semibold)
                    }
                    .font(.callout)
                    .foregroundStyle(DS.Palette.danger)
                } else {
                    let percent = max(1, Int((ratio * 100).rounded(.up)))
                    let detectable = model.requiresPassword && ratio > Constants.detectableFillRatio
                    Text(L10n.Photo.sizeWithShare(size, percent))
                        .font(.callout)
                        .foregroundStyle(detectable ? DS.Palette.warning : DS.Palette.textPrimary)
                }
            } else {
                Text(verbatim: size)
                    .font(.callout)
                    .foregroundStyle(DS.Palette.textPrimary)
            }
        }
    }
}
