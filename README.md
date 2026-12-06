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
