//
//  HistoryView.swift
//  Qullaq
//

import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var store = AppEnvironment.shared.store
    @State private var query = ""

    private var filtered: [MeetingSession] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return store.sessions }
        return store.sessions.filter { session in
            session.title.localizedCaseInsensitiveContains(trimmed)
                || (session.analysis?.taskContexts.contains { $0.issueIdentifier.localizedCaseInsensitiveContains(trimmed) || $0.issueTitle.localizedCaseInsensitiveContains(trimmed) } ?? false)
                || session.segments.contains { $0.text.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Q.textFaint)
                TextField("Toplantı, görev (HRP-684) ya da kelime ara", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(Q.card))

            if filtered.isEmpty {
                VStack(spacing: 8) {
                    EarGlyph(size: 26)
                    Text(store.sessions.isEmpty ? "Henüz kayıt yok. İlk toplantını dinleyelim!" : "Eşleşen kayıt yok.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Q.textDim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(filtered) { session in
                            SessionRow(session: session) { viewModel.show(.session(session.id)) }
                        }
                    }
                }
            }
        }
    }
}
