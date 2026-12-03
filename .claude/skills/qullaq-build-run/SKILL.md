---
name: qullaq-build-run
description: Build, launch, test and debug the Qullaq macOS notch app. Use when asked to run, start, screenshot or verify Qullaq, when a build or test fails, when the app doesn't appear in the notch, or when microphone / system-audio / calendar permissions misbehave.
---

# Build and run Qullaq

Qullaq is an `LSUIElement` app: no Dock icon, no main window. It shows up as a black notch overlay
on the built-in display (a notch-sized black pill on displays without a notch). A boot animation
opens and closes the panel once ~0.3 s after launch — that is the "it started" signal.

## Commands (repo root)

| Goal | Command |
| --- | --- |
| Generate project | `make project` (XcodeGen from `project.yml`; run after adding/removing files) |
| Build + launch | `make run` (Debug, `build/DerivedData`, quits a running copy first) |
| Unit tests (= CI) | `make test` → `scripts/ci-build.sh test` |
| Release artifacts | `make release` → `build/dist/Qullaq.{zip,dmg}` |
| Logs | `make logs` (unified log, subsystem `com.qullaq.app`) |
| Quit | `make stop` |

The built app: `build/DerivedData/Build/Products/Debug/Qullaq.app`.
Launch manually with `open <that path>`; quit with `pkill -x Qullaq`.

## Verify it is running

```bash
pgrep -lx Qullaq                              # process alive
log show --last 2m --predicate 'subsystem == "com.qullaq.app"' --style compact
screencapture -x -R0,0,1800,120 /tmp/qullaq-notch.png   # top strip of the main display
```

To see the opened panel, click the notch or hover ~0.7 s (`AppSettings.openOnHover`).
Programmatically the panel opens only through `NotchRouter.shared.open(...)`.

## Signing and permissions (TCC)

- `Configs/Base.xcconfig` signs ad-hoc. macOS keys TCC grants to the code signature, so ad-hoc
  rebuilds **re-prompt** for microphone and system-audio access every time.
  Fix: `cp Configs/Local.xcconfig.example Configs/Local.xcconfig` and set `DEVELOPMENT_TEAM`
  (`security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject` → `OU=`).
- Stuck or denied permissions: `make reset-permissions` (resets Microphone, AudioCapture, Calendar
  for `com.qullaq.app`), then relaunch and trigger the feature again.
- System audio = Core Audio process tap. Its permission prompt appears the first time a tap is
  created (first "Toplantıyı dinle"). Denied → the tap delivers silence, no error. Check
  System Settings → Privacy & Security → Screen & System Audio Recording → "System Audio Recording Only".
- Calendar: `NSCalendarsFullAccessUsageDescription`; requested from Settings → Takvim.
- Info.plist keys and entitlements are generated from `project.yml` (`info.properties`,
  `entitlements.properties`). Don't hand-edit `Qullaq/Resources/Info.plist`.

## Common failures

| Symptom | Cause / fix |
| --- | --- |
| `xcodegen: command not found` | `brew install xcodegen` |
| "No such module 'WhisperKit'" | Package not resolved: `make project` then build again; delete `build/SourcePackages` if corrupt |
| "Signing requires a development team" | Create `Configs/Local.xcconfig` or build with `CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=` |
| App launches but nothing in the notch | Another copy running (single-instance check) → `make stop`; or the panel is on another screen (Settings → Ekran) |
| Notch panel ignores clicks | Closed state is click-through by design; the global mouse monitor opens it. Accessibility permission is *not* needed |
| Whisper stuck at "İndiriliyor" | First model download is ~600 MB from Hugging Face; check network, model folder in `~/Library/Application Support/Qullaq/Models` |

## CI parity

CI runs `scripts/ci-build.sh test` on `macos-26` with ad-hoc signing. If CI fails but local passes,
run the script locally with `Configs/Local.xcconfig` moved aside.
