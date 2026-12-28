//
//  PhotoCleanupScreen.swift
//  Veilix
//
//  "Clean a photo": what the file gives away, one button to remove it, and
//  then sharing or saving the clean copy. A sheet in the app and the whole
//  interface of the "Clean Photo" action.
//

import SwiftUI
import UniformTypeIdentifiers

struct PhotoCleanupScreen: View {
    @ObservedObject var model: PhotoCleanupModel
    /// The action gets its photos from the share sheet and has nothing to pick.
    var canPickPhotos = true
    let onClose: () -> Void

    @State private var showGallery = false
    @State private var showFiles = false
    @State private var showShareSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.cardGap) {
                    content
                }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, DS.Spacing.m)
                .frame(maxWidth: DS.Size.contentMaxWidth + 2 * DS.Spacing.screen)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .dsBottomBar { dock }
            .background(AppBackground())
            .overlay {
                LoadingOverlay(isVisible: model.phase == .cleaning, title: L10n.Clean.cleaning)
            }
            .navigationTitle(Text(L10n.Clean.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) {
                        Label(L10n.Share.close, systemImage: Icons.close)
                    }
                }
            }
        }
        .tint(DS.Palette.accent)
        .sheet(isPresented: $showGallery) {
            MultiPhotoPicker(limit: PhotoCleanupModel.maxPhotos) { providers in
                showGallery = false
                model.load(providers)
            }
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showFiles,
            allowedContentTypes: [.image],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls): model.load(urls)
            case .failure(let error): model.banner = .error(text: error.localizedDescription)
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(activityItems: model.cleanURLs)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let banner = model.banner {
            StatusBannerView(banner: banner)
        }
        switch model.phase {
        case .empty:
            intro
        case .loading:
            ProgressView()
                .tint(DS.Palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Size.carrierPlaceholder / 2)
                .accessibilityLabel(Text(L10n.Status.openingImage))
        case .review, .cleaning:
            PhotoStrip(photos: model.photos)
            if !model.readable.isEmpty {
                FindingsCard(findings: model.readable.map(\.findings), isCleaned: false)
            }
            failureBanners
            if !model.readable.isEmpty {
                note(L10n.Clean.visibleStays)
                note(L10n.Clean.stegoWarning)
            }
        case .done:
            if !model.cleanURLs.isEmpty {
                StatusBannerView(banner: .success(L10n.Clean.done))
            }
            failureBanners
            PhotoStrip(photos: model.photos)
            if !cleaned.isEmpty {
                FindingsCard(findings: cleaned.map(\.findings), isCleaned: true)
                if cleaned.contains(where: { $0.clean?.isReencoded == true }) { note(L10n.Clean.reencoded) }
                if cleaned.contains(where: { $0.clean?.lostHDR == true }) { note(L10n.Clean.lostHDR) }
                note(L10n.Clean.visibleStays)
            }
            if canPickPhotos {
                Button(L10n.Clean.chooseOther) { model.reset() }
                    .buttonStyle(TertiaryActionStyle())
            }
        }
    }

    private var cleaned: [PhotoCleanupModel.Photo] { model.photos.filter { $0.clean != nil } }

    private var intro: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(systemName: Icons.cleanPhoto)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(DS.Palette.accent)
                .frame(width: 64, height: 64)
                .background(Circle().fill(DS.Palette.chip))
                .accessibilityHidden(true)
            Text(L10n.Clean.intro)
                .font(.subheadline)
                .foregroundStyle(DS.Palette.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: DS.Spacing.s) {
                Button(L10n.Picker.fromGallery) { showGallery = true }
                    .buttonStyle(PrimaryActionStyle())
                Button(L10n.Picker.loadFromFiles) { showFiles = true }
                    .buttonStyle(SecondaryActionStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .dsCard(padding: DS.Spacing.xl)
    }

    /// One line per reason, not per photo.
    @ViewBuilder
    private var failureBanners: some View {
        let tooLarge = model.failures.filter { $0 == .tooLarge }.count
        let failed = model.failures.count - tooLarge
        let isSingle = model.photos.count == 1
        if tooLarge > 0 {
            StatusBannerView(banner: .error(canPickPhotos ? L10n.Clean.tooLarge : L10n.Clean.tooLargeHere))
        }
        if failed > 0 {
            StatusBannerView(banner: .error(isSingle ? L10n.Clean.failed : L10n.Clean.failedCount(failed)))
        }
    }

    private func note(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(DS.Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.xs)
    }

    // MARK: - Dock

    @ViewBuilder
    private var dock: some View {
        if model.phase == .review, !model.readable.isEmpty {
            dockButtons {
                Button(L10n.Clean.clean, action: model.clean)
                    .buttonStyle(PrimaryActionStyle())
            }
        } else if model.phase == .done, !model.cleanURLs.isEmpty {
            dockButtons {
                Button(L10n.Clean.share) { showShareSheet = true }
                    .buttonStyle(PrimaryActionStyle())
                Button(L10n.Clean.saveCopy, action: model.saveCopies)
                    .buttonStyle(SecondaryActionStyle())
                    .disabled(model.isSaving)
            }
        }
    }

    private func dockButtons<Buttons: View>(@ViewBuilder _ buttons: () -> Buttons) -> some View {
        VStack(spacing: DS.Spacing.s) { buttons() }
            .padding(.horizontal, DS.Spacing.screen)
            .padding(.top, DS.Spacing.m)
            .padding(.bottom, DS.Spacing.s)
            .frame(maxWidth: DS.Size.contentMaxWidth + 2 * DS.Spacing.screen)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Photos

/// One photo in full, several as a row of tiles.
private struct PhotoStrip: View {
    let photos: [PhotoCleanupModel.Photo]

    private static let tile: CGFloat = 96

    var body: some View {
        if photos.count == 1, let photo = photos.first {
            if let thumbnail = photo.thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: DS.Size.carrierImage)
                    .clipShape(RoundedRectangle.dsCard)
                    .overlay(RoundedRectangle.dsCard.strokeBorder(DS.Palette.surfaceStroke, lineWidth: 1))
                    .accessibilityHidden(true)
            }
        } else {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                CardLabel(text: String(localized: L10n.Clean.photoCount(photos.count)))
                    .padding(.horizontal, DS.Spacing.xs)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: DS.Spacing.s) {
                        ForEach(photos) { tile(for: $0) }
                    }
                }
                .frame(height: Self.tile)
            }
        }
    }

    private func tile(for photo: PhotoCleanupModel.Photo) -> some View {
        ZStack {
            RoundedRectangle.dsField.fill(DS.Palette.field)
            if let thumbnail = photo.thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            }
            if photo.failure != nil {
                Image(systemName: Icons.warning)
                    .foregroundStyle(DS.Palette.danger)
                    .padding(DS.Spacing.s)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
        .frame(width: Self.tile, height: Self.tile)
        .clipShape(RoundedRectangle.dsField)
        .accessibilityHidden(true)
    }
}

