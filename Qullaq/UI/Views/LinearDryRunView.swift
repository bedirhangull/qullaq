//
//  LinearDryRunView.swift
//  qullaq
//
//  DEBUG only: the page "Linear kuru deneme" shows in the session detail — per task what
//  "Linear'a gönder" would have written. Nothing here was sent. Not in Release builds.
//

#if DEBUG
import SwiftUI

struct LinearDryRunView: View {
    let report: LinearDryRunReport
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                IconButton(systemName: "chevron.left", help: "Oturuma dön", action: close)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Linear kuru deneme")
                        .font(Q.Font.title)
                        .foregroundStyle(Q.text)
                    Text("Hiçbir şey gönderilmedi · \(report.items.count) görev · \(Fmt.dayTime.string(from: report.createdAt))")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Chip(text: "DEBUG")
            }
            .padding(.bottom, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(report.items.enumerated()), id: \.element.id) { index, item in
                        itemCard(item, number: index + 1)
                    }
                }
                .padding(.bottom, 10)
            }

            HStack {
                Text("Görevler gönderildi olarak işaretlenmedi.")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textTertiary)
                Spacer()
                Button("Kapat", action: close)
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            }
            .padding(.top, 10)
            .overlay(alignment: .top) {
                Rectangle().fill(Q.hairline).frame(height: 1)
            }
        }
    }

    private func itemCard(_ item: LinearDryRunReport.Item, number: Int) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(number). \(item.taskTitle)")
                    .font(Q.Font.headline)
                    .foregroundStyle(Q.text)
                    .fixedSize(horizontal: false, vertical: true)
                switch item.kind {
                case let .comment(identifier, _)?:
                    field("İşlem", "Mevcut issue'ya yorum: \(identifier)")
                case let .issue(teamName)?:
                    field("İşlem", "Yeni issue")
                    field("Takım", teamName)
                    field("Başlık", item.title ?? "")
                    field("Atanan", item.assignee?.dryRunText ?? "-", muted: item.assignee?.id == nil)
                    field("Etiket", item.label?.dryRunText ?? "-", muted: item.label?.id == nil)
                case nil:
                    field("Hata", item.error ?? "Bilinmeyen hata", muted: true)
                }
                if let body = item.body {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.kind.map { if case .comment = $0 { return "Yorum" } else { return "Açıklama" } } ?? "Metin")
                            .font(Q.Font.micro)
                            .foregroundStyle(Q.textTertiary)
                        Text(body)
                            .font(Q.Font.caption.monospaced())
                            .foregroundStyle(Q.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous).fill(Q.surface))
                    }
                }
            }
        }
    }

    private func field(_ name: String, _ value: String, muted: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name)
                .font(Q.Font.micro)
                .foregroundStyle(Q.textTertiary)
                .frame(width: 54, alignment: .leading)
            Text(value)
                .font(Q.Font.caption)
                .foregroundStyle(muted ? Q.warning : Q.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}
#endif
