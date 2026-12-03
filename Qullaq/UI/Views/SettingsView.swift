//
//  SettingsView.swift
//  Qullaq
//
//  Connections from the sketch: Claude login, Linear OAuth, calendar sync, plus Whisper.
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var claude = AppEnvironment.shared.claude
    @ObservedObject private var linear = AppEnvironment.shared.linear
    @ObservedObject private var calendar = AppEnvironment.shared.calendar
    @ObservedObject private var whisper = AppEnvironment.shared.whisper
    @ObservedObject private var screens = ScreenSelector.shared

    @State private var apiKey = ""
    @State private var linearKey = ""
    @State private var linearSecret = ""
    @State private var showLinearAdvanced = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                claudeSection
                linearSection
                calendarSection
                whisperSection
                generalSection
            }
            .padding(.bottom, 10)
        }
        .task { await claude.refreshStatus() }
    }

    // MARK: Claude

    private var claudeSection: some View {
        SettingsSection(title: "Claude", systemImage: "sparkles", status: claudeStatusText, ok: claudeReady) {
            Picker("", selection: $settings.claudeMode) {
                ForEach(ClaudeMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: settings.claudeMode) { _, _ in
                Task { await claude.refreshStatus() }
            }

            switch settings.claudeMode {
            case .claudeCode:
                Text("Bilgisayarındaki Claude Code oturumunu kullanır (Pro/Max). Ek anahtar gerekmez.")
                    .settingsHint()
                HStack {
                    Button("Claude'a giriş yap") { claude.openLoginInTerminal() }
                        .buttonStyle(PurpleButtonStyle(compact: true))
                    Button("Tekrar kontrol et") { Task { await claude.refreshStatus() } }
                        .buttonStyle(GhostButtonStyle(compact: true))
                }
            case .apiKey:
                Text("Anthropic API anahtarı (Keychain'de saklanır). Yoksa `ant auth login` oturumu denenir.")
                    .settingsHint()
                HStack {
                    SecureField("sk-ant-…", text: $apiKey)
                        .settingsField()
                    Button("Kaydet") {
                        claude.setAPIKey(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                        apiKey = ""
                        Task { await claude.refreshStatus() }
                    }
                    .buttonStyle(PurpleButtonStyle(compact: true))
                    .disabled(apiKey.isEmpty)
                }
            }

            HStack(spacing: 8) {
                Text("Model").settingsLabel()
                TextField(AppSettings.defaultClaudeModel, text: $settings.claudeModel)
                    .settingsField()
                Picker("", selection: $settings.claudeEffort) {
                    ForEach(["low", "medium", "high", "xhigh"], id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 90)
            }
        }
    }

    private var claudeReady: Bool {
        if case .ready = claude.status { return true }
        return false
    }

    private var claudeStatusText: String {
        switch claude.status {
        case .unknown: return "—"
        case .checking: return "kontrol ediliyor…"
        case .ready(let detail): return detail
        case .notLoggedIn: return "giriş yapılmamış"
        case .cliMissing: return "claude CLI bulunamadı"
        case .missingAPIKey: return "anahtar yok"
        case .failed(let message): return message
        }
    }

    // MARK: Linear

    private var linearSection: some View {
        SettingsSection(title: "Linear", systemImage: "link", status: linearStatusText, ok: linear.isConnected) {
            if case .connected(let viewer) = linear.authState {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewer.name).font(.system(size: 12, weight: .bold)).foregroundStyle(Q.text)
                        Text([viewer.email, viewer.organizationName].compactMap { $0 }.joined(separator: " · "))
                            .settingsHint()
                    }
                    Spacer()
                    Button("Bağlantıyı kes") { linear.disconnect() }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
                }
                if !linear.teams.isEmpty {
                    HStack {
                        Text("Yeni görev takımı").settingsLabel()
                        Picker("", selection: Binding(
                            get: { settings.linearDefaultTeamID ?? linear.teams.first?.id ?? "" },
                            set: { settings.linearDefaultTeamID = $0 }
                        )) {
                            ForEach(linear.teams) { team in
                                Text("\(team.key) · \(team.name)").tag(team.id)
                            }
                        }
                        .labelsHidden()
                    }
                }
                Toggle("Katılımcıların görevlerini de getir", isOn: $settings.includeAttendeeIssues)
                    .settingsToggle()
            } else {
                Text("OAuth için linear.app/settings/api/applications'ta bir uygulama oluştur; yönlendirme adresi: http://localhost:53682/callback")
                    .settingsHint()
                HStack {
                    TextField("OAuth Client ID", text: $settings.linearClientID)
                        .settingsField()
                    Button {
                        if !linearSecret.isEmpty {
                            Keychain.set(linearSecret, for: .linearClientSecret)
                            linearSecret = ""
                        }
                        Task { await linear.connectWithOAuth() }
                    } label: {
                        if linear.authState == .connecting { PurpleSpinner(size: 10) } else { Text("OAuth ile bağlan") }
                    }
                    .buttonStyle(PurpleButtonStyle(compact: true))
                    .disabled(settings.linearClientID.isEmpty || linear.authState == .connecting)
                }
                Button(showLinearAdvanced ? "Daha az" : "Client secret · kişisel API anahtarı") {
                    withAnimation(.smooth) { showLinearAdvanced.toggle() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Q.purpleHot)

                if showLinearAdvanced {
                    SecureField("Client secret (PKCE ile gerekmez)", text: $linearSecret)
                        .settingsField()
                    HStack {
                        SecureField("Kişisel API anahtarı (lin_api_…)", text: $linearKey)
                            .settingsField()
                        Button("Bağla") {
                            let key = linearKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            linearKey = ""
                            Task { await linear.connectWithPersonalKey(key) }
                        }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.purpleHot))
                        .disabled(linearKey.isEmpty)
                    }
                }
            }
        }
    }

    private var linearStatusText: String {
        switch linear.authState {
        case .disconnected: return "bağlı değil"
        case .connecting: return "tarayıcıda onay bekleniyor…"
        case .connected(let viewer): return viewer.organizationName ?? "bağlı"
        case .failed(let message): return message
        }
    }

    // MARK: Calendar

    private var calendarSection: some View {
        SettingsSection(title: "Takvim", systemImage: "calendar", status: calendar.isAuthorized ? "bağlı" : "izin yok", ok: calendar.isAuthorized) {
            if calendar.isAuthorized {
                Text("macOS Takvim'e eklenmiş tüm hesaplar (Google, iCloud, Exchange) okunur.")
                    .settingsHint()
            } else {
                HStack {
                    Text("Google takvimini Sistem Ayarları › İnternet Hesapları'ndan ekleyebilirsin.")
                        .settingsHint()
                    Spacer()
                    Button("İzin ver") { Task { await calendar.requestAccess() } }
                        .buttonStyle(PurpleButtonStyle(compact: true))
                }
            }
            Toggle("Toplantı başlayınca / mikrofon açılınca sor", isOn: $settings.autoPromptOnMeeting)
                .settingsToggle()
        }
    }

    // MARK: Whisper

    private var whisperSection: some View {
        SettingsSection(title: "Whisper (yerel)", systemImage: "waveform", status: whisperStatusText, ok: whisper.state == .ready || whisper.state == .installed) {
            HStack {
                Text("Model").settingsLabel()
                Picker("", selection: $settings.whisperModel) {
                    ForEach(WhisperModelManager.availableModels) { option in
                        Text("\(option.label) · \(option.sizeLabel)").tag(option.id)
                    }
                }
                .labelsHidden()
                .onChange(of: settings.whisperModel) { _, _ in whisper.refreshInstalledState() }
            }
            HStack {
                Text("Dil").settingsLabel()
                Picker("", selection: $settings.transcriptionLanguage) {
                    Text("Otomatik").tag("auto")
                    Text("Türkçe").tag("tr")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if case .downloading(let progress) = whisper.state {
                ProgressView(value: progress).tint(Q.purple)
            }
            HStack {
                switch whisper.state {
                case .notInstalled, .failed:
                    Button("İndir ve hazırla") { whisper.prepareInBackground() }
                        .buttonStyle(PurpleButtonStyle(compact: true))
                case .installed:
                    Button("Belleğe yükle") { whisper.prepareInBackground() }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.purpleHot))
                    Button("Sil") { whisper.deleteModel() }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
                case .ready:
                    Button("Sil") { whisper.deleteModel() }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
                default:
                    EmptyView()
                }
                Spacer()
            }
            Toggle("Açılışta modeli yükle", isOn: $settings.preloadWhisperOnLaunch)
                .settingsToggle()
            Toggle("Yankı engelleme (hoparlörle görüşüyorsan aç)", isOn: $settings.echoCancellation)
                .settingsToggle()
        }
    }

    private var whisperStatusText: String {
        switch whisper.state {
        case .notInstalled: return "indirilmedi"
        case .downloading(let progress): return "indiriliyor %\(Int(progress * 100))"
        case .installed: return "indirildi"
        case .loading: return "yükleniyor…"
        case .ready: return "hazır"
        case .failed(let message): return message
        }
    }

    // MARK: General

    private var generalSection: some View {
        SettingsSection(title: "Genel", systemImage: "slider.horizontal.3", status: nil, ok: true) {
            HStack {
                Text("Adın").settingsLabel()
                TextField("Ben", text: $settings.myName)
                    .settingsField()
            }
            Toggle("Üzerine gelince aç", isOn: $settings.openOnHover)
                .settingsToggle()
            if screens.availableScreens.count > 1 {
                HStack {
                    Text("Ekran").settingsLabel()
                    Picker("", selection: Binding(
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
                    .labelsHidden()
                }
            }
            HStack {
                Button("Kayıt klasörünü aç") {
                    NSWorkspace.shared.open(AppEnvironment.shared.store.directory)
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                Spacer()
                Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                    .settingsHint()
                Button("Qullaq'tan çık") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
            }
        }
    }
}

// MARK: - Building blocks

private struct SettingsSection<Content: View>: View {
    let title: String
    let systemImage: String
    let status: String?
    let ok: Bool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Q.purpleHot)
                Text(title)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(Q.text)
                Spacer()
                if let status {
                    HStack(spacing: 5) {
                        Circle().fill(ok ? Q.success : Q.warning).frame(width: 6, height: 6)
                        Text(status)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Q.textDim)
                            .lineLimit(1)
                    }
                }
            }
            content
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Q.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Q.hairline, lineWidth: 1))
    }
}

private extension View {
    func settingsHint() -> some View {
        font(.system(size: 10, weight: .medium))
            .foregroundStyle(Q.textDim)
            .fixedSize(horizontal: false, vertical: true)
    }

    func settingsLabel() -> some View {
        font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Q.textDim)
            .frame(width: 110, alignment: .leading)
    }

    func settingsField() -> some View {
        textFieldStyle(.plain)
            .font(.system(size: 12))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Q.hairline, lineWidth: 1))
    }

    func settingsToggle() -> some View {
        toggleStyle(.switch)
            .tint(Q.purple)
            .controlSize(.mini)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Q.text.opacity(0.9))
    }
}
