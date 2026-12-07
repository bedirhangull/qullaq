<div align="center">
  <img src="docs/logo.png" width="128" height="128" alt="Qullaq pixel-art logo: a white pixel ear with sound waves on a purple gradient">
  <h1>Qullaq</h1>
  <p><b>An ear that lives in your MacBook's notch, listens to meetings locally and ties them to your Linear issues.</b></p>
</div>

---

Qullaq ("ear") is an AI meeting note taker that sits in the **MacBook notch** instead of a
window. It notices when a meeting starts, transcribes it **on your Mac with Whisper**, and when the
meeting ends it splits the transcript into chunks and pulls out the decisions, requirements, open
questions and action items that **relate to your Linear issues**, so you stay on top of your tasks.

## What it does

- **Lives in the notch.** Closed, it blends into the hardware notch; while recording, a red dot and a
  waveform sit left of the camera and the pixel ear with a timer right of it. Click or hover to open the
  panel. On a display without a notch, the ear lives in the menu bar instead.
- **Notices meetings.** When a calendar meeting starts, or another app turns the microphone on, the notch
  drops down with a greeting ("Selam 👋 Toplantıdaysan dinlemeye başlayabilirim" for Zoom, Teams, Webex,
  FaceTime, Slack or Google Meet; a softer line for other apps) that closes itself after 20 seconds.
- **Listens both ways.** *Listen to meeting*: microphone (**me**) + system audio (**them**, via a
  Core Audio process tap). *Listen to the room*: microphone only, for in-person meetings.
- **No doubled lines.** When the call plays through speakers the mic hears the other side too; mic
  lines that only repeat what system audio already has (±1.5 s) are dropped, and overlapping turns are
  ordered by time. Apple voice processing is never used in meeting mode (it silences the system audio
  tap); Settings → Whisper → Yankı engelleme "Açık" turns it on for room recordings only.
- **Local Whisper.** WhisperKit on Core ML, `large-v3 turbo` by default. Audio never leaves your Mac.
- **Cleaned-up transcript.** When the session ends, Claude fixes speech-to-text mistakes (names, issue
  identifiers, jargon, punctuation) without changing what was said; the raw Whisper text is kept too.
- **Context from Claude.** The transcript is chunked (map), each chunk is matched against your Linear
  issues, and the results are merged (reduce): a summary per issue with decisions, requirements, open
  questions, action items and quotes, suggestions for new issues, and every task from the conversation
  categorized (Bug / Feature / Araştırma / Takip / Toplantı / Diğer) with owner and quote.
- **Tasks to Notion.** The categorized tasks go to your team's Notion database automatically (can be
  turned off), once each, even if you reanalyze.
- **Writes back to Linear, only when you say so.** Add an issue's context as a comment, or open a
  suggested issue, with one click.

## Architecture

```
 ┌──────────────┬──────────────────────┬────────────────────────┐
 │ Calendar sync│  Claude login        │  Linear login          │   ← Settings / connections
 │ EventKit     │  Claude Code CLI     │  OAuth PKCE (loopback) │
 │              │  or API key          │  or personal API key   │
 └──────┬───────┴──────────┬───────────┴───────────┬────────────┘
        │                  │                       │
        ▼                  │                       │
 meeting detection         │                       │
 (calendar + microphone in use) ──▶ notch asks     │
        │                                          │
        ▼                                          │
 listen to input + output ──▶ SpeechChunker (VAD) ──▶ WhisperKit (local) ──▶ text
 (microphone = me, system audio = them)                                    │
 ["Listen to the room": microphone only]                                   │
        │                                                                  ▼
        ▼                                                       live transcript (notch)
   session ends
        │
        ▼
 drop mic echo, order turns (TranscriptMerger) ─▶ fix STT errors (TranscriptCleaner, Claude)
        │
        ▼
 chunk the transcript (TranscriptChunker)
        │
        ▼
 relate it to your issues (TaskContextExtractor, Claude map → reduce)
        │
        ▼
 context per issue ─▶ (you confirm) Linear comment / new issue
 categorized tasks ─▶ (automatic, once each) Notion database
```

| Folder | Contents |
| --- | --- |
| `Qullaq/App` | Entry point, `AppDelegate`, `AppEnvironment` (owns every service) |
| `Qullaq/Notch` | Notch panel, geometry, mouse tracking |
| `Qullaq/Theme` | Design tokens: surfaces, type, one accent color, motion |
| `Qullaq/Audio` | Microphone, system audio (Core Audio tap), microphone-in-use monitor |
| `Qullaq/Transcription` | VAD chunker, WhisperKit engine, model manager, live transcript |
| `Qullaq/Meeting` | Models, `MeetingRecorder` (state machine), meeting watcher |
| `Qullaq/Calendar` | EventKit service |
| `Qullaq/Integrations/Linear` | OAuth / personal key, GraphQL client |
| `Qullaq/Integrations/Claude` | Claude Code CLI and Claude API providers |
| `Qullaq/Integrations/Notion` | Notion client (API 2026-12-01), database schema plan, idempotent task sync |
| `Qullaq/Intelligence` | Transcript cleanup, chunking, issue-context and task extraction, Linear comment format |
| `Qullaq/Storage` | Session store, Keychain, settings |
| `Qullaq/UI` | Notch screens (home, live, processing, session, history, settings) and the pixel-art logo |

## Download

