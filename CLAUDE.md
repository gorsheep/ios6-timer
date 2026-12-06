# CLAUDE.md

A macOS timer widget that recreates the iOS 6 Siri timer. It's drawn in Core Graphics from the vector recreation in `Siri Timer.sketch`. Swift Package, AppKit only, no image assets.

## Build and run

```sh
swift build                                # debug build
./build-app.sh                             # release build -> build/Siri Timer.app (with generated icon), ad-hoc signed
open "build/Siri Timer.app"
.build/debug/SiriTimer --snapshot out.png [seconds=288] [pixel width=1921]   # render the widget to PNG
.build/debug/SiriTimer --icon out.png [seconds=270] [pixel size=1024]        # render the app icon to PNG
python3 -I tools/dump-sketch.py "Siri Timer.sketch" --origin "Thick Silver Rim"  # dump design values
```

Environment constraints:
- This machine has only the Command Line Tools: no Xcode and no `xcodebuild`. That's why this is a SwiftPM package with a bundling script and not an `.xcodeproj`.
- `swift build` warns that it "could not determine XCTest paths". The warning is harmless.
- The target is **macOS 13** with Swift 5.9, so `@Observable`, `NSView.displayLink` and other macOS 14+ APIs are unavailable. Animation runs on a 60 Hz `Timer` in `.common` run-loop mode.
- Python has no PIL. Inspect images with the Read tool, not by diffing pixels.
- Notifications need a bundle identifier, so they only work from the `.app`, not from `swift run`. The code guards for this.

## Layout

| File | Role |
|---|---|
| `Sources/SiriTimer/Design.swift` | `WidgetLayout`: every measurement, for `.widget` (from Sketch) and `.icon`. `Design`: shared colors, pointer shape, fonts. |
| `Sources/SiriTimer/WidgetRenderer.swift` | Draws a layout at a given timer value into a y-down `CGContext`. Also renders offscreen PNGs. |
| `Sources/SiriTimer/TimerView.swift` | Borderless widget view: scroll/drag/click/key input, rubber band, snapping, frame loop. |
| `Sources/SiriTimer/TimerModel.swift` | Countdown state (`idle/running/paused/finished`). The time left is derived from an end `Date`. |
| `Sources/SiriTimer/AppDelegate.swift` | Window, menus, alarm (`AlarmPlayer`), notifications, persistence (`UserDefaults`). |
| `Sources/SiriTimer/main.swift` | `--snapshot` / `--icon` modes, then the app. |
| `tools/dump-sketch.py` | Prints the Sketch layer tree with frames, fills, gradients, borders, shadows, fonts and transformed vertices. |

## How the UI was built from the Sketch file

Follow this method when changing the look or adding anything derived from the design.

### 1. Read the design as data, not as a picture

A `.sketch` file is a zip containing `meta.json`, `document.json`, `pages/<id>.json` and `previews/preview.png`. Run `tools/dump-sketch.py` to print every layer with the numbers that matter. Look at `previews/preview.png` to see how the layers combine. The bottom half of that artboard is the original iOS screenshot (the `Original` bitmap layer), kept for reference.

### 2. Pick one origin and use Sketch units throughout

- All widget coordinates are relative to the top-left of **`Thick Silver Rim`**, which is at artboard (63, 257) and is 1921 × 585.
- Values are kept in Sketch units with y pointing down. The view uses `isFlipped`, and the renderer scales by `bounds.width / 1921`. The design numbers therefore go into `WidgetLayout.widget` unchanged and stay easy to check against the file.
- Comment where a number came from. Measured values and values derived from the design should be distinguishable.

### 3. Translate Sketch concepts to Core Graphics

- **Gradient `{0.5,0} -> {0.5,1}`:** a vertical linear gradient from the top to the bottom of the layer's bounds. For a `shapeGroup`, use the combined shape's bounds. Implemented as clip + `drawLinearGradient` (`fillVertical`).
- **Border `position`:** 0 = centered, 1 = inside, 2 = outside. An inside border of width w is stroked on the rect inset by w/2 with radius r − w/2.
- **`booleanOperation`** on the children of a `shapeGroup`: 0 union, 1 subtract, **2 intersect**, 3 difference. Intersect becomes a clip followed by a fill. The fill is set on the `shapeGroup`, not on the children; the children's own fills (#D8D8D8 or red placeholders) are ignored.
- **Rotation and flips** rotate and flip around the frame center. The dump script applies them and prints final vertices. `Main Glare`'s triangle is rotated −90°, and its real vertices are (1846.5, 22.5), (19.6, 579.8), (23.5, 22.5). The script's results were confirmed against the preview.
- **Shadows:**
  - Sketch `offsetY` is y-down, so −6 means the shadow sits *above* the shape.
  - CG shadows are in base space and ignore the CTM, so offset and blur must be multiplied by the current scale, and "up" is a positive height.
  - A shadow on a gradient-filled shape needs `beginTransparencyLayer`, because clip + gradient casts no shadow.
