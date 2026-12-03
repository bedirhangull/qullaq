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
    @State private var showTranscript = false
    @State private var confirmDelete = false
    @State private var copied = false

    private var session: MeetingSession? { store.session(sessionID) }

    var body: some View {
        if let session {
            VStack(alignment: .leading, spacing: 0) {
                header(session)
                    .padding(.bottom, 10)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let error = recorder.actionError {
                            notice(error, color: Q.warning) { recorder.actionError = nil }
                        }
                        if let message = session.errorMessage {
                            notice(message, color: Q.warning, dismiss: nil)
                        }
                        if let analysis = session.analysis {
                            analysisBody(analysis, session: session)
                        } else if session.status == .done || session.status == .failed {
                            noAnalysis(session)
                        }
                        transcriptSection(session)
                    }
                    .padding(.bottom, 8)
                }
                footer(session)
                    .padding(.top, 8)
            }
        } else {
            VStack(spacing: 10) {
                Text("Bu kayıt bulunamadı.")
                    .foregroundStyle(Q.textDim)
                Button("Geçmiş") { viewModel.show(.history) }
                    .buttonStyle(GhostButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Header

    private func header(_ session: MeetingSession) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                viewModel.show(.history)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(GhostButtonStyle(compact: true))
            .help("Geçmiş")

            VStack(alignment: .leading, spacing: 3) {
                Text(session.title)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Q.text)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(Fmt.dayTime.string(from: session.startedAt))
                    Text("·")
                    Text(Fmt.duration(session.duration))
                    if let who = session.calendarEvent?.attendeeSummary, !who.isEmpty {
                        Text("·")
                        Text(who)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Q.textDim)
                .lineLimit(1)
            }
            Spacer()
            Chip(text: session.mode == .room ? "ORTAM" : "TOPLANTI", color: Q.lilac)
        }
    }

    // MARK: Analysis

    @ViewBuilder
    private func analysisBody(_ analysis: MeetingAnalysis, session: MeetingSession) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: "Özet")
            Text(analysis.summary)
                .font(.system(size: 12))
                .foregroundStyle(Q.text.opacity(0.92))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !analysis.decisions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Kararlar")
                BulletList(items: analysis.decisions, symbol: "checkmark.seal.fill")
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "İlgili görevler", trailing: analysis.taskContexts.isEmpty ? nil : "\(analysis.taskContexts.count)")
            if analysis.taskContexts.isEmpty {
                Text(linear.isConnected
                     ? "Bu toplantıda Linear görevlerinle eşleşen bir konu bulunmadı."
                     : "Linear bağlı değil — Ayarlar'dan bağlayıp yeniden analiz et.")
                    .font(.system(size: 11))
                    .foregroundStyle(Q.textDim)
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
                SectionTitle(text: "Yeni görev önerileri")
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

        Text("\(analysis.generatedBy) · \(Fmt.dayTime.string(from: analysis.generatedAt))")
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(Q.textFaint)
    }

    private func relevanceOrder(_ a: TaskContext, _ b: TaskContext) -> Bool {
        let rank: [Relevance: Int] = [.high: 0, .medium: 1, .low: 2]
        return (rank[a.relevance] ?? 3) < (rank[b.relevance] ?? 3)
    }

    private func noAnalysis(_ session: MeetingSession) -> some View {
        Card {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Q.purpleHot)
                Text(session.segments.isEmpty ? "Analiz edilecek metin yok." : "Bu toplantı henüz Linear görevlerinle eşleştirilmedi.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Q.textDim)
                Spacer()
                if !session.segments.isEmpty {
                    Button("Analiz et") { recorder.reanalyze(sessionID) }
                        .buttonStyle(PurpleButtonStyle(compact: true))
                        .disabled(recorder.isBusy)
                }
            }
        }
    }

    // MARK: Transcript

    private func transcriptSection(_ session: MeetingSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.smooth) { showTranscript.toggle() }
            } label: {
                HStack {
                    SectionTitle(text: "Transkript", trailing: "\(session.segments.count) satır · \(session.wordCount) kelime")
                    Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Q.textFaint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showTranscript {
                LazyVStack(alignment: .leading, spacing: 8) {
                    let names = recorder.speakerNames(for: session)
                    ForEach(session.segments) { segment in
                        TranscriptLineView(segment: segment, names: names)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Q.card))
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
            .buttonStyle(GhostButtonStyle(compact: true))

            Button {
                let names = recorder.speakerNames(for: session)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(TranscriptFormatter.markdown(for: session, names: names), forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: {
                Label(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(GhostButtonStyle(compact: true))

            if session.analysis != nil, !session.segments.isEmpty {
                Button {
                    recorder.reanalyze(sessionID)
                } label: {
                    Label("Yeniden analiz et", systemImage: "arrow.clockwise")
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                .disabled(recorder.isBusy)
            }

            Spacer()

            if confirmDelete {
                Button("Sil") {
                    store.delete(sessionID)
                    viewModel.show(.history)
                }
                .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
                Button("Vazgeç") { confirmDelete = false }
                    .buttonStyle(GhostButtonStyle(compact: true))
            } else {
                Button {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                .help("Kaydı sil")
            }
        }
    }

    private func notice(_ text: String, color: Color, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Q.text.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let dismiss {
                Button(action: dismiss) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Q.textFaint)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.1)))
    }
}

// MARK: - Cards

private struct BulletList: View {
    let items: [String]
    var symbol = "circle.fill"

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: symbol)
                        .font(.system(size: symbol == "circle.fill" ? 4 : 9, weight: .bold))
                        .foregroundStyle(Q.purpleHot)
                    Text(item)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Q.text.opacity(0.9))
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
    @State private var expanded = false

    var body: some View {
        Card(highlighted: context.relevance == .high) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Chip(text: context.issueIdentifier, filled: true)
                    Text(context.issueTitle)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    Spacer()
                    relevanceBadge
                }
                Text(context.summary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Q.text.opacity(0.88))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if expanded {
                    details
                }

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.smooth) { expanded.toggle() }
                    } label: {
                        Label(expanded ? "Daha az" : "Detaylar", systemImage: expanded ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))

                    if let link = context.issueURL, let url = URL(string: link) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label("Linear'da aç", systemImage: "arrow.up.right")
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                    }
                    Spacer()
                    if let posted = context.postedCommentURL {
                        Button {
                            if let url = URL(string: posted) { NSWorkspace.shared.open(url) }
                        } label: {
                            Label("Yorum eklendi", systemImage: "checkmark")
                        }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.success))
                    } else if canPost {
                        Button(action: post) {
                            if isPosting {
                                PurpleSpinner(size: 10)
                            } else {
                                Label("Yorum olarak ekle", systemImage: "text.bubble.fill")
                            }
                        }
                        .buttonStyle(PurpleButtonStyle(compact: true))
                        .disabled(isPosting)
                        .help("Bu bağlamı \(context.issueIdentifier) görevine yorum olarak yaz")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            group("Kararlar", context.decisions, "checkmark.seal.fill")
            group("Gereksinimler", context.requirements, "list.bullet")
            group("Açık sorular", context.openQuestions, "questionmark.circle.fill")
            if !context.actionItems.isEmpty {
                group("Aksiyonlar", context.actionItems.map { item in
                    item.owner.map { "\($0): \(item.text)" } ?? item.text
                }, "arrow.right.circle.fill")
            }
            if !context.quotes.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Alıntılar")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(Q.textDim)
                    ForEach(Array(context.quotes.enumerated()), id: \.offset) { _, quote in
                        HStack(alignment: .top, spacing: 6) {
                            Rectangle().fill(Q.purple).frame(width: 2)
                            Text("“\(quote.text)” — \(quote.speaker)\(quote.timestamp.map { " · \($0)" } ?? "")")
                                .font(.system(size: 11).italic())
                                .foregroundStyle(Q.text.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [String], _ symbol: String) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(Q.textDim)
                BulletList(items: items, symbol: symbol)
            }
        }
    }

    private var relevanceBadge: some View {
        switch context.relevance {
        case .high: return Chip(text: "yüksek", color: Q.purpleHot)
        case .medium: return Chip(text: "orta", color: Q.lilac)
        case .low: return Chip(text: "düşük", color: Q.textDim)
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
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Q.purpleHot)
                VStack(alignment: .leading, spacing: 3) {
                    Text(suggestion.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.text)
                    Text(suggestion.description)
                        .font(.system(size: 11))
                        .foregroundStyle(Q.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if let identifier = suggestion.createdIssueIdentifier {
                    Button {
                        if let link = suggestion.createdIssueURL, let url = URL(string: link) { NSWorkspace.shared.open(url) }
                    } label: {
                        Label(identifier, systemImage: "checkmark")
                    }
                    .buttonStyle(GhostButtonStyle(compact: true, tint: Q.success))
                } else if canCreate {
                    Button(action: create) {
                        if isCreating { PurpleSpinner(size: 10) } else { Text("Oluştur") }
                    }
                    .buttonStyle(PurpleButtonStyle(compact: true))
                    .disabled(isCreating)
                }
            }
        }
    }
}
