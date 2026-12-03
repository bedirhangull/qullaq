//
//  QComponents.swift
//  Qullaq
//
//  Static building blocks: card surface, section label, segmented control, toggle, status
//  badge, category tag, avatars, pixel bullet, skeleton bars. Values only from QTokens.
//

import SwiftUI

// MARK: - Card

/// The card surface: white 3.5 %, a 1 px inner hairline and a 1 px top highlight.
struct QCardBackground: View {
    var radius: CGFloat = QTokens.Radius.l
    var fill: Color = QTokens.Fill.card
    var stroke: Color = QTokens.Fill.cardStroke
    var highlight: Color? = QTokens.Fill.cardHighlight

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(fill)
            .overlay(shape.strokeBorder(stroke, lineWidth: QTokens.Stroke.hairline))
            .overlay(alignment: .top) {
                if let highlight {
                    shape.strokeBorder(highlight, lineWidth: QTokens.Stroke.hairline)
                        .mask(alignment: .top) { Rectangle().frame(height: QTokens.Stroke.hairline) }
                }
            }
    }
}

struct QCard<Content: View>: View {
    var padding: EdgeInsets = EdgeInsets(top: QTokens.Space.l, leading: QTokens.Space.lx, bottom: QTokens.Space.l, trailing: QTokens.Space.lx)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(QCardBackground())
    }
}

/// A 1 px separator between rows inside a card.
struct QRowSeparator: View {
    var body: some View {
        Rectangle().fill(QTokens.Fill.rowSeparator).frame(height: QTokens.Stroke.hairline)
    }
}

// MARK: - Labels

/// 11 semibold, +0.02 em, tertiary ("Kararlar", "Linear bağlamı").
struct QSectionLabel: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .qText(QTokens.Typography.section)
                .foregroundStyle(QTokens.Text.section)
            Spacer(minLength: QTokens.Space.m)
            if let trailing {
                Text(trailing)
                    .qText(QTokens.Typography.mono)
                    .foregroundStyle(QTokens.Text.timestamp)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The 4 pt violet square used as a bullet ("Kararlar").
struct QPixelBullet: View {
    var body: some View {
        Rectangle()
            .fill(QTokens.Palette.primary)
            .frame(width: QTokens.Size.pixelBullet, height: QTokens.Size.pixelBullet)
            .accessibilityHidden(true)
    }
}

// MARK: - Segmented control

/// A segmented control whose thumb slides between options with a small overshoot.
struct QSegmented<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let label: String
        var count: String?
        var id: String { label }
    }

    let options: [Option]
    @Binding var selection: Value
    var height: CGFloat = QTokens.Size.segmentHeight
    var accessibilityLabel: String

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.selection) {
                        selection = option.value
                    }
                } label: {
                    HStack(spacing: QTokens.Space.s) {
                        Text(option.label)
                            .qText(QTokens.Typography.calloutMedium)
                        if let count = option.count {
                            Text(count)
                                .qText(QTokens.Typography.monoSmall)
                                .foregroundStyle(QTokens.Text.meta)
                        }
                    }
                    .foregroundStyle(selected ? QTokens.Text.primary : QTokens.Text.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous)
                                .fill(QTokens.Fill.thumb)
                                .overlay(alignment: .top) {
                                    RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous)
                                        .strokeBorder(QTokens.Fill.thumbHighlight, lineWidth: QTokens.Stroke.hairline)
                                        .mask(alignment: .top) { Rectangle().frame(height: QTokens.Stroke.hairline) }
                                }
                                .shadow(color: QTokens.Gradient.segmentThumbShadow, radius: QTokens.Gradient.smallShadowRadius, y: QTokens.Gradient.smallShadowY)
                                .matchedGeometryEffect(id: "thumb", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(QSegmentButtonStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(QTokens.Size.segmentInset)
        .background(
            QCardBackground(radius: QTokens.Radius.m, fill: QTokens.Fill.track, stroke: QTokens.Fill.trackStroke, highlight: nil)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Segment buttons only brighten on hover; the thumb shows the selection.
private struct QSegmentButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(hovering ? QTokens.Motion.hoverBrightness : 0)
            .animation(QTokens.Motion.hover, value: hovering)
            .onHover { hovering = $0 }
    }
}

// MARK: - Toggle

/// 32 × 20 switch, violet when on; the knob springs with a slight overshoot.
struct QToggle: View {
    @Binding var isOn: Bool
    var label: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.selection) { isOn.toggle() }
        } label: {
            Capsule()
                .fill(isOn ? QTokens.Palette.primary : QTokens.Fill.toggleOff)
                .frame(width: QTokens.Size.toggleWidth, height: QTokens.Size.toggleHeight)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(QTokens.Fill.toggleKnob)
                        .frame(width: QTokens.Size.toggleKnob, height: QTokens.Size.toggleKnob)
                        .shadow(color: QTokens.Gradient.knobShadow, radius: QTokens.Gradient.smallShadowRadius, y: QTokens.Gradient.smallShadowY)
                        .padding(QTokens.Size.toggleInset)
                }
                .animation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.toggleFill, value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "Açık" : "Kapalı")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Badges and tags

