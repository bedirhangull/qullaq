//
//  DesignKit.swift
//  Qullaq
//
//  DEBUG only: a brand-kit page showing every token and component, like design/Qullaq.dc.html's
//  "Marka kiti". Open it with `open "qullaq://debug/kit"`; write it to PNGs with
//  `open "qullaq://debug/kit-snapshot?dir=/path"` (no screen-recording permission needed).
//

#if DEBUG
import AppKit
import SwiftUI

// MARK: - Window

@MainActor
final class DesignKitWindow {
    static let shared = DesignKitWindow()
    private var window: NSWindow?
    private let demo = DesignKitDemo()

    func show() {
        if window == nil {
            let hosting = NSHostingView(rootView: DesignKitView(demo: demo))
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: DesignKitView.pageSize),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Qullaq · Tasarım kiti (DEBUG)"
            window.contentView = hosting
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.center()
            self.window = window
        }
        demo.start()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Renders each kit section to `<dir>/kit-<n>-<name>.png` at 2×.
    func snapshot(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let still = DesignKitDemo(seeded: true)
        for (index, section) in DesignKitView.Section.allCases.enumerated() {
            let renderer = ImageRenderer(content: DesignKitView.page(for: section, demo: still).environment(\.colorScheme, .dark))
            renderer.scale = 2
            renderer.isOpaque = true
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
            let url = directory.appendingPathComponent(String(format: "kit-%d-%@.png", index + 1, section.rawValue))
            try? png.write(to: url)
        }
        let icon = QLogoGrid.image(size: 72)
        if let tiff = icon.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: directory.appendingPathComponent("kit-logo-nsimage-72.png"))
        }
    }
}

/// Fake audio levels so the waveforms move in the kit.
@MainActor
final class DesignKitDemo: ObservableObject {
    let me = QLevelHistory(count: QTokens.Size.liveWaveBars)
    let them = QLevelHistory(count: QTokens.Size.liveWaveBars)
    let mini = QLevelHistory(count: QTokens.Size.miniWaveBars)
    @Published var seconds = 768
    private var timer: Timer?
    private var tick = 0

    init(seeded: Bool = false) {
        if seeded {
            for _ in 0..<QTokens.Size.liveWaveBars { step() }
        }
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 16, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
    }

    private func step() {
        tick += 1
        let t = Double(tick)
        me.push(Float(0.55 + 0.4 * sin(t * 0.31) * sin(t * 0.07)))
        them.push(Float(0.45 + 0.45 * sin(t * 0.23 + 1.3) * cos(t * 0.05)))
        mini.push(Float(0.5 + 0.45 * sin(t * 0.4)))
        if tick % 16 == 0 { seconds += 1 }
    }
}

// MARK: - Page

struct DesignKitView: View {
    enum Section: String, CaseIterable {
        case brand, color, type, controls, data, activity
    }

    static let pageSize = CGSize(width: 1100, height: 860)
    static let sectionWidth: CGFloat = 1040

    @ObservedObject var demo: DesignKitDemo
    @State private var section: Section = .brand

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            HStack(spacing: QTokens.Space.l) {
                QPixelLogo(size: QTokens.Size.logoNotch)
                Text("Qullaq · Tasarım kiti").qText(QTokens.Typography.headline).foregroundStyle(QTokens.Text.primary)
                Spacer()
                QSegmented(
                    options: Section.allCases.map { .init(value: $0, label: $0.title) },
                    selection: $section,
                    accessibilityLabel: "Bölüm"
                )
                .frame(width: 520)
            }
            ScrollView { Self.page(for: section, demo: demo) }
        }
        .padding(QTokens.Space.xxl)
        .frame(width: Self.pageSize.width, height: Self.pageSize.height, alignment: .topLeading)
        .background(QTokens.Palette.surface)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    static func page(for section: Section, demo: DesignKitDemo) -> some View {
        Group {
            switch section {
            case .brand: BrandSection()
            case .color: ColorSection()
            case .type: TypeSection()
            case .controls: ControlsSection()
            case .data: DataSection()
            case .activity: ActivitySection(demo: demo)
            }
        }
        .frame(width: sectionWidth, alignment: .topLeading)
        .padding(QTokens.Space.xxl)
        .background(QTokens.Palette.surface)
    }
}

