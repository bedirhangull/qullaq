//
//  QButtonStyles.swift
//  Qullaq
//
//  Every clickable thing uses one of these: hover lightens the background in ~150 ms, press
//  scales to 0.97 (icon buttons 0.9) and springs back on release. Reduce Motion keeps the
//  color changes and drops the scale.
//

import SwiftUI

/// Shared hover/press plumbing for the styles below.
private struct QPressable<Content: View>: View {
    let isPressed: Bool
    let pressedScale: CGFloat
    @ViewBuilder let content: (_ hovering: Bool, _ pressed: Bool) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        content(hovering && isEnabled, isPressed && isEnabled)
            .scaleEffect(isPressed && isEnabled && !reduceMotion ? pressedScale : 1)
            .opacity(isEnabled ? 1 : QTokens.Motion.disabledOpacity)
            .animation(isPressed ? QTokens.Motion.press : (reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.release), value: isPressed)
            .animation(QTokens.Motion.hover, value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Rectangle())
    }
}

/// The main action: the violet gradient, white semibold label. One per screen.
struct QPrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = QTokens.Size.buttonHeight
    var horizontalPadding: CGFloat = QTokens.Size.buttonPaddingPrimary
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScale) { hovering, pressed in
            HStack(spacing: QTokens.Size.buttonIconGap) { configuration.label }
                .qText(QTokens.Typography.bodyStrong)
                .foregroundStyle(QTokens.Text.onPrimary)
                .padding(.horizontal, horizontalPadding)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .background {
                    let shape = RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                    shape.fill(QTokens.Gradient.primary)
                        .overlay(alignment: .top) {
                            shape.strokeBorder(QTokens.Gradient.primaryButtonTopHighlight, lineWidth: QTokens.Stroke.hairline)
                                .mask(VStack { Rectangle().frame(height: QTokens.Stroke.hairline); Spacer(minLength: 0) })
                        }
                        .overlay(alignment: .bottom) {
                            shape.strokeBorder(QTokens.Gradient.primaryButtonBottomShade, lineWidth: QTokens.Stroke.hairline)
                                .mask(VStack { Spacer(minLength: 0); Rectangle().frame(height: QTokens.Stroke.hairline) })
                        }
                        .shadow(color: QTokens.Gradient.primaryButtonGlow, radius: QTokens.Gradient.primaryButtonGlowRadius, y: QTokens.Gradient.primaryButtonGlowY)
                }
                .brightness(pressed ? QTokens.Motion.pressBrightness : (hovering ? QTokens.Motion.hoverBrightness : 0))
        }
    }
}

/// The primary button's size in solid red: an action that asks to be confirmed ("Emin misin? Bitir").
struct QConfirmButtonStyle: ButtonStyle {
    var height: CGFloat = QTokens.Size.buttonHeight
    var horizontalPadding: CGFloat = QTokens.Size.buttonPaddingPrimary

    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScale) { hovering, pressed in
            HStack(spacing: QTokens.Size.buttonIconGap) { configuration.label }
                .qText(QTokens.Typography.bodyStrong)
                .foregroundStyle(QTokens.Text.primary)
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(hovering ? QTokens.Fill.confirmButtonHover : QTokens.Fill.confirmButton)
                )
                .brightness(pressed ? QTokens.Motion.pressBrightness : 0)
        }
    }
}

/// Secondary: a soft white surface with a hairline and a top highlight.
struct QSecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = QTokens.Size.buttonHeight
    var horizontalPadding: CGFloat = QTokens.Size.buttonPaddingSecondary
    var text: QTokens.TextStyle = QTokens.Typography.bodyMedium
    var tint: Color = QTokens.Text.primary
    var pressedScale: CGFloat = QTokens.Motion.pressScale

    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: pressedScale) { hovering, pressed in
            HStack(spacing: QTokens.Size.buttonIconGap) { configuration.label }
                .qText(text)
                .foregroundStyle(tint)
                .padding(.horizontal, horizontalPadding)
                .frame(height: height)
                .background(
                    QCardBackground(
                        radius: QTokens.Radius.m,
                        fill: pressed ? QTokens.Fill.secondaryPressed : (hovering ? QTokens.Fill.secondaryHover : QTokens.Fill.secondary),
                        stroke: QTokens.Fill.secondaryStroke
                    )
                )
        }
    }
}

/// Tertiary: text only; hover adds a faint surface and brightens the label.
struct QTertiaryButtonStyle: ButtonStyle {
    var height: CGFloat = QTokens.Size.buttonHeight

    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScale) { hovering, _ in
            HStack(spacing: QTokens.Size.buttonIconGap) { configuration.label }
                .qText(QTokens.Typography.bodyMedium)
                .foregroundStyle(hovering ? QTokens.Text.primary : QTokens.Text.muted)
                .padding(.horizontal, QTokens.Size.buttonPaddingTertiary)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(hovering ? QTokens.Fill.tertiaryHover : .clear)
                )
        }
    }
}