/// Connection state in a settings header: Bağlı / Hata / Bağlı değil.
struct QStatusBadge: View {
    enum Kind { case connected, error, disconnected }

    let kind: Kind
    var text: String? = nil

    private var label: String {
        if let text { return text }
        switch kind {
        case .connected: return "Bağlı"
        case .error: return "Hata"
        case .disconnected: return "Bağlı değil"
        }
    }

    var body: some View {
        HStack(spacing: QTokens.Space.s) {
            switch kind {
            case .connected:
                Circle().fill(QTokens.Palette.success).frame(width: QTokens.Size.badgeDot, height: QTokens.Size.badgeDot)
            case .error:
                Circle().fill(QTokens.Palette.error).frame(width: QTokens.Size.badgeDot, height: QTokens.Size.badgeDot)
            case .disconnected:
                Circle().strokeBorder(QTokens.Fill.neutralBadgeRing, lineWidth: QTokens.Stroke.spinner)
                    .frame(width: QTokens.Size.badgeDot, height: QTokens.Size.badgeDot)
            }
            Text(label).qText(QTokens.Typography.captionMedium)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, QTokens.Space.m)
        .frame(height: QTokens.Size.badgeHeight)
        .background(RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous).fill(background))
        .accessibilityElement(children: .combine)
    }

    private var foreground: Color {
        switch kind {
        case .connected: return QTokens.Palette.success
        case .error: return QTokens.Palette.error
        case .disconnected: return QTokens.Text.muted
        }
    }

    private var background: Color {
        switch kind {
        case .connected: return QTokens.Fill.successBadge
        case .error: return QTokens.Fill.errorBadge
        case .disconnected: return QTokens.Fill.neutralBadge
        }
    }
}

/// Task category ("Bug", "Feature", …) in its oklch color.
struct QCategoryTag: View {
    let category: TaskCategory

    var body: some View {
        Text(category.label)
            .qText(QTokens.Typography.tag)
            .foregroundStyle(QTokens.Category.foreground(category))
            .padding(.horizontal, QTokens.Size.tagPadding)
            .frame(height: QTokens.Size.tagHeight)
            .background(
                RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous)
                    .fill(QTokens.Category.background(category))
            )
            .accessibilityLabel("Kategori: \(category.label)")
    }
}

/// Small status label next to an id (Linear "In Progress", "Eşleşme yok").
struct QStatusTag: View {
    let text: String
    var foreground: Color = QTokens.Palette.speakerMe
    var background: Color = QTokens.Fill.primaryTint

    var body: some View {
        Text(text)
            .qText(QTokens.Typography.badge)
            .foregroundStyle(foreground)
            .padding(.horizontal, QTokens.Space.s)
            .frame(height: QTokens.Size.statusTagHeight)
            .background(RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous).fill(background))
    }
}

/// "⌘K" keycap.
struct QKeycap: View {
    let text: String

    var body: some View {
        Text(text)
            .qText(QTokens.Typography.monoMedium)
            .padding(.horizontal, QTokens.Size.keycapPaddingH)
            .padding(.vertical, QTokens.Size.keycapPaddingV)
            .background(RoundedRectangle(cornerRadius: QTokens.Radius.xs, style: .continuous).fill(QTokens.Fill.keycap))
    }
}