private extension DesignKitView.Section {
    var title: String {
        switch self {
        case .brand: return "Marka"
        case .color: return "Renk"
        case .type: return "Tipografi"
        case .controls: return "Kontroller"
        case .data: return "Veri"
        case .activity: return "Hareket"
        }
    }
}

// MARK: - Sections

private struct KitBlock<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.l) {
            QSectionLabel(text: title)
            content
        }
        .padding(QTokens.Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: QTokens.Radius.xl, style: .continuous))
    }
}

private struct BrandSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            KitBlock(title: "Logo · koyu zemin · statik · 9×9 grid") {
                HStack(alignment: .bottom, spacing: 40) {
                    labeled("18 pt · notch, menü çubuğu") { QPixelLogo(size: QTokens.Size.logoNotch) }
                    labeled("36 pt · karşılama") { QPixelLogo(size: QTokens.Size.logoWelcome) }
                    labeled("72 pt · boş durum") { QPixelLogo(size: QTokens.Size.logoEmpty) }
                    labeled("App ikonu · #0A0A0F squircle") {
                        Image(nsImage: AppIconRenderer.image(side: 128))
                            .interpolation(.none)
                            .frame(width: 128, height: 128)
                    }
                    labeled("Menü çubuğu · NSImage, template değil") {
                        Image(nsImage: QLogoGrid.image(size: QTokens.Size.logoNotch))
                            .interpolation(.none)
                    }
                }
            }
            KitBlock(title: "Gradient · yalnızca ana buton ve “dinliyor”") {
                HStack(spacing: QTokens.Space.l) {
                    RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                        .fill(QTokens.Gradient.primary)
                        .frame(width: 180, height: 64)
                    Capsule().fill(QTokens.Gradient.progress).frame(width: 240, height: QTokens.Stroke.progress)
                }
            }
            KitBlock(title: "Panel ışığı · alttan mor parıltı, yanlarda %5, altta primaryLight %24") {
                PanelLightSample().frame(width: 520, height: 160)
            }
        }
    }

    private func labeled<C: View>(_ text: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: QTokens.Space.m) {
            content()
            Text(text).qText(QTokens.Typography.caption).foregroundStyle(QTokens.Text.meta)
        }
    }
}

/// A preview of the open-panel lighting (the real panel shell comes in stage 2).
private struct PanelLightSample: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: QTokens.Radius.xl, bottomTrailingRadius: QTokens.Radius.xl, style: .continuous)
        shape.fill(QTokens.Palette.panel)
            .overlay(QPanelGlow().clipShape(shape))
            .overlay(alignment: .bottom) {
                Rectangle().fill(QTokens.Gradient.panelBottomLine).frame(height: QTokens.Stroke.hairline)
                    .padding(.horizontal, QTokens.Radius.xl)
            }
            .overlay(alignment: .leading) { Rectangle().fill(QTokens.Gradient.panelSideLine).frame(width: QTokens.Stroke.hairline) }
            .overlay(alignment: .trailing) { Rectangle().fill(QTokens.Gradient.panelSideLine).frame(width: QTokens.Stroke.hairline) }
    }
}