- **Text:**
  - A Sketch text frame doesn't give you the baseline. Baselines were measured from the preview: the big digits' cap top is at about 116 and the baseline at about 333; the minute labels' baseline is about 476. Cross-check with the font's cap height (Helvetica Neue's is about 0.714 em).
  - Text is drawn with `CTLine` at an explicit baseline, centered horizontally on the Sketch frame's center, with a `scaleX: 1, y: -1` text matrix because the context is y-down.
  - The digits use Helvetica Neue Light 303 with the monospaced-numbers feature, so the countdown doesn't jitter. The labels use Helvetica Neue Medium 76. Both ship with macOS.

### 4. Turn repeated layers into a rule

The 50-odd tick layers and 5 number layers were not copied one by one. The rule was inferred from them and checked against the drawing:

- Ticks are 32 px apart, and every 12th one is long (51 vs 35 px), with a number label on it. That makes **a tick 5 s and 384 px per minute (6.4 px/s)**.
- The numbers decrease to the right, so larger values are left of the pointer.
- Check: the pointer center (x = 962) is 77 px right of the "5" tick, which is 12 s, so the display should read 5:00 − 0:12 = **04:48**, which is what the design shows. This confirms the scale and direction.
- The edge fade comes from the per-tick colors in the file. The edge ticks are #262626 and #434343 against #8B8B8B, and the "7" is #959595 against white. It became a horizontal alpha mask (`rulerFade`), applied with `.destinationIn` inside a transparency layer.

Static layers become layout constants. The dynamic parts (ruler offset and digits) are functions of the timer value: `x = pointerX + (value − v) × pointsPerSecond`.

### 5. Verify by rendering, not by eye in the running app

After any visual change:
1. `.build/debug/SiriTimer --snapshot /tmp/x.png 288 1921` renders at design size and at the design's value (04:48). Compare it with `previews/preview.png`; the rim is at artboard (63, 257, 1921, 585) in that image.
2. Render the extremes at the real window size, `0 480` and `3600 480`, to check the ruler ends and legibility.
3. For the icon: `--icon /tmp/i.png` at 1024 and again at 64 px.

### 6. Derive new artwork from the same renderer

The app icon is a second `WidgetLayout` (`.icon`) using the same renderer and parts:
- The standard macOS 824 px body on a 1024 canvas, with corner radius 185 and a drop shadow.
- Detail scaled 1.6× relative to the widget.
- Value 04:30 with a slightly tighter ruler (7.3 px/s), so "5" and "4" sit symmetrically either side of the pointer.

Add other variants (sizes, states) the same way rather than as images.

## Behavior notes

- **Range and snapping:** 0 to 60 minutes, snapping to 5 s ticks.
- **Trackpad scrolling:**
  - The ruler follows `scrollingDeltaX`, which already accounts for the natural-scrolling setting, then coasts on system momentum.
  - When the fingers lift, a snap is scheduled after 60 ms and is cancelled if momentum begins.
  - Past either end there is a rubber band (visual overshoot limited to 25 s). Releasing past an end, or momentum carrying past one, springs back immediately in 0.2 s, and the rest of that gesture's momentum is dropped (`ignoringMomentum`). Tick snaps take 0.3 s.
- **Mouse wheel:** one tick per notch.
- **Mouse:**
  - Dragging on the ruler (below the label tops) scrubs it.
  - A click elsewhere toggles start/pause; a drag elsewhere moves the window.
- **Model rules:**
  - Setting the time while idle also sets `resetDuration`.
  - Reset goes back to `resetDuration`, or to 0 if already there.
  - Start at 0 uses `resetDuration`.
  - Dialing a running timer to 0 stops it silently (`settle()`). Only reaching 0 on its own triggers `finished`.
  - Any interaction while finished dismisses the alarm and re-arms the same duration.
- **Alarm:**
  - It loops the system ringtone `/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Signal.m4r` with `AVAudioPlayer`, using an m4a type hint because NSSound won't recognize `.m4r`. It stops after 60 s.
  - It falls back to the Glass sound if the file is missing.
  - **Don't copy Apple's sound files into the repo.** The repo is public.
- **Persisted settings:** the duration, window frame (autosave), width (zoom steps 320–960) and Float on Top.

## Repo

- GitHub remote: `origin` → https://github.com/gorsheep/ios6-timer.git, branch `main`.
- `build/` and `.build/` are ignored.
