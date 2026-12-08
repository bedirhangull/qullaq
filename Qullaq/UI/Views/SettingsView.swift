//
//  SettingsView.swift
//  Qullaq
//
//  Connections from the sketch: Claude login, Linear OAuth, calendar sync, plus Whisper.
//  Laid out like a System Settings grouped form: a quiet heading with a status dot, then one
//  surface of rows separated by hairlines (label left, control right).
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var claude = AppEnvironment.shared.claude
    @ObservedObject private var linear = AppEnvironment.shared.linear
    @ObservedObject private var notion = AppEnvironment.shared.notion
    @ObservedObject private var calendar = AppEnvironment.shared.calendar
    @ObservedObject private var whisper = AppEnvironment.shared.whisper
    @ObservedObject private var screens = ScreenSelector.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var apiKey = ""
    @State private var linearKey = ""
    @State private var linearSecret = ""
    @State private var showLinearAdvanced = false
    @State private var notionToken = ""
    @State private var notionDatabase = ""
    @State private var notionDatabaseInvalid = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                claudeSection
                linearSection
                notionSection
                calendarSection
                whisperSection
                generalSection
                #if DEBUG
                advancedSection
                #endif
                footer
            }
            .padding(.bottom, 10)
        }
        .task { await claude.refreshStatus() }
    }

    // MARK: Claude

    private var claudeSection: some View {
        SettingsSection(title: "Claude", status: claudeStatusText, tone: claudeTone) {
            SettingsRow(title: "Bağlantı") {
                Picker("Bağlantı", selection: $settings.claudeMode) {
                    ForEach(ClaudeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
                .onChange(of: settings.claudeMode) { _, _ in
                    Task { await claude.refreshStatus() }
                }
            }

            switch settings.claudeMode {
            case .claudeCode:
                SettingsRow(
                    title: "Claude Code oturumu",
                    hint: "Bilgisayarındaki Claude Code oturumunu kullanır (Pro/Max). Ek anahtar gerekmez."
                ) {
                    HStack(spacing: 6) {
                        IconButton(systemName: "arrow.clockwise", help: "Tekrar kontrol et") {
                            Task { await claude.refreshStatus() }
                        }
                        // Already signed in: the status line shows the account; no button needed.
                        if !isClaudeReady {
                            Button("Giriş yap") { claude.openLoginInTerminal() }
                                .buttonStyle(SecondaryButtonStyle(compact: true))
                        }
                    }
                }
            case .apiKey:
                VStack(alignment: .leading, spacing: 8) {
                    Text("Anthropic API anahtarı Keychain'de saklanır. Yoksa `ant auth login` oturumu denenir.")
                        .settingsHint()
                    HStack(spacing: 8) {
                        SecureField("sk-ant-…", text: $apiKey)
                            .settingsField()
                        Button("Kaydet") {
                            claude.setAPIKey(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                            apiKey = ""
                            Task { await claude.refreshStatus() }
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .disabled(apiKey.isEmpty)
                    }
                }
                .settingsRowPadding()
            }

            SettingsRow(title: "Model") {
                TextField(AppSettings.defaultClaudeModel, text: $settings.claudeModel)
                    .settingsField()
                    .frame(width: 180)
            }

            SettingsRow(title: "Düşünme düzeyi") {
                Picker("Düşünme düzeyi", selection: $settings.claudeEffort) {
                    ForEach(Self.effortOptions, id: \.value) { option in
                        Text(option.label).tag(option.value)
                    }
                }
                .settingsMenu()
            }
            SettingsRow(title: "Metin düzeltme modeli", hint: "Toplantı bitince yazım hatalarını düzeltir; orta düzeyde düşünür.") {
                TextField(AppSettings.defaultCleanupModel, text: $settings.cleanupModel)
                    .settingsField()
                    .frame(width: 180)
            }

            if case .failed(let message) = claude.status {
                InlineNotice(message: message)
            }
        }
    }

    private struct EffortOption {
        let value: String
        let label: String
    }

    private static let effortOptions = [
        EffortOption(value: "low", label: "Düşük"),
        EffortOption(value: "medium", label: "Orta"),
        EffortOption(value: "high", label: "Yüksek"),
        EffortOption(value: "xhigh", label: "Çok yüksek"),
    ]

    private var claudeTone: StatusTone {
        switch claude.status {
        case .ready: return .ok
        case .checking: return .busy
        case .unknown, .notLoggedIn, .missingAPIKey: return .idle
        case .cliMissing, .failed: return .warn
        }
    }

    private var isClaudeReady: Bool {
        if case .ready = claude.status { return true }
        return false
    }

    private var claudeStatusText: String {
        switch claude.status {
        case .unknown: return "—"
        case .checking: return "Kontrol ediliyor…"
        case .ready(let detail): return detail
        case .notLoggedIn: return "Giriş yapılmamış"
        case .cliMissing: return "claude CLI bulunamadı"
        case .missingAPIKey: return "Anahtar yok"
        case .failed: return "Hata"
        }
    }

    // MARK: Linear

    private var linearSection: some View {
        SettingsSection(title: "Linear", status: linearStatusText, tone: linearTone) {
            if case .connected(let viewer) = linear.authState {
                SettingsRow(
                    title: viewer.name,
                    hint: [viewer.email, viewer.organizationName].compactMap { $0 }.joined(separator: " · ")
                ) {
                    Button("Bağlantıyı kes") { linear.disconnect() }
                        .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
                }
                if !linear.teams.isEmpty {
                    SettingsRow(title: "Yeni görev takımı") {
                        Picker("Yeni görev takımı", selection: Binding(
                            get: { settings.linearDefaultTeamID ?? linear.teams.first?.id ?? "" },
                            set: { settings.linearDefaultTeamID = $0 }
                        )) {
                            ForEach(linear.teams) { team in
                                Text("\(team.key) · \(team.name)").tag(team.id)
                            }
                        }
                        .settingsMenu()
                    }
                }
                ToggleRow(
                    title: "Katılımcıların görevlerini de getir",
                    hint: "Toplantıdaki kişilere atanmış görevler de eşleştirilir.",
                    isOn: $settings.includeAttendeeIssues
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("linear.app/settings/api/applications'ta bir OAuth uygulaması oluştur. Yönlendirme adresi: http://localhost:53682/callback")
                        .settingsHint()
                        .textSelection(.enabled)
                    HStack(spacing: 8) {
                        TextField("OAuth Client ID", text: $settings.linearClientID)
                            .settingsField()
                        Button {
                            if !linearSecret.isEmpty {
                                Keychain.set(linearSecret, for: .linearClientSecret)
                                linearSecret = ""
                            }
                            Task { await linear.connectWithOAuth() }
                        } label: {
                            if linear.authState == .connecting {
                                Spinner(size: 10)
                            } else {
                                Text("OAuth ile bağlan")
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .disabled(settings.linearClientID.isEmpty || linear.authState == .connecting)
                    }

                    Button {
                        withAnimation(reduceMotion ? Q.hover : Q.enter) { showLinearAdvanced.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(showLinearAdvanced ? "Daha az" : "Client secret · kişisel API anahtarı")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .rotationEffect(.degrees(showLinearAdvanced ? 90 : 0))
                        }
                    }
                    .buttonStyle(PlainTextButtonStyle(tint: Q.accent))

                    if showLinearAdvanced {
                        VStack(alignment: .leading, spacing: 8) {
                            SecureField("Client secret (PKCE ile gerekmez)", text: $linearSecret)
                                .settingsField()
                            HStack(spacing: 8) {
                                SecureField("Kişisel API anahtarı (lin_api_…)", text: $linearKey)
                                    .settingsField()
                                Button("Bağla") {
                                    let key = linearKey.trimmingCharacters(in: .whitespacesAndNewlines)
                                    linearKey = ""
                                    Task { await linear.connectWithPersonalKey(key) }
                                }
                                .buttonStyle(SecondaryButtonStyle(compact: true))
                                .disabled(linearKey.isEmpty)
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .settingsRowPadding()
            }

            if case .failed(let message) = linear.authState {
                InlineNotice(message: message)
            }
        }
    }

    // MARK: Notion

    private var notionSection: some View {
        SettingsSection(title: "Notion", status: notionStatusText, tone: notionTone) {
            if let masked = notion.maskedToken {
                SettingsRow(title: "Integration token", hint: masked) {
                    Button("Kaldır") { notion.setToken(nil) }
                        .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("notion.so/profile/integrations'ta bir internal integration oluştur, database'i ••• › Connections'tan ona paylaş.")
                        .settingsHint()
                        .textSelection(.enabled)
                    HStack(spacing: 8) {
                        SecureField("Internal integration token", text: $notionToken)
                            .settingsField()
                        Button("Kaydet") {
                            notion.setToken(notionToken)
                            notionToken = ""
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .disabled(notionToken.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .settingsRowPadding()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField(settings.notionDatabaseID.isEmpty ? "Database bağlantısı ya da ID" : settings.notionDatabaseID, text: $notionDatabase)
                        .settingsField()
                        .onSubmit(saveNotionDatabase)
                    Button("Kaydet", action: saveNotionDatabase)
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .disabled(notionDatabase.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if notionDatabaseInvalid {
                    Text("Bu bir Notion database bağlantısı ya da ID'si değil.").settingsHint()
                }
            }
            .settingsRowPadding()

            ToggleRow(
                title: "Görevleri otomatik gönder",
                hint: "Analiz bitince görevler database'e eklenir. Kapalıyken toplantı sayfasından elle gönderilir.",
                isOn: $settings.notionAutoSend
            )

            if notion.isConfigured {
                SettingsRow(title: "Bağlantı", hint: "Database'i okur; hiçbir şey yazmaz.") {
                    Button {
                        Task { await notion.checkConnection() }
                    } label: {
                        if notion.status == .checking { Spinner(size: 10) } else { Text("Kontrol et") }
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .disabled(notion.status == .checking)
                }
            }

            if case .failed(let message) = notion.status {
                InlineNotice(message: message)
            }
        }
    }

    private func saveNotionDatabase() {
        let input = notionDatabase
        notionDatabaseInvalid = !notion.setDatabase(input)
        if !notionDatabaseInvalid { notionDatabase = "" }
    }

    private var notionTone: StatusTone {
        switch notion.status {
        case .ready: return .ok
        case .checking: return .busy
        case .notConfigured: return .idle
        case .failed: return .warn
        }
    }

    private var notionStatusText: String {
        switch notion.status {
        case .notConfigured: return "Bağlı değil"
        case .checking: return "Kontrol ediliyor…"
        case .ready(let title, let missing):
            if title.isEmpty { return "Bağlı" }
            return missing > 0 ? "\(title) · \(missing) alan eklenecek" : title
        case .failed: return "Sorun var"
        }
    }

    private var linearTone: StatusTone {
        switch linear.authState {
        case .connected: return .ok
        case .connecting: return .busy
        case .disconnected: return .idle
        case .failed: return .warn
        }
    }

    private var linearStatusText: String {
        switch linear.authState {
        case .disconnected: return "Bağlı değil"
        case .connecting: return "Tarayıcıda onay bekleniyor…"
        case .connected(let viewer): return viewer.organizationName ?? "Bağlı"
        case .failed: return "Hata"
        }
    }

    // MARK: Calendar

    private var calendarSection: some View {
        SettingsSection(
            title: "Takvim",
            status: calendar.isAuthorized ? "Bağlı" : "İzin yok",
            tone: calendar.isAuthorized ? .ok : .idle
        ) {
            if calendar.isAuthorized {
                SettingsRow(
                    title: "Takvim hesapları",
                    hint: "macOS Takvim'e eklenmiş tüm hesaplar (Google, iCloud, Exchange) okunur."
                ) {
                    EmptyView()
                }
            } else {
                SettingsRow(
                    title: "Takvim izni",
                    hint: "Google takvimini Sistem Ayarları › İnternet Hesapları'ndan ekleyebilirsin."
                ) {
                    Button("İzin ver") { Task { await calendar.requestAccess() } }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                }
            }
            ToggleRow(title: "Toplantı başlayınca ya da mikrofon açılınca sor", isOn: $settings.autoPromptOnMeeting)
            ToggleRow(title: "Takvim toplantılarını otomatik kaydet", isOn: $settings.autoRecordCalendarMeetings)
        }
    }

    // MARK: Whisper

    private var whisperSection: some View {
        SettingsSection(title: "Whisper (yerel)", status: whisperStatusText, tone: whisperTone) {
            SettingsRow(title: "Model") {
                Picker("Model", selection: $settings.whisperModel) {
                    ForEach(WhisperModelManager.availableModels) { option in
                        Text("\(option.label) · \(option.sizeLabel)").tag(option.id)
                    }
                }
                .settingsMenu()
                .onChange(of: settings.whisperModel) { _, _ in whisper.refreshInstalledState() }
            }

            SettingsRow(title: "Dil", hint: "Tamamen İngilizce toplantılarda English seçin.") {
                Picker("Dil", selection: $settings.transcriptionLanguage) {
                    Text("Türkçe").tag("tr")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Model dosyası")
                        .font(Q.Font.body)
                        .foregroundStyle(Q.text)
                    Spacer(minLength: 8)
                    whisperActions
                }
                if case .downloading(let progress) = whisper.state {
                    DownloadBar(progress: progress)
                        .transition(.opacity)
                }
            }
            .settingsRowPadding()
            .animation(Q.enter, value: whisper.state)

            ToggleRow(title: "Açılışta modeli yükle", isOn: $settings.preloadWhisperOnLaunch)
            SettingsRow(
                title: "Yankı engelleme",
                hint: "Açık yalnızca Ortam modunda çalışır; Toplantı modunda kullanılamaz (sistem sesini susturur). Toplantıda karşı tarafın tekrarlarını qullaq kendisi ayıklar."
            ) {
                Picker("Yankı engelleme", selection: $settings.echoMode) {
                    ForEach(EchoCancellationMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
            }

            if case .failed(let message) = whisper.state {
                InlineNotice(message: message)
            }
        }
    }

    @ViewBuilder
    private var whisperActions: some View {
        switch whisper.state {
        case .notInstalled, .failed:
            Button("İndir ve hazırla") { whisper.prepareInBackground() }
                .buttonStyle(SecondaryButtonStyle(compact: true))
        case .installed:
            HStack(spacing: 10) {
                Button("Sil") { whisper.deleteModel() }
                    .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
                Button("Belleğe yükle") { whisper.prepareInBackground() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            }
        case .ready:
            Button("Sil") { whisper.deleteModel() }
                .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
        case .loading:
            Spinner(size: 12)
        case .downloading:
            EmptyView()
        }
    }

    private var whisperTone: StatusTone {
        switch whisper.state {
        case .ready, .installed: return .ok
        case .downloading, .loading: return .busy
        case .notInstalled: return .idle
        case .failed: return .warn
        }
    }

    private var whisperStatusText: String {
        switch whisper.state {
        case .notInstalled: return "İndirilmedi"
        case .downloading(let progress): return "İndiriliyor %\(Int(progress * 100))"
        case .installed: return "İndirildi"
        case .loading: return "Yükleniyor…"
        case .ready: return "Hazır"
        case .failed: return "Hata"
        }
    }

    // MARK: General

    private var generalSection: some View {
        SettingsSection(title: "Genel", status: nil, tone: .idle) {
            SettingsRow(title: "Adın", hint: "Transkriptte senin satırların bu adla görünür.") {
                TextField("Ben", text: $settings.myName)
                    .settingsField()
                    .frame(width: 160)
            }
            ToggleRow(title: "Üzerine gelince aç", isOn: $settings.openOnHover)
            if screens.availableScreens.count > 1 {
                SettingsRow(title: "Ekran") {
                    Picker("Ekran", selection: Binding(
                        get: { screens.selectionMode == .automatic ? -1 : Int(screens.selectedScreen?.displayID ?? 0) },
                        set: { value in
                            if value == -1 {
                                screens.selectAutomatic()
                            } else if let screen = screens.availableScreens.first(where: { Int($0.displayID ?? 0) == value }) {
                                screens.select(screen)
                            }
                            DispatchQueue.main.async { AppDelegate.shared?.rebuildNotchWindow() }
                        }
                    )) {
                        Text("Otomatik (dahili ekran)").tag(-1)
                        ForEach(screens.availableScreens, id: \.self) { screen in
                            Text(screen.localizedName).tag(Int(screen.displayID ?? 0))
                        }
                    }
                    .settingsMenu()
                }
            }
            SettingsRow(title: "Kayıt klasörü") {
                Button("Klasörü aç") {
                    NSWorkspace.shared.open(AppEnvironment.shared.store.directory)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
            }
        }
    }

    #if DEBUG
    // MARK: Advanced (DEBUG builds only)

    private var advancedSection: some View {
        SettingsSection(title: "Gelişmiş", status: "DEBUG", tone: .idle) {
            ToggleRow(
                title: "Linear kuru deneme",
                hint: "Açıkken “Linear'a gönder” hiçbir şey yazmaz: gönderilecek içeriği gösterir ve log'a yazar.",
                isOn: $settings.linearDryRun
            )
        }
    }
    #endif

    private var footer: some View {
        HStack {
            Text("qullaq v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                .font(Q.Font.caption)
                .foregroundStyle(Q.textTertiary)
            Spacer()
            Button("qullaq'tan çık") { NSApplication.shared.terminate(nil) }
                .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Building blocks

private enum StatusTone {
    case ok, idle, busy, warn

    var color: Color {
        switch self {
        case .ok: return Q.success
        case .idle, .busy: return Q.textTertiary
        case .warn: return Q.warning
        }
    }
}

/// A heading with an optional status, then one grouped surface whose rows are split by hairlines.
private struct SettingsSection<Content: View>: View {
    let title: String
    let status: String?
    let tone: StatusTone
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(title)
                    .font(Q.Font.captionStrong)
                    .foregroundStyle(Q.textSecondary)
                Spacer(minLength: 12)
                if let status {
                    HStack(spacing: 5) {
                        if tone == .busy {
                            Spinner(size: 8, color: Q.textTertiary)
                        } else {
                            Circle().fill(tone.color).frame(width: 6, height: 6)
                        }
                        Text(status)
                            .font(Q.Font.caption.monospacedDigit())
                            .foregroundStyle(Q.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .contentTransition(.opacity)
                    }
                    .animation(Q.enter, value: status)
                }
            }
            .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle()
                                .fill(Q.hairline)
                                .frame(height: 1)
                                .padding(.leading, 12)
                        }
                        row
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Q.radius, style: .continuous).fill(Q.surface))
        }
    }
}

/// Label (and optional hint) on the left, control on the right.
private struct SettingsRow<Trailing: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Q.Font.body)
                    .foregroundStyle(Q.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let hint, !hint.isEmpty {
                    Text(hint).settingsHint()
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .settingsRowPadding()
    }
}

private struct ToggleRow: View {
    let title: String
    var hint: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, hint: hint) {
            Toggle(title, isOn: $isOn)
                .settingsToggle()
        }
    }
}

/// An error message shown inside its section, under the rows.
private struct InlineNotice: View {
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(Q.warning)
            Text(message)
                .font(Q.Font.caption)
                .foregroundStyle(Q.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .settingsRowPadding()
        .transition(.opacity)
    }
}

/// Thin neutral progress bar with a tabular percentage.
private struct DownloadBar: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(Q.text)
                        .frame(width: proxy.size.width * CGFloat(min(1, max(0, progress))))
                        .animation(.easeOut(duration: 0.2), value: progress)
                }
            }
            .frame(height: 3)
            Text("%\(Int(progress * 100))")
                .font(Q.Font.numbers)
                .foregroundStyle(Q.textSecondary)
                .frame(width: 38, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("İndiriliyor")
        .accessibilityValue("%\(Int(progress * 100))")
    }
}

/// Text field look with an accent ring while focused.
private struct SettingsFieldStyle: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Q.Font.callout)
            .foregroundStyle(Q.text)
            .focused($focused)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous).fill(Q.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous)
                    .strokeBorder(focused ? Q.accent.opacity(0.55) : Q.hairline, lineWidth: 1)
            )
            .animation(Q.hover, value: focused)
    }
}

private extension View {
    func settingsHint() -> some View {
        font(Q.Font.caption)
            .foregroundStyle(Q.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    func settingsField() -> some View {
        modifier(SettingsFieldStyle())
    }

    func settingsToggle() -> some View {
        toggleStyle(.switch)
            .controlSize(.mini)
            .tint(Q.accent)
            .labelsHidden()
    }

    func settingsMenu() -> some View {
        pickerStyle(.menu)
            .controlSize(.small)
            .labelsHidden()
            .fixedSize()
    }

    func settingsRowPadding() -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
    }
}
