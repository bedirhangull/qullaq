//
//  LiveView.swift
//  Qullaq
//
//  Live transcript while listening.
//

import SwiftUI

struct LiveView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var whisper = AppEnvironment.shared.whisper
    @State private var confirmCancel = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch recorder.phase {
            case .preparing(let message):
                preparing(message)
            case .recording:
                if let transcriber = recorder.transcriber {
                    RecordingBody(transcriber: transcriber, session: recorder.currentSession, names: recorder.speakerNames(for: recorder.currentSession))
                }
                controls
            case .failed(let message):
                failed(message)
            default:
                Text("Şu an dinlemiyorum.")
                    .font(Q.Font.body)
                    .foregroundStyle(Q.textSecondary)
                Button("Ana sayfa") { viewModel.show(.home) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func preparing(_ message: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            HStack(spacing: 8) {
                Spinner(size: 13)
                Text(message)
                    .font(Q.Font.headline)
                    .foregroundStyle(Q.text)
                    .contentTransition(.opacity)
                    .animation(Q.enter, value: message)
            }
            Group {
                if case .downloading(let progress) = whisper.state {
                    VStack(spacing: 8) {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(Q.text)
                            .frame(width: 240)
                        HStack(spacing: 4) {
                            Text("Whisper modeli indiriliyor, yalnızca ilk sefer")
                                .font(Q.Font.caption)
                                .foregroundStyle(Q.textSecondary)
                            Text("%\(Int(progress * 100))")
                                .font(Q.Font.numbers)
                                .foregroundStyle(Q.text)
                        }
                    }
                } else if whisper.state == .loading {
                    Text("Model Neural Engine için hazırlanıyor. İlk açılışta biraz sürer.")
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                }
            }
            .transition(.opacity.animation(Q.enter))
            Button("Vazgeç") { recorder.cancel() }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button {
                recorder.stop()
            } label: {
                Label("Bitir ve analiz et", systemImage: "stop.fill")
            }
            .buttonStyle(PrimaryButtonStyle())

            Spacer()

            Group {
                if confirmCancel {
                    HStack(spacing: 8) {
                        Text("Kayıt silinsin mi?")
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textSecondary)
                        Button("Sil") { recorder.cancel() }
                            .buttonStyle(SecondaryButtonStyle(compact: true, tint: Q.danger))
                        Button("Vazgeç") { confirmCancel = false }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                    }
                } else {
                    Button("İptal") { confirmCancel = true }
                        .buttonStyle(PlainTextButtonStyle())
                }
            }
            .transition(.opacity)
            .animation(Q.enter, value: confirmCancel)
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(Q.warning)
            Text(message)
                .font(Q.Font.body)
                .foregroundStyle(Q.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            HStack(spacing: 8) {
                Button("Tamam") {
                    recorder.dismissFailure()
                    viewModel.show(.home)
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                Button("Gizlilik ayarları") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct RecordingBody: View {
    @ObservedObject var transcriber: LiveTranscriber
    let session: MeetingSession?
    let names: SpeakerNames

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            VStack(spacing: 7) {
                LevelMeter(label: names.me, level: transcriber.levels[.me] ?? 0)
                if session?.mode != .room {
                    LevelMeter(label: names.them, level: transcriber.levels[.them] ?? 0)
                }
            }

            Rectangle()
                .fill(Q.hairline)
                .frame(height: 1)

            transcript
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                RecordingDot(size: 7)
                Text("Dinliyor")
                    .font(Q.Font.captionStrong)
                    .foregroundStyle(Q.textSecondary)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Fmt.clock(Date().timeIntervalSince(transcriber.startedAt)))
                        .font(Q.Font.numbers)
                        .foregroundStyle(Q.textSecondary)
                }
            }
            Text(session?.title ?? "Toplantı")
                .font(Q.Font.title)
                .foregroundStyle(Q.text)
                .lineLimit(1)
            if let who = session?.calendarEvent?.attendeeSummary, !who.isEmpty {
                Text("\(who) ile")
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if transcriber.visibleSegments.isEmpty {
                        HStack(spacing: 8) {
                            WaveformBars(level: max(transcriber.levels[.me] ?? 0, transcriber.levels[.them] ?? 0), bars: 4, height: 12, color: Q.textSecondary)
                            Text("Dinliyorum. İlk cümleler birkaç saniye içinde burada.")
                                .font(Q.Font.caption)
                                .foregroundStyle(Q.textTertiary)
                        }
                        .padding(.top, 2)
                    }
                    ForEach(transcriber.visibleSegments) { segment in
                        TranscriptLineView(segment: segment, names: names)
                            .id(segment.id)
                            .transition(.opacity.animation(Q.enter))
                    }
                    if transcriber.pendingChunks > 0 {
                        HStack(spacing: 6) {
                            Spinner(size: 10, color: Q.textTertiary)
                            Text("\(transcriber.pendingChunks) parça yazıya dökülüyor")
                                .font(Q.Font.micro)
                                .foregroundStyle(Q.textTertiary)
                        }
                        .id("pending")
                        .transition(.opacity.animation(Q.enter))
                    }
                }
                .padding(.vertical, 2)
            }
            .onChange(of: transcriber.visibleSegments.count) { _, _ in
                if let last = transcriber.visibleSegments.last {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }
}

struct TranscriptLineView: View {
    let segment: TranscriptSegment
    let names: SpeakerNames

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Fmt.clock(segment.start))
                .font(Q.Font.micro.monospacedDigit())
                .foregroundStyle(Q.textTertiary)
                .frame(width: 38, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(segment.source == .me ? names.me : names.them)
                    .font(Q.Font.captionStrong)
                    .foregroundStyle(Q.speakerColor(segment.source))
                Text(segment.text)
                    .font(Q.Font.body)
                    .foregroundStyle(Q.text)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
