//
//  QTokens.swift
//  Qullaq
//
//  The one source of every color, type style, radius, spacing, size and motion value in the UI.
//  Values come from design/QullaqPanel.dc.html and design/Qullaq.dc.html (the UI spec, kept
//  locally) and the redesign brief. Views and components never hold their own hex, radius,
//  duration or spring: add a token here instead.
//

import AppKit
import SwiftUI

enum QTokens {
    // MARK: - Palette

    enum Palette {
        static let primary = Color(qHex: 0x9418ED)
        static let primaryLight = Color(qHex: 0xB35BFF)
        static let primaryDeep = Color(qHex: 0x5F0E9E)
        static let panelTint = Color(qHex: 0x140A1F)
        static let surface = Color(qHex: 0x0A0A0F)
        /// The panel itself: pure black so it merges with the hardware notch.
        static let panel = Color.black
        static let speakerMe = Color(qHex: 0xC7A4FF)
        static let speakerThem = Color(qHex: 0xEE7BE0)
        static let success = Color(qHex: 0x3ED598)
        static let error = Color(qHex: 0xFF5A6E)
        static let white = Color.white

        /// AppKit copies for images drawn outside SwiftUI (menu bar item, app icon).
        static let primaryNS = NSColor(qHex: 0x9418ED)
        static let surfaceNS = NSColor(qHex: 0x0A0A0F)
    }

    // MARK: - Text

    enum Text {
        static let base = Color(qHex: 0xF3F0F7)
        static let primary = base
        /// Live transcript lines.
        static let transcript = base.opacity(0.92)
        /// Long reading text: summary paragraph, corrected transcript.
        static let reading = base.opacity(0.86)
        /// Text inside an error box.
        static let errorBody = base.opacity(0.78)
        /// "Diğer" category tag.
        static let neutralTag = base.opacity(0.72)
        /// Settings row labels.
        static let rowLabel = base.opacity(0.70)
        static let secondary = base.opacity(0.62)
        /// Icon buttons at rest, empty-state body, raw transcript.
        static let quiet = base.opacity(0.60)
        /// Linear context notes.
        static let note = base.opacity(0.58)
        /// Inactive segments, tertiary buttons, legends.
        static let muted = base.opacity(0.55)
        /// Active step subtitle.
        static let subtle = base.opacity(0.50)
        /// Meta lines (date · duration · people).
        static let meta = base.opacity(0.45)
        /// Section labels ("Kararlar", "Özet").
        static let section = base.opacity(0.42)
        static let tertiary = base.opacity(0.40)
        /// Timestamps.
        static let timestamp = base.opacity(0.36)
        /// Disclosure chevrons.
        static let chevron = base.opacity(0.28)
        static let onPrimary = Color.white
    }

    // MARK: - Surfaces and lines (white over black)

    enum Fill {
        /// Card body.
        static let card = Color.white.opacity(0.035)
        /// Card 1 px inner border.
        static let cardStroke = Color.white.opacity(0.07)
        /// Card 1 px top highlight.
        static let cardHighlight = Color.white.opacity(0.06)
        static let hairline = Color.white.opacity(0.07)
        /// Row separators inside a card.
        static let rowSeparator = Color.white.opacity(0.06)

        static let secondary = Color.white.opacity(0.07)
        static let secondaryHover = Color.white.opacity(0.11)
        static let secondaryPressed = Color.white.opacity(0.14)
        static let secondaryStroke = Color.white.opacity(0.06)

        static let tertiaryHover = Color.white.opacity(0.05)
        static let iconHover = Color.white.opacity(0.08)
        static let iconPressed = Color.white.opacity(0.12)
        static let rowHover = Color.white.opacity(0.05)
        static let rowPressed = Color.white.opacity(0.08)

        static let track = Color.white.opacity(0.05)
        static let trackStroke = Color.white.opacity(0.05)
        static let thumb = Color.white.opacity(0.10)
        static let thumbHighlight = Color.white.opacity(0.08)

        static let field = Color.white.opacity(0.05)
        static let fieldStroke = Color.white.opacity(0.06)
        static let keycap = Color.white.opacity(0.06)
        static let menu = Color.white.opacity(0.06)

