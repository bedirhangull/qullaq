# Qullaq — notes for Claude Code

Qullaq is a macOS notch app (SwiftUI + AppKit, macOS 15+, Apple Silicon): it detects meetings, transcribes
mic ("Ben") + system audio ("Karşı taraf") locally with WhisperKit, then asks Claude to relate the
transcript to the user's Linear issues. UI copy is Turkish; code, comments and commit messages are English.

## Build / run / test

```bash
make project            # xcodegen generate (Qullaq.xcodeproj is generated from project.yml)
make run                # Debug build into build/DerivedData and launch
make test               # scripts/ci-build.sh test — exactly what CI runs
make logs               # log stream for subsystem com.qullaq.app
make reset-permissions  # tccutil reset Microphone / AudioCapture / Calendar
```

- Edit `project.yml`, never the generated `.xcodeproj` by hand; re-run `make project` after adding files and commit the
  regenerated project (it carries `Package.resolved`, which pins WhisperKit).
- The repo is indexed by CodeGraph (`.codegraph/`, git-ignored): run `codegraph init` once after cloning, then prefer
  `codegraph explore "<symbol or question>"` over grep for finding code and call paths.
- Signing: `Configs/Base.xcconfig` is ad-hoc; `Configs/Local.xcconfig` (git-ignored) sets
  `DEVELOPMENT_TEAM`. Never commit `Configs/Local.xcconfig`, tokens or API keys.
- Skills in `.claude/skills/` hold the details: `qullaq-build-run`, `qullaq-notch-ui`,
  `qullaq-audio-pipeline`, `qullaq-linear-context`, `qullaq-release`.

## Map

| Path | What lives there |
| --- | --- |
| `Qullaq/App` | `QullaqApp`, `AppDelegate`, `AppEnvironment` (owns every long-lived service), `WindowManager`, `ScreenObserver` |
| `Qullaq/Notch` | `NotchPanel`, `NotchWindowController`, `NotchViewModel` (+ `NotchContent`, `NotchRouter`), `NotchGeometry`, `NotchShape`, `ScreenSelector`, `EventMonitors` |
| `Qullaq/Theme` | `Q` design tokens: surfaces, text opacities, one soft accent (`Q.accent`), `Q.recording`, `Q.Font`, motion (`Q.open`/`close`/`enter`/`exit`/`press`) |
| `Qullaq/Audio` | `MicrophoneCapture`, `SystemAudioCapture` (Core Audio process tap), `AudioResampler` (→16 kHz mono), `MicActivityMonitor` |
| `Qullaq/Transcription` | `SpeechChunker` (energy VAD), `WhisperEngine` (actor), `WhisperModelManager`, `LiveTranscriber` |
| `Qullaq/Meeting` | `Models.swift` (all Codable value types), `MeetingRecorder` (state machine), `MeetingWatcher` (calendar + mic triggers) |
| `Qullaq/Calendar` | `CalendarService` (EventKit) |
| `Qullaq/Integrations/Linear` | `LinearService` (OAuth PKCE loopback on :53682 / personal key, GraphQL) |
| `Qullaq/Integrations/Claude` | `ClaudeService` (Claude Code CLI or Messages API, structured JSON) |
| `Qullaq/Intelligence` | `TranscriptChunker`, `TaskContextExtractor` (map → reduce), `LinearCommentFormatter`, `TranscriptFormatter` |
| `Qullaq/Storage` | `SessionStore` (JSON + Markdown in Application Support/Qullaq/Sessions), `Keychain`, `AppSettings` |
| `Qullaq/UI` | `NotchRootView` + screens in `UI/Views`, reusable bits in `UI/Components` (pixel-art ear + wordmark in `PixelArt.swift`; the ear rows match `scripts/make-icon.swift`, change both together) |
| `QullaqTests` | XCTest unit tests (chunkers, parsing, formatters) |

## Conventions

- Swift 5 language mode (`SWIFT_VERSION = 5.0`). Services that touch UI state are `@MainActor final class ... : ObservableObject`;
  heavy work (Whisper, audio conversion) runs off the main actor (`actor WhisperEngine`, capture callbacks on background queues).
- Services are created once in `AppEnvironment.shared`; views reach them through it — don't instantiate a second copy.
- The notch opens programmatically only through `NotchRouter.shared.open(_:reason:)`.
- Colors, springs and spacing come from `Q` in `Qullaq/Theme/QullaqTheme.swift`; no ad-hoc hex values in views.
  The look is calm and black (Dynamic Island style): hierarchy from type and white opacity, `Q.accent` only for
  selected/branded things, red only for recording, no gradients except the pixel logo. See the `qullaq-notch-ui` skill.
- User-facing strings are Turkish ("Toplantıyı dinle", "Ortamı dinle", "Bitir").
- Secrets only in Keychain (`KeychainAccount`), preferences only in `AppSettings`.
- Nothing is written to Linear without an explicit click. Tests and prompt experiments must never call
  `postComment` / `createIssue` against a real workspace.
- Claude calls default to `claude-opus-5-5`. In Claude Code mode always pass
  `--safe-mode --strict-mcp-config --disable-slash-commands --tools "" --no-session-persistence`
  (without them one call loads ~650k tokens of user config).
- Files under `Qullaq/Notch`, `App/WindowManager.swift`, `App/ScreenObserver.swift` and parts of
  `App/AppDelegate.swift` / `UI/NotchRootView.swift` are adapted from Claude Island (Apache-2.0):
  keep their attribution header and update `NOTICE` when adding adapted code. Notchi is GPL-3.0 — never copy from it.

## Branches

`feature/*` → PR to `staging` → PR `staging` → `main`. CI (`.github/workflows/ci.yml`) builds + tests every PR/push;
`.github/workflows/release.yml` publishes the rolling `staging` prerelease and versioned `main` releases after CI passes.
See `docs/BRANCHING.md`.
