# iOS 6 Timer

A macOS timer widget recreating the skeuomorphic timer from Siri on iOS 6, drawn in code from the vector recreation in `Siri Timer.sketch`.

Swipe sideways on the trackpad to dial in a duration (up to 60 minutes, snapping to 5 seconds); click the digits or press Space to start and pause.

| Action | Shortcut |
|---|---|
| Start / Pause | Space, or click the digits |
| Reset (again: clear to 0) | ⌘R or Delete |
| ±5 seconds / ±1 minute | ← → / ⇧← ⇧→ |
| Presets (1–60 min) | ⌘1 … ⌘9 |
| Float on top | ⌥⌘T |
| Zoom | ⌘+ / ⌘− / ⌘0 |

## Build

Requires macOS 13+ and the Xcode Command Line Tools.

```sh
./build-app.sh            # creates build/Siri Timer.app, including its icon
open "build/Siri Timer.app"
```

The alarm plays the system "Signal" ringtone from macOS, falling back to Glass if it isn't present.

`SiriTimer --snapshot out.png [seconds] [width]` and `--icon out.png [seconds] [size]` render the widget or icon to a PNG without launching the app.

## How it was made

There are no image assets: every part of the widget is drawn in Core Graphics from numbers read out of the Sketch file.

1. **Read the design as data.** A `.sketch` file is a zip of JSON. `python3 tools/dump-sketch.py "Siri Timer.sketch" --origin "Thick Silver Rim"` prints each layer's frame, gradients, borders, shadows, fonts and, for rotated or flipped shapes, their final vertices.
2. **Keep Sketch units.** All measurements live in `Sources/SiriTimer/Design.swift`, relative to the outer rim and in the file's own units. The view scales them to the window size.
3. **Translate each Sketch feature to Core Graphics.** Gradients become clipped linear gradients, boolean intersections become clips, inside borders become inset strokes, and shadows are scaled by hand because Core Graphics doesn't scale them with the drawing.
4. **Turn repeated layers into a rule.** The design's ticks are 32 px apart with a long tick every 12, so a tick is 5 seconds and a minute is 384 px. The design's 04:48 sits exactly 12 seconds past the "5", which confirms it.
5. **Verify by rendering.** `--snapshot` draws the widget at the design's size and time so it can be compared with the Sketch preview.
6. **Reuse the renderer.** The app icon is the same drawing code with a square layout.

[CLAUDE.md](CLAUDE.md) has the full method, including how each Sketch property maps to code, plus notes on the app's behavior.