// MARK: - Findings

/// What the files say, in four rows. After cleaning, only what was removed.
private struct FindingsCard: View {
    let findings: [PhotoFindings]
    let isCleaned: Bool

    private struct Row: Identifiable {
        let id: String
        let icon: String
        let title: LocalizedStringResource
        /// nil when nothing was found.
        let value: String?
    }

    var body: some View {
        let rows = isCleaned ? self.rows.filter { $0.value != nil } : self.rows
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                CardLabel(text: String(localized: isCleaned ? L10n.Clean.removed : L10n.Clean.found))
                ForEach(rows) { row(for: $0) }
                if !isCleaned, !findings.contains(where: \.hasLocation) {
                    Text(L10n.Clean.noLocation)
                        .font(.caption)
                        .foregroundStyle(DS.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .dsCard()
        }
    }

    private func row(for row: Row) -> some View {
        let isFound = row.value != nil
        let tint = isCleaned ? DS.Palette.success : (isFound ? DS.Palette.warning : DS.Palette.textSecondary)
        return HStack(alignment: .center, spacing: DS.Spacing.m) {
            Image(systemName: isCleaned ? Icons.confirm : row.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: DS.Size.iconButton, height: DS.Size.iconButton)
                .background(Circle().fill(DS.Palette.tint(tint)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DS.Palette.textPrimary)
                Text(verbatim: row.value ?? String(localized: L10n.Clean.notFound))
                    .font(.caption)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var rows: [Row] {
        [
            Row(id: "location", icon: Icons.foundLocation, title: L10n.Clean.location,
                value: value(for: \.hasLocation, detail: Self.location)),
            Row(id: "date", icon: Icons.foundDate, title: L10n.Clean.date,
                value: value(for: \.hasDate) { $0.date?.formatted(date: .long, time: .shortened) }),
            Row(id: "device", icon: Icons.foundDevice, title: L10n.Clean.device,
                value: value(for: { $0.device != nil }, detail: \.device)),
            Row(id: "other", icon: Icons.foundOther, title: L10n.Clean.other, value: other),
        ]
    }

    /// The value itself for one photo, "2 of 5" for several.
    private func value(for isFound: (PhotoFindings) -> Bool, detail: (PhotoFindings) -> String?) -> String? {
        let count = findings.filter(isFound).count
        guard count > 0 else { return nil }
        if findings.count == 1 { return detail(findings[0]) ?? String(localized: L10n.Clean.present) }
        return String(localized: L10n.Clean.countOfTotal(count, findings.count))
    }

    private nonisolated static func location(_ findings: PhotoFindings) -> String? {
        let coordinate = findings.coordinate.map {
            String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), $0.latitude, $0.longitude)
        }
        let parts = [findings.placeName, coordinate].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var other: String? {
        let kinds = findings.reduce(into: Set<PhotoFindings.Other>()) { $0.formUnion($1.other) }
        let names = PhotoFindings.Other.allCases.filter(kinds.contains).map { kind -> String in
            switch kind {
            case .author:    return String(localized: L10n.Clean.author)
            case .caption:   return String(localized: L10n.Clean.caption)
            case .software:  return String(localized: L10n.Clean.software)
            case .technical: return String(localized: L10n.Clean.technical)
            }
        }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }
}