private struct ColorSection: View {
    private let swatches: [(String, String, Color)] = [
        ("Qullaq Mor · primary", "#9418ED", QTokens.Palette.primary),
        ("Açık · primaryLight", "#B35BFF", QTokens.Palette.primaryLight),
        ("Koyu · primaryDeep", "#5F0E9E", QTokens.Palette.primaryDeep),
        ("Panel · panelTint", "#140A1F", QTokens.Palette.panelTint),
        ("Yüzey · surface", "#0A0A0F", QTokens.Palette.surface),
        ("Ben · speakerMe", "#C7A4FF", QTokens.Palette.speakerMe),
        ("Karşı taraf · speakerThem", "#EE7BE0", QTokens.Palette.speakerThem),
        ("Başarı · success", "#3ED598", QTokens.Palette.success),
        ("Hata · error", "#FF5A6E", QTokens.Palette.error),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            KitBlock(title: "Palet") {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(180), spacing: QTokens.Space.l), count: 5), alignment: .leading, spacing: QTokens.Space.l) {
                    ForEach(swatches, id: \.1) { name, hex, color in
                        VStack(alignment: .leading, spacing: QTokens.Space.s) {
                            RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous)
                                .fill(color)
                                .frame(height: 56)
                                .overlay(RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous).strokeBorder(QTokens.Fill.hairline))
                            Text(name).qText(QTokens.Typography.calloutMedium).foregroundStyle(QTokens.Text.primary)
                            Text(hex).qText(QTokens.Typography.mono).foregroundStyle(QTokens.Text.meta)
                        }
                    }
                }
            }
            KitBlock(title: "Metin opaklıkları") {
                VStack(alignment: .leading, spacing: QTokens.Space.s) {
                    textSample("text · %100", QTokens.Text.primary)
                    textSample("reading · %86 (özet)", QTokens.Text.reading)
                    textSample("rowLabel · %70 (ayar satırı)", QTokens.Text.rowLabel)
                    textSample("secondary · %62", QTokens.Text.secondary)
                    textSample("muted · %55 (pasif segment, üçüncül buton)", QTokens.Text.muted)
                    textSample("meta · %45 (meta satırı)", QTokens.Text.meta)
                    textSample("section · %42 (bölüm etiketi)", QTokens.Text.section)
                    textSample("tertiary · %40", QTokens.Text.tertiary)
                    textSample("timestamp · %36", QTokens.Text.timestamp)
                }
            }
            KitBlock(title: "Kategori etiketleri · oklch L .82 C .11, zemin %13") {
                HStack(spacing: QTokens.Space.m) {
                    ForEach(TaskCategory.allCases, id: \.self) { QCategoryTag(category: $0) }
                }
            }
        }
    }

    private func textSample(_ text: String, _ color: Color) -> some View {
        Text(text).qText(QTokens.Typography.body).foregroundStyle(color)
    }
}

private struct TypeSection: View {
    var body: some View {
        KitBlock(title: "Tipografi · SF Pro, sayaçlar SF Mono") {
            VStack(alignment: .leading, spacing: QTokens.Space.l) {
                row("17 · Semibold · −0.015em") { Text("Sprint planlama").qText(QTokens.Typography.title) }
                row("15 · Semibold") { Text("Henüz toplantı yok").qText(QTokens.Typography.headline) }
                row("13 · Regular") { Text("Dinlemeye başlayabilirim.").qText(QTokens.Typography.body) }
                row("12 · Medium") { Text("Ortam kaydı · yalnızca mikrofon").qText(QTokens.Typography.calloutMedium) }
                row("11 · Semibold · +0.02em") { QSectionLabel(text: "Linear bağlamı", trailing: "3 eşleşme") }
                row("SF Mono 28 · tabular") { QTimerText(seconds: 768) }
                row("SF Mono 12") { QTimerText(seconds: 768, style: QTokens.Typography.timerSmall) }
                row("SF Mono 11") { Text("ENG-412 · 00:19").qText(QTokens.Typography.mono).foregroundStyle(QTokens.Text.meta) }
            }
            .foregroundStyle(QTokens.Text.primary)
        }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: QTokens.Space.xl) {
            Text(label).qText(QTokens.Typography.mono).foregroundStyle(QTokens.Text.tertiary).frame(width: 220, alignment: .leading)
            content()
        }
    }
}