        static let toggleOff = Color.white.opacity(0.14)
        static let toggleKnob = Color.white
        static let spinnerTrack = Color.white.opacity(0.14)
        static let pendingRing = Color.white.opacity(0.16)
        static let skeletonBase = Color.white.opacity(0.04)
        static let skeletonShine = Color.white.opacity(0.10)
        static let avatarNeutral = Color.white.opacity(0.12)
        static let neutralTag = Color.white.opacity(0.07)
        static let neutralBadge = Color.white.opacity(0.06)
        static let neutralBadgeRing = Text.base.opacity(0.45)
        static let countdownTrack = Color.white.opacity(0.06)
        static let menuBarIconActive = Color.white.opacity(0.16)
        static let menuBarIconHover = Color.white.opacity(0.14)

        static let primaryTint = Palette.primary.opacity(0.16)
        static let primarySkeleton = Palette.primary.opacity(0.14)
        static let primaryAvatar = Palette.primary.opacity(0.45)
        static let successTint = Palette.success.opacity(0.14)
        static let successBadge = Palette.success.opacity(0.10)
        /// The closed notch's 16 pt "Bitti" / "Hata" circles.
        static let successMark = Palette.success.opacity(0.18)
        static let errorMark = Palette.error.opacity(0.18)
        static let errorBadge = Palette.error.opacity(0.10)
        static let errorBox = Palette.error.opacity(0.07)
        static let errorBoxStroke = Palette.error.opacity(0.16)
        static let errorButton = Palette.error.opacity(0.12)
        static let errorButtonHover = Palette.error.opacity(0.20)
        static let errorButtonStroke = Palette.error.opacity(0.22)
        /// "Emin misin? Bitir": the armed finish button, a solid red the eye can't miss.
        static let confirmButton = Palette.error.opacity(0.88)
        static let confirmButtonHover = Palette.error

        /// Settings group monogram tile ("C", "L", "N").
        static let monogram = Color(qHex: 0x21182C)
        static let monogramText = Color(qHex: 0xE9D9FF)
        /// Avatars in the welcome card: the other side / me.
        static let avatarThem = Color(qHex: 0x3A2140)
        static let avatarMe = Color(qHex: 0x2A2142)
        static let avatarRing = Color(qHex: 0x050407)
    }

    // MARK: - Gradients and glows

