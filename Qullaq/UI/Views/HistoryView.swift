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
        VStack(alignment: .leading, spacing: 12) {
            searchField

            if filtered.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, session in
                            if index > 0 {
                                // Aligned with the row text (8 padding + 18 icon + 10 spacing).
                                Rectangle()
                                    .fill(Q.hairline)
                                    .frame(height: 1)
                                    .padding(.leading, 36)
                                    .padding(.trailing, 8)
                            }
                            SessionRow(session: session) { viewModel.show(.session(session.id)) }
                        }
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Q.textTertiary)
            TextField("Toplantı, görev kodu ya da kelime ara", text: $query)
                .textFieldStyle(.plain)
                .font(Q.Font.body)
                .foregroundStyle(Q.text)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Q.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Temizle")
                .accessibilityLabel("Aramayı temizle")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous).fill(Q.surface))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            EarGlyph(size: 24)
                .opacity(0.6)
            VStack(spacing: 3) {
                Text(store.sessions.isEmpty ? "Henüz kayıt yok" : "Eşleşen kayıt yok")
                    .font(Q.Font.callout)
                    .foregroundStyle(Q.text)
                Text(store.sessions.isEmpty ? "Bir toplantıyı dinlediğinde burada görünür." : "Başka bir kelime dene.")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
