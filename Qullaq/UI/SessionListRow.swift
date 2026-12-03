//
//  SessionListRow.swift
//  Qullaq
//
//  One meeting in a list (home's recent meetings, history), as the spec's history row draws it:
//  time column, title over "who · how long", a status dot with a word, and a chevron.
//

import SwiftUI

struct SessionListRow: View {
    let session: MeetingSession
    let action: () -> Void

    var body: some View {
        let status = Status.of(session)
        Button(action: action) {
            HStack(spacing: QTokens.Space.l) {
                Text(Self.timeLabel(session.startedAt))
                    .qText(QTokens.Typography.monoMedium)
                    .foregroundStyle(QTokens.Text.tertiary)
                    .frame(width: QTokens.Size.historyTimeColumn, alignment: .leading)
                VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                    Text(session.title)
                        .qText(QTokens.Typography.bodyMedium)
                        .foregroundStyle(QTokens.Text.primary)
                        .lineLimit(1)
                    Text(Self.meta(session))
                        .qText(QTokens.Typography.callout)
                        .foregroundStyle(QTokens.Text.meta)
                        .lineLimit(1)
                }
                Spacer(minLength: QTokens.Space.m)
                HStack(spacing: QTokens.Space.s) {
                    Circle().fill(status.kind.dot).frame(width: QTokens.Size.legendDot, height: QTokens.Size.legendDot)
                    Text(status.text)
                        .qText(QTokens.Typography.caption)
                        .foregroundStyle(status.kind.text)
                }
                .fixedSize()
                QIcon.chevronRight.image(size: QTokens.Size.icon)
                    .foregroundStyle(QTokens.Text.chevron)
            }
        }
        .buttonStyle(.qRow)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pure parts (tested)

    struct Status: Equatable {
        enum Kind: Equatable {
            case ok, error, muted, live

            var dot: Color {
                switch self {
                case .ok: return QTokens.Palette.success
                case .error: return QTokens.Palette.error
                case .muted: return QTokens.Text.chevron
                case .live: return QTokens.Palette.primaryLight
                }
            }

            var text: Color {
                switch self {
                case .ok: return QTokens.Text.muted
                case .error: return QTokens.Palette.error
                case .muted: return QTokens.Text.meta
                case .live: return QTokens.Palette.speakerMe
                }
            }
        }

        let text: String
        let kind: Kind

        static func of(_ session: MeetingSession) -> Status {
            switch session.status {
            case .recording: return Status(text: "Kayıtta", kind: .live)
            case .transcribing, .analyzing: return Status(text: "İşleniyor", kind: .live)
            case .failed: return Status(text: "Hata", kind: .error)
            case .done:
                if session.notionError != nil { return Status(text: "Gönderilemedi", kind: .error) }
                let tasks = session.analysis?.tasks?.count ?? session.analysis?.taskContexts.count ?? 0
                return tasks > 0 ? Status(text: "\(tasks) task", kind: .ok) : Status(text: "Not", kind: .muted)
            }
        }
    }

    /// "Sara ve Mert · 42 dk"; without attendees the kind of recording, unless the title
    /// already says it ("Ortam kaydı" / "Ortam kaydı · 1 dk" would repeat).
    static func meta(_ session: MeetingSession) -> String {
        let duration = Fmt.duration(session.duration)
        let who = session.calendarEvent?.attendeeSummary ?? ""
        if !who.isEmpty { return "\(who) · \(duration)" }
        let kind = session.mode == .room ? "Ortam kaydı" : "Toplantı"
        return session.title == kind ? duration : "\(kind) · \(duration)"
    }

    /// "14:02" today, "03.12" on other days.
    static func timeLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "HH:mm" : "dd.MM"
        return formatter.string(from: date)
    }
}