private struct ControlsSection: View {
    @State private var tab = "ozet"
    @State private var raw = false
    @State private var echo = EchoCancellationMode.auto
    @State private var on = true
    @State private var off = false

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            KitBlock(title: "Butonlar · Hover: zemin açılır · Press: ölçek .97 (ikon .9)") {
                HStack(spacing: QTokens.Space.m) {
                    Button {} label: { QIcon.mic.image(size: QTokens.Size.iconMedium); Text("Dinle") }.buttonStyle(.qPrimary)
                    Button {} label: { QIcon.waveform.image(size: QTokens.Size.iconMedium); Text("Ortamı dinle") }.buttonStyle(.qSecondary)
                    Button("Şimdi değil") {}.buttonStyle(.qTertiary)
                    Button {} label: { QIcon.stop.image(); Text("Bitir") }
                        .buttonStyle(QPrimaryButtonStyle(horizontalPadding: QTokens.Size.buttonPaddingWide))
                    Button {} label: { QIcon.plus.image(size: QTokens.Size.iconCompact); Text("Linear’a ekle") }.buttonStyle(.qSecondarySmall)
                    Button {} label: { QIcon.retry.image(size: QTokens.Size.iconSmall); Text("Tekrar dene") }.buttonStyle(.qDanger)
                    Button("Değiştir") {}.buttonStyle(.qLink)
                    Button {} label: { QIcon.sliders.image(size: QTokens.Size.iconLarge) }.buttonStyle(.qIcon)
                    Button {} label: { QIcon.chevronUp.image(size: QTokens.Size.iconLarge) }.buttonStyle(.qIcon)
                }
            }
            KitBlock(title: "Segmented · gösterge kayarak hareket eder") {
                VStack(alignment: .leading, spacing: QTokens.Space.l) {
                    QSegmented(options: [.init(value: "ozet", label: "Özet"), .init(value: "tasklar", label: "Tasklar", count: "6"),
                                         .init(value: "transkript", label: "Transkript")],
                               selection: $tab, accessibilityLabel: "Sekme")
                        .frame(width: 480)
                    QSegmented(options: [.init(value: true, label: "Ham"), .init(value: false, label: "Düzeltilmiş")],
                               selection: $raw, height: QTokens.Size.segmentHeightSmall, accessibilityLabel: "Transkript")
                        .frame(width: 200)
                    QSegmented(options: EchoCancellationMode.allCases.map { .init(value: $0, label: $0.label) },
                               selection: $echo, height: QTokens.Size.segmentHeightSmall, accessibilityLabel: "Yankı engelleme")
                        .frame(width: 216)
                }
            }
            KitBlock(title: "Toggle · rozet · etiket · keycap") {
                HStack(spacing: QTokens.Space.xl) {
                    QToggle(isOn: $on, label: "Otomatik gönder")
                    QToggle(isOn: $off, label: "Toplantıları otomatik algıla")
                    QStatusBadge(kind: .connected)
                    QStatusBadge(kind: .error)
                    QStatusBadge(kind: .disconnected)
                    QStatusTag(text: "In Progress")
                    QStatusTag(text: "Eşleşme yok", foreground: QTokens.Text.quiet, background: QTokens.Fill.neutralBadge)
                    QKeycap(text: "⌘K").foregroundStyle(QTokens.Text.tertiary)
                }
            }
        }
    }
}

