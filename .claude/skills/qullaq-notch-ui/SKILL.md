---
name: qullaq-notch-ui
description: Design and build Qullaq's notch UI — the purple theme, closed/opened notch states, panel sizes, animations and new screens. Use when adding or changing any view under Qullaq/UI, the notch panel behaviour in Qullaq/Notch, or colors and motion.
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
| `Qullaq/UI/Components` | Waveform, pulse dot, buttons, cards |

## Visual rules

- **Closed notch is pure black** so it merges with the camera housing. Activity shows as "ears" on
  both sides: recording = pulsing `Q.purple` dot left + live waveform right; processing = purple
  spinner; done = `Q.success` check. Set `viewModel.closedExpansion` to the ear width so hover/click
  hit-testing matches what is drawn.
- **Opened panel**: `Q.panelBackground` (black → `Q.purpleInk`), purple glow, white text
  (`Q.text`, `Q.textDim`, `Q.textFaint`), cards `Q.card` / `Q.cardHover`, separators `Q.hairline`.
- "Cırtlak mor": primary actions use `Q.gradient` (`#CB4DFF → #A21CFF → #6400F0`) with white label;
  destructive = `Q.danger`. Speakers: `Q.speakerColor(.me)` (hot purple), `.them` (lilac).
- Typography: system font; titles 15–17 semibold, body 12–13, captions 10–11 `Q.textDim`. Monospaced
  digits for timers (`.monospacedDigit()`).
- Copy is Turkish and short: "Toplantıyı dinle", "Ortamı dinle", "Bitir", "Linear'a ekle".
- Never place hex literals in views; add a token to `Q` instead.

## Motion

- Open: `Q.openSpring` (response 0.42, damping 0.82). Close: `Q.closeSpring` (0.45, 1.0).
  Small state changes: `Q.quick`. Content swap inside the panel: scale 0.8 from top + opacity in,
  plain opacity out (fast).
- One entrance animation per screen; no staggered lists for transcript rows.
- Honor `@Environment(\.accessibilityReduceMotion)` for the pulse and waveform.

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