Grab **[Qullaq.dmg](../../releases/latest/download/Qullaq.dmg)** from the latest release, open it and
drag Qullaq into Applications (Apple Silicon, macOS 15+). Until builds are notarized, macOS blocks the
first launch: open **System Settings → Privacy & Security** and click **Open Anyway**. Every release
lists SHA-256 checksums; pre-release builds from `staging` are under [Releases](../../releases).

## Setup (development)

Requirements: Apple Silicon Mac, macOS 15+, Xcode 26, XcodeGen.

```bash
brew install xcodegen
git clone <this repository> qullaq && cd qullaq
cp Configs/Local.xcconfig.example Configs/Local.xcconfig   # fill in DEVELOPMENT_TEAM
make run        # xcodegen + Debug build + launch
```

Other commands: `make open` (open in Xcode), `make test`, `make release` (verified DMG + zip + checksums under build/dist),
`make logs`, `make reset-permissions`, `make icon`. See `make help` for all of them.

> `Configs/Local.xcconfig` is git-ignored. Without a team the app is signed ad hoc, and macOS asks for
> microphone / system audio permission again after every build.

### Permissions

| Permission | Why | When |
| --- | --- | --- |
| Microphone | Your voice (**me**) | First time you listen |
| System audio recording | The other side (**them**), via a Core Audio process tap | First *Listen to meeting* |
| Calendar | Meeting title, time and attendees | Settings → Calendar |

If permissions get mixed up: `make reset-permissions`.

### Claude login

Two options (Settings → Claude):

1. **Claude Code login (default).** Qullaq calls the official `claude` CLI and uses your existing Claude
   login. If you're not logged in, the *Log in* button opens `claude auth login` in Terminal. Calls run
   with `--safe-mode`, no MCP servers and no tools, so requests stay small.
2. **API key.** An Anthropic Console key is stored in the Keychain and requests go straight to
   `api.anthropic.com/v1/messages` (default model `claude-opus-5-5`, structured output).

### Notion

1. notion.so/profile/integrations → new **internal** integration in the team workspace, with the
   *Read content*, *Insert content* and *Update content* capabilities. Copy its token.
2. Open the team's task database → ••• → **Connections** → add the integration.
3. Qullaq → Settings → Notion: paste the token (stored in the Keychain, shown masked) and the database
   link or ID, then *Kontrol et* (read-only).

Qullaq writes these properties and adds any that are missing (it never changes one that exists with
another type; it stops with an error instead): the database's own title property (task title),
**Kategori** (select), **Sahip** (text), **Durum** (select, *Yapılacak*), **Toplantı** (text),
**Tarih** (date), **Alıntı** (text, ≤ 200 characters), **Linear** (URL), **Qullaq Key** (text, used
to never create the same task twice).

### Linear login

- **OAuth (recommended):** Linear → Settings → API → *OAuth applications* → new application.
  - Callback URL: `http://localhost:53682/callback`
  - Scopes: `read`, `comments:create`, `issues:create`
  - Paste the client ID into Qullaq → Settings → Linear (PKCE is used; a client secret, if needed, is
    stored in the Keychain).
- **Personal API key:** Linear → Settings → API → *Personal API keys*. Good for a quick try.

Qullaq also adds the active issues of Linear users whose emails match the meeting's attendees to the
candidate list (a meeting with a teammate → that teammate's issues). You can turn this off in Settings.

## The logo

The app icon is 16-bit pixel art: a 32×32 grid with a white pixel ear and sound waves on a stair-stepped
squircle, filled with a dithered linear purple gradient. `scripts/make-icon.swift` draws it and
`make icon` regenerates every AppIcon size. Inside the app, the same ear (in the logo gradient) and a white
pixel "qullaq" wordmark are drawn as SwiftUI shapes (`Qullaq/UI/Components/PixelArt.swift`); the rest of
the UI stays calm and black, with color only for status.

## Privacy

- Audio **never** leaves your Mac; Whisper runs locally and no audio file is kept.
- Only **text** goes to Claude (the transcript, the meeting title and attendees, issue titles and summaries).
- When Notion is set up, each task is sent to your team's Notion database **automatically** after the
  analysis: task title, category, owner, a short quote (≤ 200 characters), the meeting title and date,
  the related Linear issue link and a Qullaq key. Turn this off in Settings → Notion → *Görevleri
  otomatik gönder*; you can still send a session's tasks by hand. Existing Notion pages are never
  edited or deleted.
- Sessions are stored as JSON + Markdown under `~/Library/Application Support/Qullaq/Sessions`.
- Tokens and keys live in the macOS Keychain (`com.qullaq.app`).
- Nothing is written to Linear on its own; every comment or issue needs your click.
- Getting the attendees' consent before recording a meeting is your responsibility.

## CI/CD

`feature/* → staging → main`. CI builds and tests every PR and push, then packages a Release build
as a DMG (custom window, Applications link, volume icon), mounts it to verify the signed app inside and
uploads it with checksums. The Release workflow publishes that exact artifact: a green `staging` updates a
rolling **prerelease**, a green `main` publishes a versioned **release** with `Qullaq.dmg` attached.
Details, signing secrets and branch protection: [docs/BRANCHING.md](docs/BRANCHING.md).

## Developing with Claude Code

The repo is ready for Claude Code: [`CLAUDE.md`](CLAUDE.md) plus project skills under `.claude/skills/`
(`qullaq-build-run`, `qullaq-notch-ui`, `qullaq-audio-pipeline`, `qullaq-linear-context`,
`qullaq-release`).

## License and third-party code

The project's own license hasn't been chosen yet; until then, all rights are reserved.

Third-party code and its licenses are listed in [NOTICE](NOTICE) and under [third_party/](third_party/).