    enum Gradient {
        /// Primary button and the "listening / recording" accent only: primaryLight → primary →
        /// primaryDeep, top to bottom. The spec's last stop sits at 125 %; at 100 % that blend is #721BBA.
        static let primary = LinearGradient(
            stops: [
                .init(color: Palette.primaryLight, location: 0),
                .init(color: Palette.primary, location: 0.55),
                .init(color: Color(qHex: 0x721BBA), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        /// Progress and countdown lines: deep → primary → light, left to right.
        static let progress = LinearGradient(
            colors: [Palette.primaryDeep, Palette.primary, Palette.primaryLight],
            startPoint: .leading,
            endPoint: .trailing
        )
        static let primaryButtonTopHighlight = Color.white.opacity(0.28)
        static let primaryButtonBottomShade = Color.black.opacity(0.20)
        /// "0 6px 18px −6px rgba(148,24,237,.75)". SwiftUI shadows have no spread, so the −6 spread
        /// is approximated with a tighter radius and lower opacity.
        static let primaryButtonGlow = Palette.primary.opacity(0.55)
        static let primaryButtonGlowRadius: CGFloat = 6
        static let primaryButtonGlowY: CGFloat = 6
        static let progressGlow = Palette.primary.opacity(0.80)

        /// Open panel: violet light rising from below the bottom edge (120 % × 55 % ellipse at 118 %).
        static let panelGlowColor = Palette.primary.opacity(0.22)
        static let panelGlowCenter = UnitPoint(x: 0.5, y: 1.18)
        static let panelGlowWidth: CGFloat = 1.2
        static let panelGlowHeight: CGFloat = 0.55
        static let panelGlowFalloff: CGFloat = 0.7
        static let panelSideLine = Color.white.opacity(0.05)
        static let panelBottomLine = Palette.primaryLight.opacity(0.24)
        static let panelShadow = Color.black.opacity(0.85)
        static let recordingShadow = Palette.primary.opacity(0.60)
        static let doneShadow = Palette.success.opacity(0.45)
        static let pulseGlow = Palette.primary

        static let segmentThumbShadow = Color.black.opacity(0.5)
        static let knobShadow = Color.black.opacity(0.4)
        /// "0 1px 3px": blur 3 → radius 1.5, offset 1 (segment thumb, toggle knob).
        static let smallShadowRadius: CGFloat = 1.5
        static let smallShadowY: CGFloat = 1
        /// Pulse dot glow "0 0 8px" → radius 4; progress line glow "0 0 10px" → radius 5.
        static let pulseGlowRadius: CGFloat = 4
        static let progressGlowRadius: CGFloat = 5
    }

    // MARK: - Category tags (oklch L .82 C .11, background the same color at 13 %)

    enum Category {
        static let lightness = 0.82
        static let chroma = 0.11
        static let backgroundOpacity = 0.13

        static func hue(_ category: TaskCategory) -> Double? {
            switch category {
            case .bug: return 22
            case .feature: return 305
            case .research: return 255
            case .followUp: return 75
            case .meeting: return 340
            case .other: return nil
            }
        }

        static func foreground(_ category: TaskCategory) -> Color {
            guard let hue = hue(category) else { return Text.neutralTag }
            return Color.oklch(lightness, chroma, hue)
        }

        static func background(_ category: TaskCategory) -> Color {
            guard let hue = hue(category) else { return Fill.neutralTag }
            return Color.oklch(lightness, chroma, hue).opacity(backgroundOpacity)
        }
    }

    // MARK: - Type (SF Pro, SF Mono for numbers)

    struct TextStyle {
        let font: Font
        /// Letter spacing in points (the spec's em values × size).
        let tracking: CGFloat
        let lineSpacing: CGFloat

        init(_ font: Font, tracking: CGFloat = 0, lineSpacing: CGFloat = 0) {
            self.font = font
            self.tracking = tracking
            self.lineSpacing = lineSpacing
        }
    }

    enum Typography {
        /// 17 semibold, −0.015 em: session title.
        static let title = TextStyle(.system(size: 17, weight: .semibold), tracking: -0.255)
        /// "Selam 👋": 17 semibold, −0.01 em.
        static let greeting = TextStyle(.system(size: 17, weight: .semibold), tracking: -0.17)
        /// 15 semibold, −0.01 em: screen titles, empty-state title.
        static let headline = TextStyle(.system(size: 15, weight: .semibold), tracking: -0.15)
        static let bodyStrong = TextStyle(.system(size: 13, weight: .semibold))
        static let bodyMedium = TextStyle(.system(size: 13, weight: .medium))
        static let body = TextStyle(.system(size: 13))
        /// Transcript lines (line height 1.5).
        static let transcript = TextStyle(.system(size: 13), lineSpacing: 6.5)
        /// Summary paragraph (line height 1.6).
        static let reading = TextStyle(.system(size: 13), lineSpacing: 7.8)
        static let callout = TextStyle(.system(size: 12))
        static let calloutMedium = TextStyle(.system(size: 12, weight: .medium))
        static let calloutStrong = TextStyle(.system(size: 12, weight: .semibold))
        static let caption = TextStyle(.system(size: 11.5))
        static let captionMedium = TextStyle(.system(size: 11.5, weight: .medium))
        /// Section labels: 11 semibold, +0.02 em, tertiary.
        static let section = TextStyle(.system(size: 11, weight: .semibold), tracking: 0.22)
        static let tag = TextStyle(.system(size: 11, weight: .semibold))
        static let badge = TextStyle(.system(size: 10.5, weight: .semibold))
        static let avatar = TextStyle(.system(size: 10, weight: .semibold))
        static let avatarSmall = TextStyle(.system(size: 9, weight: .semibold))
        static let monogram = TextStyle(.system(size: 12, weight: .bold))

        /// Live timer: SF Mono 28 medium, −0.02 em, tabular.
        static let timerLarge = TextStyle(.system(size: 28, weight: .medium, design: .monospaced).monospacedDigit(), tracking: -0.56)
        /// Closed-notch timer and step counter: SF Mono 12 medium.
        static let timerSmall = TextStyle(.system(size: 12, weight: .medium, design: .monospaced).monospacedDigit())
        /// Timestamps, ids, counts: SF Mono 11.
        static let mono = TextStyle(.system(size: 11, design: .monospaced).monospacedDigit())
        static let monoMedium = TextStyle(.system(size: 11, weight: .medium, design: .monospaced).monospacedDigit())
        static let monoSmall = TextStyle(.system(size: 10.5, weight: .medium, design: .monospaced).monospacedDigit())
    }

    // MARK: - Shape and space

    enum Radius {
        /// Keycap.
        static let xs: CGFloat = 4
        /// Tags, badges, segment thumbs.
        static let s: CGFloat = 6
        /// Buttons, fields, segmented tracks, menu bar panel inner items.
        static let m: CGFloat = 8
        /// Cards.
        static let l: CGFloat = 12
        /// Open panel corners, empty-state tile.
        static let xl: CGFloat = 16
        /// Closed notch bottom corners.
        static let notchClosed: CGFloat = 12
        /// Concave "ears" where the shape meets the menu bar.
        static let ear: CGFloat = 10
        /// Skeleton bars.
        static let skeleton: CGFloat = 5
    }

    /// 4/8 pt rhythm.
    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 6
        static let m: CGFloat = 8
        static let ml: CGFloat = 10
        static let l: CGFloat = 12
        static let lx: CGFloat = 14
        static let xl: CGFloat = 16
        static let xxl: CGFloat = 20
        static let section: CGFloat = 22
        static let block: CGFloat = 24
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let spinner: CGFloat = 1.5
        static let underline: CGFloat = 1.5
        static let progress: CGFloat = 2
    }

    // MARK: - Component sizes

    enum Size {
        static let buttonHeight: CGFloat = 32
        static let buttonHeightSmall: CGFloat = 26
        static let buttonHeightMini: CGFloat = 24
        static let buttonHeightSettings: CGFloat = 30
        static let buttonPaddingPrimary: CGFloat = 14
        static let buttonPaddingWide: CGFloat = 16
        static let buttonPaddingSecondary: CGFloat = 12
        static let buttonPaddingTertiary: CGFloat = 10
        static let buttonPaddingSmall: CGFloat = 10
        static let buttonPaddingMini: CGFloat = 8
        static let buttonIconGap: CGFloat = 7
        /// "‹ Geçmiş": 4 pt before the chevron, 3 pt between chevron and label.
        static let backButtonLeading: CGFloat = 4
        static let backButtonGap: CGFloat = 3
        /// Gap between the header's icon buttons.
        static let headerIconGap: CGFloat = 2
        static let iconButton: CGFloat = 28

        static let segmentHeight: CGFloat = 26
        static let segmentHeightSmall: CGFloat = 24
        static let segmentInset: CGFloat = 2

        static let toggleWidth: CGFloat = 32
        static let toggleHeight: CGFloat = 20
        static let toggleKnob: CGFloat = 16
        static let toggleInset: CGFloat = 2

        static let badgeHeight: CGFloat = 22
        static let badgeDot: CGFloat = 6
        static let tagHeight: CGFloat = 20
        static let tagPadding: CGFloat = 7
        static let keycapPaddingH: CGFloat = 5
        static let keycapPaddingV: CGFloat = 2
        /// Spinner arc length (fraction of a turn) and its resting angle with Reduce Motion.
        static let spinnerArc: CGFloat = 0.25
        static let spinnerRestAngle: Double = -45
        /// Waveform envelope (design/qullaq-parts.js): bars are taller toward the middle.
        static let waveEnvelopeBase: CGFloat = 0.3
        static let waveEnvelopeDepth: CGFloat = 0.7
        static let waveEnvelopeCurve: CGFloat = 0.6
        /// Skeleton shine half-width as a fraction of the bar.
        static let shimmerWidth: CGFloat = 0.2
        static let tagColumn: CGFloat = 70
        static let statusTagHeight: CGFloat = 18
        static let legendDot: CGFloat = 6
        static let pixelBullet: CGFloat = 4

        static let avatar: CGFloat = 22
        static let avatarOverlap: CGFloat = -6
        static let avatarRing: CGFloat = 2
        static let avatarSmall: CGFloat = 16
        static let monogram: CGFloat = 28
        static let iconTile: CGFloat = 30

        static let settingsRow: CGFloat = 44
        static let fieldHeight: CGFloat = 32
        static let stepRow: CGFloat = 54
        static let stepIcon: CGFloat = 20
        static let pendingRing: CGFloat = 14
        static let liveWaveCard: CGFloat = 64
        static let liveBottomBar: CGFloat = 60
        static let transcriptNameColumn: CGFloat = 84
        static let transcriptFade: CGFloat = 56
        static let caretWidth: CGFloat = 2
        static let caretHeight: CGFloat = 13
        static let skeletonBar: CGFloat = 10
        static let skeletonTagWidth: CGFloat = 52
        static let skeletonTagHeight: CGFloat = 18
        static let skeletonRow: CGFloat = 28
        static let pulseDot: CGFloat = 8
        static let pulseRingScale: CGFloat = 2.6
        static let historyTimeColumn: CGFloat = 38
        static let headerColumn: CGFloat = 150

        static let logoNotch: CGFloat = 18
        /// Closed notch status circle ("Bitti", "Hata"), its glyph, and the gap after it.
        static let statusMark: CGFloat = 16
        static let statusMarkGlyph: CGFloat = 9
        static let statusMarkGap: CGFloat = 7
        static let logoWelcome: CGFloat = 36
        static let logoWelcomeTile: CGFloat = 44
        static let logoEmpty: CGFloat = 72
        static let logoEmptyTile: CGFloat = 120

        static let iconSmall: CGFloat = 11
        static let iconCompact: CGFloat = 12
        static let icon: CGFloat = 13
        static let iconMedium: CGFloat = 14
        static let iconLarge: CGFloat = 15

        static let spinnerSmall: CGFloat = 11
        static let spinner: CGFloat = 12
        static let spinnerLarge: CGFloat = 16

        /// Mini waveform in the closed notch: 7 bars.
        static let miniWaveBars = 7
        static let miniWaveHeight: CGFloat = 12
        static let miniWaveBarWidth: CGFloat = 2
        static let miniWaveGap: CGFloat = 2
        /// Two-lane live waveform: 74 bars.
        static let liveWaveBars = 74
        static let liveWaveHeight: CGFloat = 44
        static let liveWaveBarWidth: CGFloat = 3
        static let liveWaveGap: CGFloat = 3
        static let liveWaveLaneGap: CGFloat = 1
        static let waveMinBar: CGFloat = 2
        /// The live waveform's silent baseline.
        static let liveWaveBaseline: CGFloat = 1.5
        static let waveFloor: CGFloat = 0.18
        static let waveRestScale: CGFloat = 0.22
        static let waveRestOpacity: CGFloat = 0.35
        /// Speech sits around 0.4–0.7 on the meter; this gain lets it fill the lane like the spec.
        static let waveGain: CGFloat = 1.6
    }

    // MARK: - Panel and notch geometry

    enum Panel {
        /// Top row of an open panel: aligned with the hardware notch.
        static let notchRow: CGFloat = 32
        static let maxHeight: CGFloat = 740
        static let width: CGFloat = 520
        static let contentInset: CGFloat = 20
        static let headerLeading: CGFloat = 16
        static let headerTrailing: CGFloat = 8
        /// Leading inset when the header starts with a back button.
        static let headerLeadingBack: CGFloat = 8
        /// Content below the header row: 8 pt gap; the welcome card sits 4 pt below it.
        static let contentTop: CGFloat = 8
        static let welcomeContentTop: CGFloat = 4
        static let contentBottom: CGFloat = 12
        static let closedContentInset: CGFloat = 14

        /// Extra width per side of the closed notch for each closed state.
        enum Wing {
            static let idle: CGFloat = 0
            static let detected: CGFloat = 30
            static let recording: CGFloat = 80
            static let processing: CGFloat = 60
            static let done: CGFloat = 80
            /// Not in the spec: an error mark + "Hata" needs the same room as "Bitti".
            static let failed: CGFloat = 80
        }
        /// Inset of the detected state's lone logo from the shape's edge.
        static let detectedContentInset: CGFloat = 7

        /// Open sizes.
        static let welcome = CGSize(width: 440, height: 252)
        /// Not in the spec: the auto-record countdown card (temporary, redone with the welcome card).
        static let autoStart = CGSize(width: 440, height: 176)
        /// Not in the spec (its idle click opens history): home (previous design, five setup rows) and setup.
        static let home = CGSize(width: 520, height: 470)
        static let setup = CGSize(width: 520, height: 410)
        static let live = CGSize(width: 520, height: 620)
        static let processing = CGSize(width: 520, height: 500)
        static let detail = CGSize(width: 520, height: 740)
        static let history = CGSize(width: 520, height: 560)
        static let historyEmpty = CGSize(width: 520, height: 420)
        static let settings = CGSize(width: 520, height: 740)

        /// Menu bar mode: the panel hangs below the status item, inset from the right.
        static let menuBarTop: CGFloat = 8
        static let menuBarTrailing: CGFloat = 14
        static let menuBarEnterScale: CGFloat = 0.94
        static let menuBarEnterOffset: CGFloat = -6
        static let menuBarIconHeight: CGFloat = 24
        static let menuBarIconPadding: CGFloat = 6

        static let shadowRadius: CGFloat = 35
        static let shadowY: CGFloat = 28
        /// Closed-notch glow, CSS `0 6px 24px -4px`: the body shrunk by 4 pt, dropped 6 pt and
        /// blurred (CSS blur 24 px = Gaussian σ 12 = SwiftUI `.blur(radius: 12)`).
        static let closedShadowRadius: CGFloat = 12
        static let closedShadowY: CGFloat = 6
        static let closedShadowSpread: CGFloat = -4
    }

    // MARK: - Motion (no linear easing except the welcome countdown)

    enum Motion {
        /// Notch → panel morph: width, height and corner radius in one spring.
        static let morph = Animation.spring(response: 0.42, dampingFraction: 0.78)
        static let contentDelay: Double = 0.08
        static let contentBlur: CGFloat = 8
        static let contentScale: CGFloat = 0.97
        static let contentOffset: CGFloat = -4
        /// Closing: content fades first, then the shape folds.
        static let contentOut = Animation.easeOut(duration: 0.12)
        static let contentOutDuration: Double = 0.12
        /// Content materializing in the notch or panel (CSS qIn: .4s, ease .2,.8,.2,1).
        static let materialize = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.4)
        /// Closed-notch content waits for the wings to start opening.
        static let closedContentDelay: Double = 0.12

        /// Screen swap inside the open panel.
        static let screen = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.32)
        static let screenOutBlur: CGFloat = 6

