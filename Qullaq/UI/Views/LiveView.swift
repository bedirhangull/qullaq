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
        VStack(alignment: .leading, spacing: 10) {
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
                    .font(.system(size: 12))
                    .foregroundStyle(Q.textDim)
                Button("Ana sayfa") { viewModel.show(.home) }
                    .buttonStyle(GhostButtonStyle())
            }
        }
    }

    private func preparing(_ message: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            EarGlyph(size: 34, animating: true)
            Text(message)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Q.text)
            if case .downloading(let progress) = whisper.state {
                VStack(spacing: 6) {
                    ProgressView(value: progress)
                        .tint(Q.purple)
                        .frame(width: 260)
                    Text("Whisper modeli indiriliyor · %\(Int(progress * 100)) — ilk seferlik")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Q.textDim)
                }
            } else if whisper.state == .loading {
                Text("Model Neural Engine için hazırlanıyor (ilk açılışta biraz sürer)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Q.textDim)
            }
            Button("Vazgeç") { recorder.cancel() }
                .buttonStyle(GhostButtonStyle(compact: true))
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
            .buttonStyle(PurpleButtonStyle())

            Spacer()

            if confirmCancel {
                Text("Kayıt silinsin mi?")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Q.textDim)
                Button("Sil") { recorder.cancel() }
                    .buttonStyle(GhostButtonStyle(compact: true, tint: Q.danger))
                Button("Hayır") { confirmCancel = false }
                    .buttonStyle(GhostButtonStyle(compact: true))
            } else {
                Button("İptal") { confirmCancel = true }
                    .buttonStyle(GhostButtonStyle(compact: true))
            }
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 26))
                .foregroundStyle(Q.warning)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Q.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            HStack {
                Button("Tamam") {
                    recorder.dismissFailure()
                    viewModel.show(.home)
                }
                .buttonStyle(PurpleButtonStyle(compact: true))
                Button("Gizlilik ayarları") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(GhostButtonStyle(compact: true))
            }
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session?.title ?? "Toplantı")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    if let who = session?.calendarEvent?.attendeeSummary, !who.isEmpty {
                        Text("\(who) ile")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Q.textDim)
                    }
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Fmt.clock(Date().timeIntervalSince(transcriber.startedAt)))
                        .font(.system(size: 20, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Q.gradient)
                }
            }

            VStack(spacing: 5) {
                LevelMeter(label: names.me, level: transcriber.levels[.me] ?? 0, color: Q.speakerColor(.me))
                if session?.mode != .room {
                    LevelMeter(label: names.them, level: transcriber.levels[.them] ?? 0, color: Q.speakerColor(.them))
                }
            }

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if transcriber.segments.isEmpty {
                            HStack(spacing: 8) {
                                WaveformBars(level: max(transcriber.levels[.me] ?? 0, transcriber.levels[.them] ?? 0), bars: 5, height: 14)
                                Text("Dinliyorum… ilk cümleler birkaç saniye içinde düşer.")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Q.textDim)
                            }
                            .padding(.top, 6)
                        }
                        ForEach(transcriber.segments) { segment in
                            TranscriptLineView(segment: segment, names: names)
                                .id(segment.id)
                        }
                        if transcriber.pendingChunks > 0 {
                            HStack(spacing: 6) {
                                PurpleSpinner(size: 10)
                                Text("\(transcriber.pendingChunks) parça yazıya dökülüyor")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Q.textFaint)
                            }
                            .id("pending")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onChange(of: transcriber.segments.count) { _, _ in
                    if let last = transcriber.segments.last {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Q.card))
        }
    }
}

struct TranscriptLineView: View {
    let segment: TranscriptSegment
    let names: SpeakerNames

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Fmt.clock(segment.start))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(Q.textFaint)
                .frame(width: 38, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(segment.source == .me ? names.me : names.them)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(Q.speakerColor(segment.source))
                Text(segment.text)
                    .font(.system(size: 12))
                    .foregroundStyle(Q.text.opacity(0.92))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
