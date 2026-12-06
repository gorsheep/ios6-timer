import AppKit

let args = CommandLine.arguments

// Development aids:
//   SiriTimer --snapshot out.png [seconds] [pixel width]   renders the widget
//   SiriTimer --icon out.png [seconds] [pixel size]        renders the app icon
let modes: [(String, WidgetLayout, seconds: Double, width: Int)] = [
    ("--snapshot", .widget, 288, 1921), // 04:48, as in the Sketch file
    ("--icon", .icon, 270, 1024),       // 04:30 puts "5" and "4" either side of the pointer
]
for (flag, layout, defaultSeconds, defaultWidth) in modes {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { continue }
    let seconds = i + 2 < args.count ? Double(args[i + 2]) ?? defaultSeconds : defaultSeconds
    let width = i + 3 < args.count ? Int(args[i + 3]) ?? defaultWidth : defaultWidth
    guard let data = WidgetRenderer(layout: layout).png(value: seconds, pixels: width) else { exit(1) }
    try data.write(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