/// A square icon button (Settings, Küçült). Press scales to 0.9. `active` marks the screen
/// the panel is on (header navigation): white glyph on the hover surface.
struct QIconButtonStyle: ButtonStyle {
    var size: CGFloat = QTokens.Size.iconButton
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScaleIcon) { hovering, pressed in
            configuration.label
                .foregroundStyle(active || hovering || pressed ? QTokens.Text.primary : QTokens.Text.quiet)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(pressed ? QTokens.Fill.iconPressed : (active || hovering ? QTokens.Fill.iconHover : .clear))
                )
        }
    }
}

/// The header's back link ("‹ Geçmiş"): 26 pt, chevron + 12 pt medium label in secondary
/// white; hover adds a faint surface and brightens the label, press scales to .96.
struct QBackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScaleSmall) { hovering, _ in
            HStack(spacing: QTokens.Size.backButtonGap) { configuration.label }
                .qText(QTokens.Typography.calloutMedium)
                .foregroundStyle(hovering ? QTokens.Text.primary : QTokens.Text.secondary)
                .padding(.leading, QTokens.Size.backButtonLeading)
                .padding(.trailing, QTokens.Size.buttonPaddingMini)
                .frame(height: QTokens.Size.buttonHeightSmall)
                .background(
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(hovering ? QTokens.Fill.secondary : .clear)
                )
        }
    }
}

/// A full-width list row (history, settings rows that open something).
struct QRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScaleRow) { hovering, pressed in
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, QTokens.Space.l)
                .padding(.vertical, QTokens.Space.ml)
                .background(
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(pressed ? QTokens.Fill.rowPressed : (hovering ? QTokens.Fill.rowHover : .clear))
                )
        }
    }
}

/// "Tekrar dene": a small red-tinted button.
struct QDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScaleSmall) { hovering, _ in
            HStack(spacing: QTokens.Space.xs) { configuration.label }
                .qText(QTokens.Typography.captionMedium)
                .foregroundStyle(QTokens.Text.primary)
                .padding(.horizontal, QTokens.Size.buttonPaddingMini)
                .frame(height: QTokens.Size.buttonHeightMini)
                .background(
                    QCardBackground(
                        radius: QTokens.Radius.m,
                        fill: hovering ? QTokens.Fill.errorButtonHover : QTokens.Fill.errorButton,
                        stroke: QTokens.Fill.errorButtonStroke,
                        highlight: nil
                    )
                )
        }
    }
}

/// A text link styled button ("Değiştir").
struct QLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QPressable(isPressed: configuration.isPressed, pressedScale: QTokens.Motion.pressScale) { hovering, _ in
            configuration.label
                .qText(QTokens.Typography.callout)
                .foregroundStyle(QTokens.Palette.primaryLight)
                .brightness(hovering ? QTokens.Motion.hoverBrightness : 0)
        }
    }
}

extension ButtonStyle where Self == QPrimaryButtonStyle {
    static var qPrimary: QPrimaryButtonStyle { QPrimaryButtonStyle() }
}

extension ButtonStyle where Self == QSecondaryButtonStyle {
    static var qSecondary: QSecondaryButtonStyle { QSecondaryButtonStyle() }
    /// 26 pt, 12 pt label ("Linear'a ekle", "Yeniden bağlan").
    static var qSecondarySmall: QSecondaryButtonStyle {
        QSecondaryButtonStyle(
            height: QTokens.Size.buttonHeightSmall,
            horizontalPadding: QTokens.Size.buttonPaddingSmall,
            text: QTokens.Typography.calloutMedium,
            pressedScale: QTokens.Motion.pressScaleSmall
        )
    }
}

extension ButtonStyle where Self == QTertiaryButtonStyle {
    static var qTertiary: QTertiaryButtonStyle { QTertiaryButtonStyle() }
}

extension ButtonStyle where Self == QIconButtonStyle {
    static var qIcon: QIconButtonStyle { QIconButtonStyle() }
}

extension ButtonStyle where Self == QBackButtonStyle {
    static var qBack: QBackButtonStyle { QBackButtonStyle() }
}

extension ButtonStyle where Self == QRowButtonStyle {
    static var qRow: QRowButtonStyle { QRowButtonStyle() }
}

extension ButtonStyle where Self == QDangerButtonStyle {
    static var qDanger: QDangerButtonStyle { QDangerButtonStyle() }
}

extension ButtonStyle where Self == QLinkButtonStyle {
    static var qLink: QLinkButtonStyle { QLinkButtonStyle() }
}
