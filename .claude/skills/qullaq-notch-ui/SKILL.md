---
name: qullaq-notch-ui
description: Design and build Qullaq's notch UI — the calm black theme, closed/opened notch states, panel sizes, animations and new screens. Use when adding or changing any view under Qullaq/UI, the notch panel behaviour in Qullaq/Notch, or colors and motion.
---

# Qullaq notch UI

## Pieces

| File | Role |
| --- | --- |
| `Qullaq/Theme/QullaqTheme.swift` | `Q` tokens — the only source of colors and springs |
| `Qullaq/Notch/NotchViewModel.swift` | `NotchStatus` (closed/opened), `NotchContent` (which screen), `openedSize`, `closedExpansion`, mouse handling; `NotchRouter` |
| `Qullaq/Notch/NotchWindowController.swift` | Full-width transparent `NotchPanel` (760 pt tall) + `PassThroughHostingView` hit-test rect |
| `Qullaq/Notch/NotchShape.swift` | Hardware-notch silhouette (top radius 6/19, bottom 14/24 closed/opened) |
| `Qullaq/UI/NotchRootView.swift` | Shape, background, header row, switch over `NotchContent` |
| `Qullaq/UI/Views/*View.swift` | Screens: home, live, processing, session detail, history, settings |
| `Qullaq/UI/Components` | `Components.swift` (buttons, chips, cards, recording dot, spinner, waveform), the pixel logo is `QPixelLogo` in `Qullaq/DesignSystem/QPixelLogo.swift` (static everywhere) |

## Visual rules

The user rejected the first, heavily purple UI ("çok mor, çok kötü"). The look is Dynamic Island /
macOS HUD: calm, black, type-driven.

- **Closed notch is pure black** so it merges with the camera housing. Activity shows as small "ears":
  recording = `RecordingDot` (red, `Q.recording`) + waveform left, breathing pixel ear + timer right;
  preparing / analyzing = pixel ear + `Spinner`; done = `Q.success` check; prompt = tiny accent dot left,
  breathing ear right. The ear always sits right of the camera when Qullaq listens or wants to.
- **No notch** (`!viewModel.hasPhysicalNotch`): the closed panel is hidden and takes no hover/clicks;
  `StatusItemController` shows the ear in the menu bar (`Q.statusIcon` #9418ED, full-color, not a
  template; blinks while listening). Its click toggles the panel; `StatusItemController.owns(event)`
  keeps the outside-click monitor from closing what the item just opened.
- **Greeting** (`NotchContent.greeting`, 460×170, `GreetingView`): opened by `MeetingWatcher` with
  `.notification` (no focus steal). Listening ear with sound arcs, warm or soft headline, "Şimdi değil"
  + "Dinle", a hairline countdown; closes after `MeetingPrompt.duration` (20 s) only if still shown
  (`NotchRouter.close(ifShowing:)`).
  Set `viewModel.closedExpansion` to the ear width so hover/click hit-testing matches what is drawn.
- **Opened panel**: pure black, no glow, no colored border; a soft black shadow only. Hierarchy comes
  from type and white opacity: `Q.text`, `Q.textSecondary`, `Q.textTertiary`; surfaces `Q.surface` /
  `Q.surfaceHover`; separators `Q.hairline`.
- **Color is rare.** `Q.accent` (soft violet) only for the selected/branded thing (logo, issue
  identifiers, links, focus). `Q.recording` red means recording and nothing else. Status uses a small
  dot (`Chip(text:dot:)`), never a colored card or banner. No gradients except the pixel logo
  (`Q.logoGradient`), no `.shadow` glows, no `design: .rounded`, no uppercase eyebrows.
- Buttons: one `PrimaryButtonStyle` (white capsule, black label) per screen; everything else
  `SecondaryButtonStyle` (tint `Q.danger` for destructive) or `PlainTextButtonStyle`; tappable rows use
  `PressScaleStyle`. Speakers: `Q.speakerColor(.me)` = white, `.them` = accent.
- Typography: `Q.Font` tokens (SF Pro): title 15 semibold, headline 13 semibold, body 12.5, captions 11,
  `Q.Font.numbers` (monospaced digits) for timers and percentages.
- Copy is Turkish, short, sentence case: "Toplantıyı dinle", "Ortamı dinle", "Bitir", "Linear'a ekle".
- Never place hex literals in views; add a token to `Q` instead.

## Motion

- Panel open: `Q.open` (spring 0.36 / 0.86). Close: `Q.close` (0.3 / 1.0, no overshoot).
  Content materializes with scale 0.96 from the top + opacity (`Q.enter`, strong ease-out 0.24 s) and
  leaves with a quick fade (`Q.exit`). Screen swaps inside the panel cross-fade while the panel resizes.
- Press feedback 0.97 scale with `Q.press`; hover is a background/opacity change with `Q.hover`.
- Only `RecordingDot`, `Spinner`, `WaveformBars` and the prompt ear loop. No stagger on transcript rows,
  never scale from 0, no bounce except the tiny "session ready" nudge.
- Honor `@Environment(\.accessibilityReduceMotion)`: opacity-only transitions, no press scale, static
  recording dot, still waveform.

## Geometry

- `NotchGeometry` works in **screen** coordinates (origin bottom-left); the hosting view's hit-test
  rect is in **window** coordinates. Keep `openedSize` (view model) and the drawn panel identical, or
  clicks near the edges fall through / get swallowed.
- Window height is 760 pt; keep every `openedSize.height` ≤ 740.
- Clicking outside an opened panel closes it and re-posts the click to the app underneath.

## Adding a screen

1. Add a case to `NotchContent` (`Qullaq/Notch/NotchViewModel.swift`) and its size in `openedSize`.
2. Create `Qullaq/UI/Views/<Name>View.swift` taking what it needs from `AppEnvironment.shared`
   services as `@ObservedObject`.
3. Route to it in `NotchRootView`'s content switch and from a header/button
   (`viewModel.show(.<case>)`), or from a service via `NotchRouter.shared.open(.<case>)`.
4. `make project && make run`, open the panel, check: text fits at the given width, buttons
   are inside the hit-test rect, closing/reopening keeps state.