private struct DataSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            KitBlock(title: "Kart · %3.5 zemin, 1 px kenar, üstte .06 highlight") {
                HStack(alignment: .top, spacing: QTokens.Space.l) {
                    QCard {
                        HStack(spacing: QTokens.Space.l) {
                            QIcon.calendar.image(size: QTokens.Size.iconLarge)
                                .foregroundStyle(QTokens.Palette.speakerMe)
                                .frame(width: QTokens.Size.iconTile, height: QTokens.Size.iconTile)
                                .background(RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous).fill(QTokens.Fill.primaryTint))
                            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                                Text("Sprint planlama").qText(QTokens.Typography.bodyStrong).foregroundStyle(QTokens.Text.primary)
                                Text("14:00–14:45 · Google Meet").qText(QTokens.Typography.caption).foregroundStyle(QTokens.Text.meta)
                            }
                            Spacer()
                            QAvatarStack(names: ["Sara", "Bedirhan"])
                            Text("Sara, Bedirhan").qText(QTokens.Typography.callout).foregroundStyle(QTokens.Text.secondary)
                        }
                    }
                    .frame(width: 400)
                    QCard {
                        VStack(alignment: .leading, spacing: QTokens.Space.s) {
                            HStack(spacing: QTokens.Space.m) {
                                Text("ENG-412").qText(QTokens.Typography.monoMedium).foregroundStyle(QTokens.Text.meta)
                                QStatusTag(text: "In Progress")
                            }
                            Text("Ödeme: 3DS doğrulaması iOS Safari’de düşüyor").qText(QTokens.Typography.bodyStrong).foregroundStyle(QTokens.Text.primary)
                            Text("Sara hatayı yalnızca Safari’de üretebildi; bu hafta kapatılacak.")
                                .qText(QTokens.Typography.callout).foregroundStyle(QTokens.Text.note)
                        }
                    }
                    .frame(width: 400)
                }
            }
            KitBlock(title: "Avatar · madde işareti · kategori satırı") {
                HStack(spacing: QTokens.Space.xl) {
                    QAvatar(name: "Sara", tone: .them)
                    QAvatar(name: "Bedirhan", tone: .me)
                    QAvatar(name: "Ben", tone: .mine, size: QTokens.Size.avatarSmall)
                    QAvatar(name: "Sara", size: QTokens.Size.avatarSmall)
                    HStack(alignment: .firstTextBaseline, spacing: QTokens.Space.ml) {
                        QPixelBullet()
                        Text("Retro Cuma 16:00’da.").qText(QTokens.Typography.body).foregroundStyle(QTokens.Text.reading)
                    }
                    HStack(spacing: QTokens.Space.l) {
                        QCategoryTag(category: .bug).frame(width: QTokens.Size.tagColumn, alignment: .leading)
                        Text("iOS Safari’de 3DS ödeme hatası").qText(QTokens.Typography.body).foregroundStyle(QTokens.Text.primary)
                    }
                }
            }
            KitBlock(title: "İskelet · parıltılı") {
                VStack(alignment: .leading, spacing: QTokens.Space.ml - 1) {
                    QSkeletonBar()
                    QSkeletonBar(delay: QTokens.Motion.shimmerStagger).frame(width: 440)
                    QSkeletonBar(delay: 2 * QTokens.Motion.shimmerStagger).frame(width: 290)
                }
                .frame(width: 480)
            }
        }
    }
}

private struct ActivitySection: View {
    @ObservedObject var demo: DesignKitDemo

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            KitBlock(title: "Spinner · nabız noktası · imleç") {
                HStack(spacing: 32) {
                    QSpinner(size: QTokens.Size.spinnerSmall)
                    QSpinner()
                    QSpinner(size: QTokens.Size.spinnerLarge)
                    QPulseDot()
                    QPulseDot(pulsesCore: false)
                    HStack(spacing: QTokens.Space.xs) {
                        Text("yazılıyor").qText(QTokens.Typography.transcript).foregroundStyle(QTokens.Text.secondary)
                        QCaret()
                    }
                }
            }
            KitBlock(title: "Dalga formu · gerçek seviyeden, yumuşatılmış") {
                VStack(alignment: .leading, spacing: QTokens.Space.l) {
                    HStack(spacing: QTokens.Space.xl) {
                        QMiniWaveform(level: demo.mini)
                        QMiniWaveform(level: demo.mini, active: false)
                        QTimerText(seconds: demo.seconds, style: QTokens.Typography.timerSmall)
                    }
                    QDualWaveform(me: demo.me, them: demo.them)
                        .frame(width: 480, height: QTokens.Size.liveWaveCard)
                        .background(QCardBackground())
                }
            }
            KitBlock(title: "İlerleme · geri sayım (tek lineer hareket)") {
                VStack(alignment: .leading, spacing: QTokens.Space.l) {
                    QProgressLine(fraction: 0.47).frame(width: 480)
                    QCountdownLine(start: Date(), end: Date().addingTimeInterval(QTokens.Motion.welcomeCountdown)).frame(width: 400)
                }
            }
        }
    }
}

// MARK: - App icon

/// The app icon: #9418ED pixels on a #0A0A0F squircle. Same grid as everywhere.
enum AppIconRenderer {
    static func image(side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
            AppIconDrawing.draw(in: rect)
            return true
        }
    }
}
#endif
