---
name: qullaq-audio-pipeline
description: Work on Qullaq's capture → Whisper pipeline — microphone and Core Audio system-audio tap, the energy-VAD SpeechChunker, WhisperKit models and live transcript segments. Use when transcription is missing, silent, duplicated, slow or hallucinating, when changing Whisper models or languages, or when touching Qullaq/Audio or Qullaq/Transcription.
---

# Audio → transcript pipeline

```
MicrophoneCapture (AVAudioEngine input tap)      ─┐  source = .me   ("Ben")
SystemAudioCapture (Core Audio process tap)      ─┤  source = .them ("Karşı taraf"), only in CaptureMode.meeting
        │ AudioResampler → 16 kHz mono Float32    │
        ▼                                          │
SpeechChunker (one per source, 10 ms energy frames)  cuts at ≥0.7 s silence after ≥2 s speech, or at ~28 s
        │  clock = samples, re-aligned to the buffer host time (gaps > 0.25 s skipped)
        ▼
LiveTranscriber — serial queue of AudioChunks → WhisperEngine (actor) → [WhisperPiece]
        ▼
TranscriptSegment(source, start, end, text)  (times = seconds since session start)
        ▼
stop: rawSegments = Whisper output; segments = TranscriptMerger.merge (echo dropped, time-ordered)
        ▼
TranscriptCleaner (Claude, edits only) → segments corrected → analysis
```

Files: `Qullaq/Audio/*`, `Qullaq/Transcription/*`, orchestration in `Qullaq/Meeting/MeetingRecorder.swift`.

## Key facts

- **Speaker labels come from the source**, not diarization: mic = me, system audio = them.
  Laptop speakers leak "them" into the mic → duplicate lines. Two defenses:
  1. Apple voice processing is **never on in `.meeting` mode**: with it on, the Core Audio process tap
     delivers no audio at all (measured 2026-12-03: the system lane silent with Açık and with Otomatik on
     speakers, fine with it off) — see `LiveTranscriber.wantsEchoCancellation`. `AppSettings.echoMode`
     "Açık" turns it on for `.room` recordings only; Otomatik and Kapalı keep it off. The mic then
     reports 48 kHz × 9 channels (downmixed by `AudioResampler`). Voice processing flips post
     `AVAudioEngineConfigurationChange`: the handler ignores it while the engine runs and backs off after
     5 restarts in 10 s — keep both guards or it loops. (`EchoPolicy` / `OutputRouteMonitor` still
     detect speakers vs headphones but no longer drive voice processing.)
  2. `TranscriptMerger.droppingEcho`: a `.me` segment of ≥3 words whose words are ≥60 % contained in
     `.them` speech within ±1.5 s is dropped (Turkish-folded tokens, `ı`→`i`). Applied at stop, in the
     chunker and in the live view (`visibleSegments`); `rawSegments` keeps everything.
- **System audio** uses `CATapDescription(stereoGlobalTapButExcludeProcesses:)` (Qullaq's own process
  excluded) + a private aggregate device whose main sub-device is the default output; IO via
  `AudioDeviceCreateIOProcIDWithBlock`. Copy/convert samples inside the IO block — the buffer list is reused.
  Default output change (AirPods connect) → capture restarts. Captures pass the buffer host time
  (`AVAudioTime.hostTime` / `inInputTime.mHostTime`) so a restart gap or a late start does not shift
  that source's timeline against the other (`SpeechChunker.append(_:at:)`, `SessionClock`).
- Permission for the tap is prompted on first creation (`NSAudioCaptureUsageDescription`). **Denied =
  silence, no error.** If "them" never appears: check System Settings → Privacy → Screen & System
  Audio Recording, then `make reset-permissions`.
- `MicActivityMonitor` watches `kAudioDevicePropertyDeviceIsRunningSomewhere` on the default input and
  the process list (`kAudioProcessPropertyIsRunningInput`) to name the app using the mic — this feeds
  "meete girdim" detection in `MeetingWatcher`.

## Whisper

- Engine: WhisperKit (`argmaxinc/WhisperKit`, product `WhisperKit`). Default model
  `large-v3-v20240930_turbo` (best macOS speed/accuracy); lighter: `large-v3-v20240930_626MB`, `small`, `base`.
- Models download from `argmaxinc/whisperkit-coreml` into `~/Library/Application Support/Qullaq/Models`
  via `WhisperKit.download(variant:downloadBase:progressCallback:)`, then load with
  `WhisperKitConfig(modelFolder:..., download: false)`. First load also compiles for the ANE (slow once).
  `WhisperModelManager.state` drives the UI.
- Decoding: `language` from `AppSettings.whisperLanguage` (nil → detect), `skipSpecialTokens: true`,
  `withoutTimestamps: false`. A vocabulary prompt (meeting title, attendee names, Linear issue
  identifiers/titles) goes in via `promptTokens` filtered `< tokenizer.specialTokens.specialTokenBegin`.
- Hallucination guard: drop segments with high `noSpeechProb` and known silence phrases
  ("Altyazı M.K.", "İzlediğiniz için teşekkürler", "Thanks for watching"). Never send all-silence chunks.
- Throughput: if Whisper is slower than real time the queue grows (`LiveTranscriber.pendingChunks`);
  `finish()` drains it before analysis — the UI shows "Kalan ses yazıya dökülüyor".

## Debugging recipes

```bash
make logs                                   # look for capture start/stop, chunk sizes, whisper timings
log show --last 10m --predicate 'subsystem == "com.qullaq.app" AND category == "Audio"'
```

- Test the chunker without audio hardware: feed synthetic `[Float]` (sine bursts + zeros at 16 kHz)
  into `SpeechChunker` in `QullaqTests` and assert cut points.
- Test Whisper offline: the WhisperKit CLI (`swift run argmax-cli transcribe --model large-v3-v20240930_turbo
  --audio-path sample.wav`) from a WhisperKit checkout reproduces model issues outside the app.
- Level meters (`LiveTranscriber.levels`) at 0 for `.them` while audio plays → tap permission or
  wrong output device; at 0 for `.me` → mic permission or input device.

## Don'ts

- Don't run AVAudioConverter work or Whisper on the main actor.
- Don't persist raw audio by default (privacy promise in README).
- Don't reuse `AudioBufferList` memory after the IO block returns.