// MARK: - Avatars

/// Initials in a circle. `.me` / `.them` follow the speaker colors; `.neutral` is a plain disc.
struct QAvatar: View {
    enum Tone { case me, them, neutral, mine }

    let name: String
    var tone: Tone = .neutral
    var size: CGFloat = QTokens.Size.avatar
    var ringed = false

    static func initials(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased(with: Locale(identifier: "tr_TR"))
    }

    var body: some View {
        Text(Self.initials(name))
            .qText(size >= QTokens.Size.avatar ? QTokens.Typography.avatar : QTokens.Typography.avatarSmall)
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(Circle().fill(background))
            .overlay {
                if ringed {
                    Circle().strokeBorder(QTokens.Fill.avatarRing, lineWidth: QTokens.Size.avatarRing)
                        .padding(-QTokens.Size.avatarRing)
                }
            }
            .accessibilityLabel(name)
    }

    private var foreground: Color {
        switch tone {
        case .me: return QTokens.Palette.speakerMe
        case .them: return QTokens.Palette.speakerThem
        case .neutral, .mine: return QTokens.Text.primary
        }
    }

    private var background: Color {
        switch tone {
        case .me: return QTokens.Fill.avatarMe
        case .them: return QTokens.Fill.avatarThem
        case .neutral: return QTokens.Fill.avatarNeutral
        case .mine: return QTokens.Fill.primaryAvatar
        }
    }
}

/// Overlapping avatars (welcome card).
struct QAvatarStack: View {
    let names: [String]
    var limit = 3

    var body: some View {
        HStack(spacing: QTokens.Size.avatarOverlap) {
            ForEach(Array(names.prefix(limit).enumerated()), id: \.offset) { index, name in
                QAvatar(name: name, tone: index.isMultiple(of: 2) ? .them : .me, ringed: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names.joined(separator: ", "))
    }
}

// MARK: - Skeleton

/// A loading bar with a soft shine moving across (static with Reduce Motion).
struct QSkeletonBar: View {
    var height: CGFloat = QTokens.Size.skeletonBar
    var delay: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: QTokens.Radius.skeleton, style: .continuous)
        Group {
            if reduceMotion {
                shape.fill(QTokens.Fill.skeletonBase)
            } else {
                TimelineView(.animation) { context in
                    let period = QTokens.Motion.shimmerPeriod
                    let t = (context.date.timeIntervalSinceReferenceDate - delay).truncatingRemainder(dividingBy: period) / period
                    let eased = 0.5 - 0.5 * cos(t * .pi)
                    // The shine travels from 150 % to −50 % of the width.
                    let center = 1.5 - 2 * eased
                    shape.fill(
                        LinearGradient(
                            stops: [
                                .init(color: QTokens.Fill.skeletonBase, location: center - QTokens.Size.shimmerWidth),
                                .init(color: QTokens.Fill.skeletonShine, location: center),
                                .init(color: QTokens.Fill.skeletonBase, location: center + QTokens.Size.shimmerWidth),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Panel light

/// The open panel's light: a violet radial glow rising from just below the bottom edge
/// (CSS `radial-gradient(120% 55% at 50% 118%, primary .22, transparent 70%)`).
struct QPanelGlow: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * QTokens.Gradient.panelGlowCenter.x, y: size.height * QTokens.Gradient.panelGlowCenter.y)
            let radiusX = size.width * QTokens.Gradient.panelGlowWidth
            let radiusY = size.height * QTokens.Gradient.panelGlowHeight
            var ellipse = context
            // Draw a unit-circle gradient stretched into the ellipse.
            ellipse.translateBy(x: center.x, y: center.y)
            ellipse.scaleBy(x: radiusX, y: radiusY)
            ellipse.fill(
                Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: QTokens.Gradient.panelGlowColor, location: 0),
                        .init(color: QTokens.Gradient.panelGlowColor.opacity(0), location: QTokens.Gradient.panelGlowFalloff),
                    ]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: 1
                )
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
