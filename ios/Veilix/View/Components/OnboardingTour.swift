//
//  OnboardingTour.swift
//  Veilix
//
//  First-run interactive tour. Subviews report their frames via PreferenceKey;
//  the tour overlay dims everything except the highlighted region, anchors a
//  tooltip card next to it, and steps through 4 narrated screens.
//

import SwiftUI

// MARK: - Tour target IDs

enum TourTarget: String, CaseIterable, Hashable {
    case imagePicker
    case settingsCard
    case messageField
    case actionButtons
}

// MARK: - Frame propagation

struct TourFramesKey: PreferenceKey {
    static let defaultValue: [TourTarget: CGRect] = [:]
    static func reduce(value: inout [TourTarget: CGRect], nextValue: () -> [TourTarget: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, b in b })
    }
}

extension View {
    /// Marks this view as a target the onboarding tour can highlight. Frames
    /// are captured in `.global` coordinates so they align with the tour's
    /// full-screen overlay (which uses `ignoresSafeArea` for the dimmer).
    func tourTarget(_ id: TourTarget) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: TourFramesKey.self,
                    value: [id: geo.frame(in: .global)]
                )
            }
        )
    }
}

// MARK: - Tour overlay

struct OnboardingTour: View {
    let frames: [TourTarget: CGRect]
    let onFinish: () -> Void

    @State private var stepIndex = 0

    private struct Step {
        let target: TourTarget
        let title: LocalizedStringResource
        let body: LocalizedStringResource
    }

    private let steps: [Step] = [
        .init(target: .imagePicker,
              title: L10n.Tour.pickerTitle,
              body:  L10n.Tour.pickerBody),
        .init(target: .settingsCard,
              title: L10n.Tour.settingsTitle,
              body:  L10n.Tour.settingsBody),
        .init(target: .messageField,
              title: L10n.Tour.messageTitle,
              body:  L10n.Tour.messageBody),
        .init(target: .actionButtons,
              title: L10n.Tour.actionsTitle,
              body:  L10n.Tour.actionsBody)
    ]

    private var current: Step { steps[stepIndex] }
    private var isLast: Bool { stepIndex == steps.count - 1 }
    private var highlightFrame: CGRect? { frames[current.target] }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                dimmer(in: geo.size)
                    .contentShape(Rectangle())
                    .onTapGesture { advance() }

                if let frame = highlightFrame {
                    tooltip
                        .position(tooltipPosition(for: frame, screen: geo.size))
                }
            }
            .animation(.snappy(duration: 0.3), value: stepIndex)
        }
        // Full-screen reader: geo.size = window size, drawing origin = screen
        // top. Captured target frames are in `.global` coords, so the cutout
        // lands exactly on the element.
        .ignoresSafeArea()
        .transition(.opacity)
    }

    // MARK: Dimmer with cutout

    private func dimmer(in size: CGSize) -> some View {
        Canvas { context, _ in
            // Full-screen dim
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(.black.opacity(0.72))
            )

            // Punch a hole around the highlight
            if let frame = highlightFrame {
                let inset = frame.insetBy(dx: -6, dy: -6)
                context.blendMode = .destinationOut
                context.fill(
                    Path(roundedRect: inset, cornerRadius: 14),
                    with: .color(.white)
                )
            }
        }
        .compositingGroup()
    }

    // MARK: Tooltip card

    private var tooltip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(stepIndex + 1) / \(steps.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(BrandColors.cyan)
                Spacer()
                Button(L10n.Tour.skip, action: onFinish)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(BrandColors.textSecondary)
            }

            Text(current.title)
                .font(.headline)
                .foregroundStyle(BrandColors.textPrimary)

            Text(current.body)
                .font(.subheadline)
                .foregroundStyle(BrandColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: advance) {
                Text(isLast ? L10n.Tour.done : L10n.Tour.next)
            }
            .buttonStyle(PrimaryActionStyle())
        }
        .padding(16)
        .frame(maxWidth: 320, alignment: .leading)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(BrandColors.violet.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
    }

    // Place tooltip below the highlight when there's room, otherwise above.
    private func tooltipPosition(for frame: CGRect, screen: CGSize) -> CGPoint {
        let tooltipWidth: CGFloat = 320
        let tooltipHeight: CGFloat = 180 // estimated; tooltip is short enough
        let margin: CGFloat = 16

        let xCenter = min(
            max(tooltipWidth / 2 + margin, frame.midX),
            screen.width - tooltipWidth / 2 - margin
        )

        let belowY = frame.maxY + tooltipHeight / 2 + 24
        let aboveY = frame.minY - tooltipHeight / 2 - 24

        let useBelow = belowY + tooltipHeight / 2 < screen.height - margin
        return CGPoint(x: xCenter, y: useBelow ? belowY : aboveY)
    }

    private func advance() {
        if isLast {
            onFinish()
        } else {
            stepIndex += 1
        }
    }
}
