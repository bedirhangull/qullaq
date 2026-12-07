//
//  LiveView.swift
//  Qullaq
//
//  The live screen (design/QullaqPanel.dc.html, "Canlı ekran"): title with who and where, the
//  rolling timer, the two-lane waveform (Ben above, Karşı taraf below), the transcript growing
//  from the bottom under a fade, and a bottom bar with echo cancellation, İptal and Bitir.
//

import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.qullaq.app", category: "Recorder")

struct LiveView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var whisper = AppEnvironment.shared.whisper

    var body: some View {
        switch recorder.phase {
        case .preparing(let message):
            preparing(message)
        case .recording:
            if let transcriber = recorder.transcriber {
                RecordingBody(
                    transcriber: transcriber,
                    session: recorder.currentSession,
                    names: recorder.speakerNames(for: recorder.currentSession)
                )
            }
        case .failed(let message):
            failed(message)
        default:
            VStack(spacing: QTokens.Space.l) {
                Text("Şu an dinlemiyorum.")
                    .qText(QTokens.Typography.body)
                    .foregroundStyle(QTokens.Text.secondary)
                Button("Ana sayfa") { viewModel.show(.home) }
                    .buttonStyle(.qSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func preparing(_ message: String) -> some View {
        VStack(spacing: QTokens.Space.l) {
            Spacer()
            HStack(spacing: QTokens.Space.m) {
                QSpinner(size: QTokens.Size.spinnerLarge)
                Text(message)
                    .qText(QTokens.Typography.bodyStrong)
                    .foregroundStyle(QTokens.Text.primary)
                    .contentTransition(.opacity)
                    .animation(QTokens.Motion.fade, value: message)
            }
            Group {
                if case .downloading(let progress) = whisper.state {
                    VStack(spacing: QTokens.Space.m) {
                        QProgressLine(fraction: progress)
                            .frame(width: 240)
                        Text("Whisper modeli indiriliyor, yalnızca ilk sefer · %\(Int(progress * 100))")
                            .qText(QTokens.Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(QTokens.Text.muted)
                    }
                } else if whisper.state == .loading {
                    Text("Model Neural Engine için hazırlanıyor. İlk açılışta biraz sürer.")
                        .qText(QTokens.Typography.caption)
                        .foregroundStyle(QTokens.Text.muted)
                }
            }
            .transition(.opacity.animation(QTokens.Motion.fade))
            Button("Vazgeç") { recorder.cancel(trigger: .currentEvent(control: "Vazgeç")) }
                .buttonStyle(.qSecondarySmall)
                .padding(.top, QTokens.Space.xs)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: QTokens.Space.l) {
            Spacer()
            QIcon.close.image(size: QTokens.Size.iconLarge, weight: .bold)
                .foregroundStyle(QTokens.Palette.error)
                .frame(width: QTokens.Size.monogram, height: QTokens.Size.monogram)
                .background(Circle().fill(QTokens.Fill.errorMark))
            Text(message)
                .qText(QTokens.Typography.body)
                .foregroundStyle(QTokens.Text.reading)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            HStack(spacing: QTokens.Space.m) {
                Button("Tamam") {
                    recorder.dismissFailure()
                    viewModel.show(.home)
                }
                .buttonStyle(.qPrimary)
                Button("Gizlilik ayarları") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.qSecondary)
            }
            .padding(.top, QTokens.Space.xs)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Recording

/// Smoothed level histories for the two waveform lanes, sampled at 16 Hz.
@MainActor
private final class LiveLevels: ObservableObject {
    let me = QLevelHistory(count: QTokens.Size.liveWaveBars)
    let them = QLevelHistory(count: QTokens.Size.liveWaveBars)

    func sample(_ levels: [TranscriptSource: Float]) {
        me.push(levels[.me] ?? 0)
        them.push(levels[.them] ?? 0)
    }
}

private struct RecordingBody: View {
    @ObservedObject var transcriber: LiveTranscriber
    let session: MeetingSession?
    let names: SpeakerNames

    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @StateObject private var levels = LiveLevels()
    @State private var confirmCancel = false
    @State private var finish = FinishConfirmation()
    @StateObject private var typewriter = TypewriterState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tick = Timer.publish(every: 1.0 / 16, on: .main, in: .common).autoconnect()

    private var isRoom: Bool { session?.mode == .room }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            waveCard
                .padding(.top, QTokens.Space.lx)
            legend
                .padding(.top, QTokens.Space.ml)
            transcript
                .padding(.top, QTokens.Space.ml)
            bottomBar
        }
        .onReceive(tick) { _ in levels.sample(transcriber.levels) }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: QTokens.Space.xl) {
            VStack(alignment: .leading, spacing: QTokens.Space.xxs + 1) {
                Text(session?.title ?? "Toplantı")
                    .qText(QTokens.Typography.headline)
                    .foregroundStyle(QTokens.Text.primary)
                    .lineLimit(1)
                Text(Self.subtitle(event: session?.calendarEvent, room: isRoom))
                    .qText(QTokens.Typography.callout)
                    .foregroundStyle(QTokens.Text.meta)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            TimelineView(.periodic(from: transcriber.startedAt, by: 1)) { context in
                QTimerText(seconds: Int(context.date.timeIntervalSince(transcriber.startedAt)))
                    .foregroundStyle(QTokens.Text.primary)
            }
        }
    }

    /// "Sara ve Bedirhan · Google Meet", "Ortam kaydı · yalnızca mikrofon".
    static func subtitle(event: CalendarEventInfo?, room: Bool) -> String {
        if room { return "Ortam kaydı · yalnızca mikrofon" }
        let parts = [event?.attendeeSummary, MeetingPrompt.platform(of: event?.meetingURL)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "Mikrofon + sistem sesi" : parts.joined(separator: " · ")
    }

    // MARK: Waveform

    private var waveCard: some View {
        QDualWaveform(me: levels.me, them: levels.them)
            .frame(maxWidth: .infinity)
            .frame(height: QTokens.Size.liveWaveCard)
            .background(QCardBackground())
    }

    private var legend: some View {
        HStack(spacing: QTokens.Space.xl) {
            legendItem(color: QTokens.Palette.speakerMe, text: "\(names.me) · Mikrofon")
            if !isRoom {
                legendItem(color: QTokens.Palette.speakerThem, text: "Karşı taraf · Sistem sesi")
            }
            Spacer(minLength: QTokens.Space.m)
            HStack(spacing: QTokens.Space.xs + 1) {
                QIcon.lock.image(size: QTokens.Size.iconSmall)
                Text("Yerel · Whisper")
                    .qText(QTokens.Typography.monoMedium)
            }
            .foregroundStyle(QTokens.Text.tertiary)
            .help("Ses bu Mac'te yazıya dökülür; hiçbir yere gönderilmez.")
        }
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: QTokens.Space.s) {
            Circle().fill(color).frame(width: QTokens.Size.legendDot, height: QTokens.Size.legendDot)
            Text(text)
                .qText(QTokens.Typography.caption)
                .foregroundStyle(QTokens.Text.muted)
                .lineLimit(1)
        }
    }

    // MARK: Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    if transcriber.visibleSegments.isEmpty {
                        HStack(spacing: QTokens.Space.m) {
                            QCaret()
                            Text("Dinliyorum. İlk cümleler birkaç saniye içinde burada.")
                                .qText(QTokens.Typography.callout)
                                .foregroundStyle(QTokens.Text.tertiary)
                        }
                        .padding(.vertical, QTokens.Space.m)
                    }
                    ForEach(transcriber.visibleSegments) { segment in
                        LiveTranscriptLine(
                            segment: segment,
                            name: names.name(for: segment.source),
                            writing: segment.id == transcriber.visibleSegments.last?.id && transcriber.pendingChunks > 0,
                            visibleCharacters: typewriter.visible[segment.id]
                        )
                        .id(segment.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: QTokens.Size.transcriptFade)
                    Color.black
                }
            )
            .onChange(of: transcriber.visibleSegments.count) { _, _ in
                if let last = transcriber.visibleSegments.last {
                    withAnimation(QTokens.Motion.line) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            // Lines already on screen when the view appears (the panel reopening) show in full;
            // new ones are typed. Reduce Motion: no typing.
            .onAppear { typewriter.start(with: transcriber.visibleSegments) }
            .onChange(of: transcriber.visibleSegments) { _, segments in
                typewriter.update(segments, animate: !reduceMotion)
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: QTokens.Space.m) {
            Text("Yankı engelleme · \(echoLabel)")
                .qText(QTokens.Typography.caption)
                .foregroundStyle(QTokens.Text.section)
            Spacer(minLength: QTokens.Space.m)
            if confirmCancel {
                Text("Kayıt silinsin mi?")
                    .qText(QTokens.Typography.caption)
                    .foregroundStyle(QTokens.Text.muted)
                Button("Sil") { recorder.cancel(trigger: .currentEvent(control: "Sil")) }
                    .buttonStyle(.qDanger)
                    .focusable(false)
                Button("Vazgeç") { confirmCancel = false }
                    .buttonStyle(.qTertiary)
                    .focusable(false)
            } else {
                Button("İptal") {
                    finish.reset()
                    confirmCancel = true
                }
                .buttonStyle(.qTertiary)
                .focusable(false)
                finishButton
            }
        }
        .frame(height: QTokens.Size.liveBottomBar)
        .overlay(alignment: .top) { QRowSeparator() }
        .animation(QTokens.Motion.fade, value: confirmCancel)
        .animation(QTokens.Motion.fade, value: finish.armedAt)
        // Back to "Bitir" when the confirmation window passes without a second click.
        .task(id: finish.armedAt) {
            guard finish.armedAt != nil else { return }
            try? await Task.sleep(for: .seconds(finish.window))
            if finish.expire(at: Date()) { logger.info("Finish confirmation expired") }
        }
    }

    /// "Bitir" asks once ("Emin misin? Bitir"); only a second click within the window ends the
    /// recording, and a key press never does. No Return shortcut either: the panel can be key
    /// while the user types elsewhere.
    @ViewBuilder
    private var finishButton: some View {
        if finish.isArmed(at: Date()) {
            Button(action: tapFinish) {
                QIcon.stop.image(size: QTokens.Size.icon)
                Text("Emin misin? Bitir")
            }
            .buttonStyle(QConfirmButtonStyle(horizontalPadding: QTokens.Size.buttonPaddingWide))
            .focusable(false)
        } else {
            Button(action: tapFinish) {
                QIcon.stop.image(size: QTokens.Size.icon)
                Text("Bitir")
            }
            .buttonStyle(QPrimaryButtonStyle(horizontalPadding: QTokens.Size.buttonPaddingWide))
            .focusable(false)
        }
    }

    private func tapFinish() {
        let trigger = StopTrigger.currentEvent(control: "Bitir")
        switch finish.tap(at: Date(), kind: trigger.kind) {
        case .arm:
            logger.info("Finish armed: \(trigger.logMessage, privacy: .public)")
        case .finish:
            recorder.stop(trigger: trigger)
        case .ignore:
            logger.info("Finish ignored: \(trigger.logMessage, privacy: .public)")
        }
    }

    /// What the microphone actually uses: always "Kapalı" in a meeting (see
    /// `LiveTranscriber.wantsEchoCancellation`), "Açık" in a room recording when turned on.
    private var echoLabel: String {
        transcriber.echoCancellation ? "Açık" : "Kapalı"
    }
}

/// One transcript line: speaker and time in an 84 pt column, the text beside it. New lines rise
/// 6 pt out of a 4 pt blur and are typed out (`visibleCharacters`); the hidden rest is laid out
/// transparent, so the line takes its full height at once and the list keeps growing from the
/// bottom without jumps. The line still being written ends in a caret once it is fully typed.
private struct LiveTranscriptLine: View {
    let segment: TranscriptSegment
    let name: String
    let writing: Bool
    /// Characters typed so far; nil shows the whole text.
    var visibleCharacters: Int? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: QTokens.Space.ml) {
            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                Text(name)
                    .qText(QTokens.Typography.calloutStrong)
                    .foregroundStyle(segment.source == .me ? QTokens.Palette.speakerMe : QTokens.Palette.speakerThem)
                    .lineLimit(1)
                Text(Fmt.clock(segment.start))
                    .qText(QTokens.Typography.mono)
                    .foregroundStyle(QTokens.Text.timestamp)
            }
            .frame(width: QTokens.Size.transcriptNameColumn, alignment: .leading)
            HStack(alignment: .lastTextBaseline, spacing: QTokens.Space.xs) {
                typedText
                    .qText(QTokens.Typography.transcript)
                    .foregroundStyle(QTokens.Text.transcript)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(segment.text)
                if writing, visibleCharacters == nil { QCaret() }
            }
        }
        .padding(.vertical, QTokens.Space.m)
        .opacity(shown ? 1 : 0)
        .blur(radius: shown || reduceMotion ? 0 : QTokens.Motion.lineBlur)
        .offset(y: shown || reduceMotion ? 0 : QTokens.Motion.lineOffset)
        .onAppear {
            withAnimation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.line) { shown = true }
        }
    }

    private var typedText: Text {
        guard let count = visibleCharacters, count < segment.text.count else { return Text(segment.text) }
        let split = segment.text.index(segment.text.startIndex, offsetBy: max(0, count))
        return Text(segment.text[..<split]) + Text(segment.text[split...]).foregroundColor(.clear)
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
