//
//  SessionDetailView.swift
//  Qullaq
//
//  Result of a session: summary, decisions, related Linear tasks with the context
//  from the meeting, new task suggestions and the transcript.
//

import SwiftUI

struct SessionDetailView: View {
    @ObservedObject var viewModel: NotchViewModel
    let sessionID: UUID

    @ObservedObject private var store = AppEnvironment.shared.store
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var linear = AppEnvironment.shared.linear
    @ObservedObject private var notion = AppEnvironment.shared.notion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showTranscript = false
    @State private var showRawTranscript = false
    @State private var confirmDelete = false
    @State private var copied = false
    /// Tasks ticked for "Linear'a gönder" (by title). Nothing is ticked by default.
    @State private var linearSelection = Set<String>()
    /// Team for new issues; starts at the default team from settings.
    @State private var linearTeamID: String?

    private var session: MeetingSession? { store.session(sessionID) }

    var body: some View {
        #if DEBUG
        if let report = recorder.linearDryRun, report.sessionID == sessionID {
            LinearDryRunView(report: report) { recorder.linearDryRun = nil }
        } else {
            detail
        }
        #else
        detail
        #endif
    }

    @ViewBuilder
    private var detail: some View {
        if let session {
            VStack(alignment: .leading, spacing: 0) {
                header(session)
                    .padding(.bottom, 14)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        if let error = recorder.actionError {
                            notice(error, symbol: "exclamationmark.triangle.fill", color: Q.warning) {
                                withAnimation(Q.exit) { recorder.actionError = nil }
                            }
                            .transition(.opacity)
                        }
                        if let message = session.errorMessage {
                            notice(message, symbol: "exclamationmark.circle.fill", color: Q.warning, dismiss: nil)
                        }
                        if let analysis = session.analysis {
                            analysisBody(analysis, session: session)
                        } else if session.status == .done || session.status == .failed {
                            noAnalysis(session)
                        }
                        transcriptSection(session)
                    }
                    .padding(.bottom, 10)
                    .animation(Q.enter, value: recorder.actionError)
                }
                footer(session)
                    .padding(.top, 10)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Q.hairline).frame(height: 1)
                    }
            }
        } else {
            VStack(spacing: 12) {
                Text("Bu kayıt bulunamadı.")
                    .font(Q.Font.body)
                    .foregroundStyle(Q.textSecondary)
                Button("Geçmişe dön") { viewModel.show(.history) }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Header

    private func header(_ session: MeetingSession) -> some View {
        HStack(alignment: .center, spacing: 10) {
            IconButton(systemName: "chevron.left", help: "Geçmiş") {
                viewModel.show(.history)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(session.title)
                    .font(Q.Font.title)
                    .foregroundStyle(Q.text)
                    .lineLimit(1)
                Text(metaLine(session))
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Chip(text: session.mode == .room ? "Ortam" : "Toplantı")
        }
    }

    private func metaLine(_ session: MeetingSession) -> String {
        var parts = [Fmt.dayTime.string(from: session.startedAt), Fmt.duration(session.duration)]
        if let who = session.calendarEvent?.attendeeSummary, !who.isEmpty {
            parts.append(who)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Analysis

    @ViewBuilder
    private func analysisBody(_ analysis: MeetingAnalysis, session: MeetingSession) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: "Özet")
            Text(analysis.summary)
                .font(Q.Font.body)
                .foregroundStyle(Q.text)
                .lineSpacing(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !analysis.decisions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Kararlar")
                BulletList(items: analysis.decisions)
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "İlgili görevler", trailing: analysis.taskContexts.isEmpty ? nil : "\(analysis.taskContexts.count)")
            if analysis.taskContexts.isEmpty {
                Text(linear.isConnected
                     ? "Bu toplantıda Linear görevlerinle eşleşen bir konu bulunmadı."
                     : "Linear bağlı değil. Ayarlar'dan bağlayıp yeniden analiz et.")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
            }
            ForEach(analysis.taskContexts.sorted(by: relevanceOrder)) { context in
                TaskContextCard(
                    context: context,
                    isPosting: recorder.busyActions.contains(context.issueIdentifier),
                    canPost: linear.isConnected
                ) {
                    recorder.postToLinear(sessionID: sessionID, issueIdentifier: context.issueIdentifier)
                }
            }
        }

        if !analysis.newTaskSuggestions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Yeni görev önerileri", trailing: "\(analysis.newTaskSuggestions.count)")
                ForEach(analysis.newTaskSuggestions) { suggestion in
                    SuggestionCard(
                        suggestion: suggestion,
                        isCreating: recorder.busyActions.contains(suggestion.id.uuidString),
                        canCreate: linear.isConnected
                    ) {
                        recorder.createIssue(sessionID: sessionID, suggestionID: suggestion.id)
                    }
                }
            }
        }

        if let tasks = analysis.tasks, !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    SectionTitle(text: "Görevler", trailing: "\(tasks.count)")
                    if notion.isConfigured, tasks.contains(where: { $0.notionPageID == nil }) {
                        Button {
                            recorder.sendToNotion(sessionID: sessionID)
                        } label: {
                            if recorder.busyActions.contains("notion:\(sessionID.uuidString)") {
                                Spinner(size: 10)
                            } else {
                                Text("Notion'a gönder")
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .disabled(recorder.busyActions.contains("notion:\(sessionID.uuidString)"))
                    }
                }
                if let error = session.notionError {
                    Text(error)
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(tasks.enumerated()), id: \.offset) { index, task in
                        if index > 0 {
                            Rectangle().fill(Q.hairline).frame(height: 1)
                        }
                        MeetingTaskRow(
                            task: task,
                            linear: linearRowState(task),
                            isSelected: linearSelection.contains(task.title),
                            toggle: { toggleLinearSelection(task.title) },
                            retry: { sendToLinear([task.title]) }
                        )
                    }
                }
                .background(RoundedRectangle(cornerRadius: Q.radius, style: .continuous).fill(Q.surface))
                linearSendBar(tasks)
            }
            .onAppear {
                if linearTeamID == nil, let id = AppEnvironment.shared.settings.linearDefaultTeamID,
                   linear.teams.isEmpty || linear.teams.contains(where: { $0.id == id }) {
                    linearTeamID = id
                }
            }
        }

        Text("\(analysis.generatedBy) · \(Fmt.dayTime.string(from: analysis.generatedAt))")
            .font(Q.Font.micro.monospacedDigit())
            .foregroundStyle(Q.textTertiary)
    }

    // MARK: - Linear task send

    private func linearRowState(_ task: MeetingTask) -> MeetingTaskRow.LinearState {
        if task.isSentToLinear { return .sent }
        guard linear.isConnected else { return .hidden }
        switch recorder.linearTaskStates[MeetingRecorder.linearTaskKey(sessionID, task.title)] {
        case .sending: return .sending
        case .failed(let message): return .failed(message)
        case nil: return .selectable
        }
    }

    private func toggleLinearSelection(_ title: String) {
        if linearSelection.contains(title) { linearSelection.remove(title) } else { linearSelection.insert(title) }
    }

    private func sendToLinear(_ titles: Set<String>) {
        recorder.sendTasksToLinear(sessionID: sessionID, titles: titles, teamID: linearTeamID)
        linearSelection.subtract(titles)
    }

    @ViewBuilder
    private func linearSendBar(_ tasks: [MeetingTask]) -> some View {
        let unsent = tasks.filter { !$0.isSentToLinear }
        if !linear.isConnected {
            if !unsent.isEmpty {
                HStack(spacing: 8) {
                    Text("Görevleri Linear'a göndermek için")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textTertiary)
                    Spacer(minLength: 0)
                    Button("Linear'ı bağla") { viewModel.show(.setup) }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                }
            }
        } else if !unsent.isEmpty {
            let selected = LinearTaskSender.pending(tasks, titles: linearSelection)
            let needsTeam = LinearTaskSender.needsTeam(selected)
            let teamMissing = needsTeam && linearTeamID == nil
            HStack(spacing: 8) {
                teamMenu
                if teamMissing {
                    Text("Yeni görevler için önce takım seç")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.warning)
                } else if selected.isEmpty {
                    Text("Göndermek istediğin görevleri işaretle")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textTertiary)
                }
                Spacer(minLength: 0)
                #if DEBUG
                if AppEnvironment.shared.settings.linearDryRun {
                    Chip(text: "Kuru deneme")
                        .help("Ayarlar → Gelişmiş: Linear'a hiçbir şey yazılmaz, yalnızca gönderilecek içerik gösterilir")
                }
                #endif
                Button {
                    sendToLinear(Set(selected.map(\.title)))
                } label: {
                    Text(selected.isEmpty ? "Linear'a gönder" : "Linear'a gönder (\(selected.count))")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(selected.isEmpty || teamMissing)
            }
        }
    }

    private var teamMenu: some View {
        Menu {
            ForEach(linear.teams) { team in
                Button {
                    linearTeamID = team.id
                } label: {
                    if team.id == linearTeamID {
                        Label(team.name, systemImage: "checkmark")
                    } else {
                        Text(team.name)
                    }
                }
            }
        } label: {
            Text(linear.teams.first { $0.id == linearTeamID }.map { "Takım: \($0.key)" } ?? "Takım seç")
                .font(Q.Font.caption)
                .foregroundStyle(linearTeamID == nil ? Q.text : Q.textSecondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help("Eşleşmeyen görevler bu takımda yeni görev olarak açılır")
    }

    private func relevanceOrder(_ a: TaskContext, _ b: TaskContext) -> Bool {
        let rank: [Relevance: Int] = [.high: 0, .medium: 1, .low: 2]
        return (rank[a.relevance] ?? 3) < (rank[b.relevance] ?? 3)
    }

    private func noAnalysis(_ session: MeetingSession) -> some View {
        Card {
            HStack(spacing: 12) {
                Text(session.segments.isEmpty
                     ? "Analiz edilecek metin yok."
                     : "Bu toplantı henüz Linear görevlerinle eşleştirilmedi.")
                    .font(Q.Font.body)
                    .foregroundStyle(Q.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !session.segments.isEmpty {
                    Button("Analiz et") { recorder.reanalyze(sessionID) }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .disabled(recorder.isBusy)
                }
            }
        }
    }

    // MARK: Transcript

    private func transcriptSection(_ session: MeetingSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : Q.enter) { showTranscript.toggle() }
            } label: {
                HStack(spacing: 6) {
                    SectionTitle(text: "Transkript", trailing: "\(session.segments.count) satır · \(session.wordCount) kelime")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Q.textTertiary)
                        .rotationEffect(.degrees(showTranscript ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showTranscript ? "Transkripti gizle" : "Transkripti göster")

            if showTranscript, session.rawSegments != nil {
                HStack(spacing: 8) {
                    Picker("Transkript", selection: $showRawTranscript) {
                        Text("Düzeltilmiş").tag(false)
                        Text("Ham").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .fixedSize()
                    if let cleanup = session.cleanup {
                        Text(cleanup.editedSegments == 0 ? "Düzeltilecek bir şey bulunmadı" : "\(cleanup.editedSegments) satır düzeltildi")
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textTertiary)
                    }
                }
                .transition(.opacity)
            }

            if showTranscript {
                LazyVStack(alignment: .leading, spacing: 8) {
                    let names = recorder.speakerNames(for: session)
                    ForEach(session.transcriptForDisplay(raw: showRawTranscript)) { segment in
                        TranscriptLineView(segment: segment, names: names)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: Q.radius, style: .continuous).fill(Q.surface))
                .transition(.opacity)
            }
        }
    }

    // MARK: Footer

    private func footer(_ session: MeetingSession) -> some View {
        HStack(spacing: 8) {
            Button {
                let names = recorder.speakerNames(for: session)
                if let url = store.exportMarkdown(sessionID, names: names) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("Markdown", systemImage: "doc.text")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))

            Button {
                let names = recorder.speakerNames(for: session)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(TranscriptFormatter.markdown(for: session, names: names), forType: .string)
                withAnimation(Q.enter) { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation(Q.exit) { copied = false }
                }
            } label: {
                Label(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.opacity)
            }
            .buttonStyle(SecondaryButtonStyle(compact: true, tint: copied ? Q.success : Q.text))

            if session.analysis != nil, !session.segments.isEmpty {
                Button {
                    recorder.reanalyze(sessionID)
                } label: {
                    Label("Yeniden analiz et", systemImage: "arrow.clockwise")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(recorder.isBusy)
            }

            Spacer()

            Group {
                if confirmDelete {
                    HStack(spacing: 12) {
                        Button("Vazgeç") { withAnimation(Q.exit) { confirmDelete = false } }
                            .buttonStyle(PlainTextButtonStyle())
                        Button("Kaydı sil") {
                            store.delete(sessionID)
                            viewModel.show(.history)
                        }
                        .buttonStyle(PlainTextButtonStyle(tint: Q.danger))
                    }
                    .transition(.opacity)
                } else {
                    IconButton(systemName: "trash", help: "Kaydı sil") {
                        withAnimation(Q.enter) { confirmDelete = true }
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private func notice(_ text: String, symbol: String, color: Color, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(color)
            Text(text)
                .font(Q.Font.caption)
                .foregroundStyle(Q.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                }
                .buttonStyle(PlainTextButtonStyle(tint: Q.textTertiary))
                .accessibilityLabel("Kapat")
            }
        }
    }
}

// MARK: - Lists & cards

private struct BulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textTertiary)
                    Text(item)
                        .font(Q.Font.body)
                        .foregroundStyle(Q.text)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct TaskContextCard: View {
    let context: TaskContext
    let isPosting: Bool
    let canPost: Bool
    let post: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(context.issueIdentifier)
                        .font(Q.Font.captionStrong.monospacedDigit())
                        .foregroundStyle(Q.accent)
                    Text(context.issueTitle)
                        .font(Q.Font.headline)
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    relevanceChip
                }
                Text(context.summary)
                    .font(Q.Font.body)
                    .foregroundStyle(Q.textSecondary)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if expanded {
                    details
                        .padding(.top, 4)
                        .transition(.opacity)
                }

                HStack(spacing: 14) {
                    Button {
                        withAnimation(reduceMotion ? nil : Q.enter) { expanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(expanded ? "Daha az" : "Detaylar")
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                        }
                    }
                    .buttonStyle(PlainTextButtonStyle())

                    if let link = context.issueURL, let url = URL(string: link) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            HStack(spacing: 3) {
                                Text("Linear'da aç")
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 8, weight: .semibold))
                            }
                        }
                        .buttonStyle(PlainTextButtonStyle())
                    }
                    Spacer()
                    postControl
                        .animation(Q.enter, value: isPosting)
                        .animation(Q.enter, value: context.postedCommentURL)
                }
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private var postControl: some View {
        if let posted = context.postedCommentURL {
            Button {
                if let url = URL(string: posted) { NSWorkspace.shared.open(url) }
            } label: {
                Label("Eklendi", systemImage: "checkmark")
                    .font(Q.Font.caption)
            }
            .buttonStyle(PlainTextButtonStyle(tint: Q.success))
            .help("Yorumu Linear'da aç")
            .transition(.opacity)
        } else if canPost {
            Button(action: post) {
                HStack(spacing: 6) {
                    if isPosting {
                        Spinner(size: 11)
                            .transition(.opacity)
                    }
                    Text(isPosting ? "Ekleniyor…" : "Yorum olarak ekle")
                }
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .disabled(isPosting)
            .help("Bu bağlamı \(context.issueIdentifier) görevine yorum olarak yaz")
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            group("Kararlar", context.decisions)
            group("Gereksinimler", context.requirements)
            group("Açık sorular", context.openQuestions)
            if !context.actionItems.isEmpty {
                group("Aksiyonlar", context.actionItems.map { item in
                    item.owner.map { "\($0): \(item.text)" } ?? item.text
                })
            }
            if !context.quotes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    groupTitle("Alıntılar")
                    ForEach(Array(context.quotes.enumerated()), id: \.offset) { _, quote in
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(Q.surfacePressed)
                                .frame(width: 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("“\(quote.text)”")
                                    .font(Q.Font.body.italic())
                                    .foregroundStyle(Q.textSecondary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("\(quote.speaker)\(quote.timestamp.map { " · \($0)" } ?? "")")
                                    .font(Q.Font.micro.monospacedDigit())
                                    .foregroundStyle(Q.textTertiary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                groupTitle(title)
                BulletList(items: items)
            }
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(Q.Font.captionStrong)
            .foregroundStyle(Q.textTertiary)
    }

    private var relevanceChip: some View {
        switch context.relevance {
        case .high: return Chip(text: "Yüksek", dot: Q.success)
        case .medium: return Chip(text: "Orta", dot: Q.warning)
        case .low: return Chip(text: "Düşük", dot: Q.textTertiary)
        }
    }
}

private struct SuggestionCard: View {
    let suggestion: TaskSuggestion
    let isCreating: Bool
    let canCreate: Bool
    let create: () -> Void

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(suggestion.title)
                        .font(Q.Font.headline)
                        .foregroundStyle(Q.text)
                    Text(suggestion.description)
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                        .lineSpacing(1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                createControl
                    .animation(Q.enter, value: isCreating)
                    .animation(Q.enter, value: suggestion.createdIssueIdentifier)
            }
        }
    }

    @ViewBuilder
    private var createControl: some View {
        if let identifier = suggestion.createdIssueIdentifier {
            Button {
                if let link = suggestion.createdIssueURL, let url = URL(string: link) { NSWorkspace.shared.open(url) }
            } label: {
                Label(identifier, systemImage: "checkmark")
                    .font(Q.Font.caption.monospacedDigit())
            }
            .buttonStyle(PlainTextButtonStyle(tint: Q.success))
            .help("Görevi Linear'da aç")
            .transition(.opacity)
        } else if canCreate {
            Button(action: create) {
                HStack(spacing: 6) {
                    if isCreating {
                        Spinner(size: 11)
                            .transition(.opacity)
                    }
                    Text(isCreating ? "Oluşturuluyor…" : "Oluştur")
                }
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .disabled(isCreating)
            .transition(.opacity)
        }
    }
}

// MARK: - Task row

/// One categorized task: category, title, owner / Linear issue, and its quote; with Linear
/// connected also a checkbox for "Linear'a gönder" and the task's send state.
private struct MeetingTaskRow: View {
    enum LinearState: Equatable {
        case hidden, selectable, sending, sent
        case failed(String)
    }

    let task: MeetingTask
    var linear: LinearState = .hidden
    var isSelected = false
    var toggle: () -> Void = {}
    var retry: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if linear == .selectable || isFailed {
                Button(action: toggle) {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .font(Q.Font.body)
                        .foregroundStyle(isSelected ? Q.accent : Q.textTertiary)
                }
                .buttonStyle(.plain)
                .help(isSelected ? "Linear'a gönderilmeyecek" : "Linear'a gönderilecek")
                .accessibilityLabel(isSelected ? "Seçili" : "Seçili değil")
            }
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .animation(Q.enter, value: linear)
    }

    private var isFailed: Bool {
        if case .failed = linear { return true }
        return false
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Chip(text: task.category.label)
                Text(task.title)
                    .font(Q.Font.body)
                    .foregroundStyle(Q.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                linearStatus
            }
            let meta = [task.owner, task.linearIssueIdentifier].compactMap { $0 }
            if !meta.isEmpty || task.notionPageURL != nil {
                HStack(spacing: 6) {
                    if !meta.isEmpty {
                        Text(meta.joined(separator: " · "))
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textSecondary)
                    }
                    if let link = task.notionPageURL.flatMap(URL.init(string:)) {
                        Link("Notion", destination: link)
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.accent)
                    }
                }
            }
            if let quote = task.quote {
                Text("“\(quote.text)” — \(quote.speaker)")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if case .failed(let message) = linear {
                Text("Linear: \(message)")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private var linearStatus: some View {
        switch linear {
        case .sending:
            HStack(spacing: 5) {
                Spinner(size: 10)
                Text("Gönderiliyor…")
            }
            .font(Q.Font.caption)
            .foregroundStyle(Q.textSecondary)
            .transition(.opacity)
        case .sent:
            Button {
                if let link = task.linearSentURL, let url = URL(string: link) { NSWorkspace.shared.open(url) }
            } label: {
                Label(sentLabel, systemImage: "checkmark")
                    .font(Q.Font.caption.monospacedDigit())
            }
            .buttonStyle(PlainTextButtonStyle(tint: Q.success))
            .help("Linear'da aç")
            .transition(.opacity)
        case .failed:
            HStack(spacing: 6) {
                Text("Hata")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.warning)
                Button("Tekrar dene", action: retry)
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            }
            .transition(.opacity)
        case .hidden, .selectable:
            EmptyView()
        }
    }

    /// "Gönderildi · ENG-12" for a new issue, "Yorum · HRP-684" for a comment.
    private var sentLabel: String {
        if let identifier = task.linearCreatedIssueIdentifier { return "Gönderildi · \(identifier)" }
        if let identifier = task.linearIssueIdentifier { return "Yorum · \(identifier)" }
        return "Gönderildi"
    }
}