        /// Rolling digits.
        static let digits = Animation.spring(response: 0.35, dampingFraction: 0.8)

        /// A transcript line arriving from below.
        static let line = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)
        static let lineOffset: CGFloat = 6
        static let lineBlur: CGFloat = 4

        static let hover = Animation.easeOut(duration: 0.15)
        static let pressScale: CGFloat = 0.97
        static let pressScaleIcon: CGFloat = 0.9
        static let pressScaleRow: CGFloat = 0.99
        static let pressScaleSmall: CGFloat = 0.96
        static let pressBrightness: Double = -0.12
        static let hoverBrightness: Double = 0.10
        static let disabledOpacity: Double = 0.45
        static let press = Animation.easeOut(duration: 0.1)
        static let release = Animation.spring(response: 0.3, dampingFraction: 0.6)

        /// Segmented thumb and toggle knob: a small overshoot.
        static let selection = Animation.spring(response: 0.4, dampingFraction: 0.68)
        static let toggleFill = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)
        static let fade = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)
        static let progress = Animation.spring(response: 0.6, dampingFraction: 0.8)

        static let pulsePeriod: Double = 1.6
        static let pulseMinScale: CGFloat = 0.7
        static let pulseMinOpacity: Double = 0.6
        static let ringStartScale: CGFloat = 0.8
        static let ringStartOpacity: Double = 0.7
        static let caretPeriod: Double = 1.0
        static let spinnerPeriod: Double = 0.8
        static let shimmerPeriod: Double = 1.6
        static let shimmerStagger: Double = 0.1
        /// Welcome countdown, the one constant-speed element.
        static let welcomeCountdown: Double = 8
        /// Closed "done" state before going idle.
        static let doneHold: Double = 2.6
        /// Waveform level smoothing per frame (0…1, higher = snappier).
        static let waveSmoothing: Double = 0.35

        /// While recording, the open live panel folds back into the closed notch this long after
        /// it opened without the cursor on it, and this long after the cursor leaves it.
        static let liveCollapseAfterOpen: Double = 3
        static let liveCollapseAfterExit: Double = 1
        /// Hovering the closed notch opens it after this long; longer while recording, so
        /// passing over the notch on the way to the menu bar doesn't open the live panel.
        static let hoverOpenDelay: Double = 0.7
        static let hoverOpenDelayRecording: Double = 1.2
        /// Live waveform: frame interval (60 fps), level smoothing time constants (fast attack,
        /// slow release), how much time one bar holds, the gain on the dB-scaled level (-50…0
        /// dBFS → 0…1, `AudioLevel.normalized`) and the left-edge fade width in bars.
        static let waveFrame: Double = 1.0 / 60
        static let waveAttack: Double = 0.03
        static let waveRelease: Double = 0.2
        static let waveColumn: Double = 0.05
        static let waveLiveGain: Double = 1.35
        static let waveFadeBars: Double = 10

        /// Live transcript typewriter: natural pace in characters per second, the fastest it may
        /// go, the share of a segment's own audio length it may take to finish (so it is done
        /// before the next segment usually arrives), and how many segments may wait before the
        /// oldest ones appear at once.
        static let typeNatural: Double = 36
        static let typeMax: Double = 420
        static let typeBudgetShare: Double = 0.7
        static let typeMaxQueued = 3
        /// Frame interval of the typewriter clock (60 Hz).
        static let typeFrame: Double = 1.0 / 60

        /// "Bitir" asks once: a second click within this window ends the recording.
        static let finishConfirmWindow: Double = 3
        /// Clicks this soon after arming don't count: an accidental double click (0.29 s and
        /// 0.59 s apart in the 2026-12-07 tests) must not end the recording.
        static let finishConfirmMinGap: Double = 1

        /// Reduce Motion: everything becomes a short crossfade.
        static let reduced = Animation.easeOut(duration: 0.2)
    }
}

// MARK: - Helpers

extension Color {
    init(qHex value: UInt32) {
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }

    /// OKLCH → sRGB (CSS Color 4 math), clamped to the sRGB gamut.
    static func oklch(_ lightness: Double, _ chroma: Double, _ hueDegrees: Double) -> Color {
        let rgb = OKLCH.srgb(lightness: lightness, chroma: chroma, hue: hueDegrees)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

extension NSColor {
    convenience init(qHex value: UInt32) {
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum OKLCH {
    static func srgb(lightness l: Double, chroma c: Double, hue h: Double) -> (r: Double, g: Double, b: Double) {
        let radians = h * .pi / 180
        let a = c * cos(radians)
        let b = c * sin(radians)

        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let L = l_ * l_ * l_, M = m_ * m_ * m_, S = s_ * s_ * s_

        let r = 4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S
        let g = -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S
        let bl = -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S

        func gamma(_ x: Double) -> Double {
            let v = x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
            return min(max(v, 0), 1)
        }
        return (gamma(r), gamma(g), gamma(bl))
    }
}

extension View {
    /// Applies a `QTokens.TextStyle` (font, tracking, line spacing).
    func qText(_ style: QTokens.TextStyle) -> some View {
        font(style.font)
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
    }
}
