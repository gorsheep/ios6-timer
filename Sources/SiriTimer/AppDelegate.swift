import AppKit
import AVFoundation
import UserNotifications

final class TimerWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Loops the system "Signal" ringtone until stopped (or for a minute at most).
/// The file ships with macOS, so it is loaded from there rather than bundled.
final class AlarmPlayer {
    private static let signalURL = URL(fileURLWithPath:
        "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Signal.m4r")

    private let player = try? AVAudioPlayer(contentsOf: signalURL, fileTypeHint: AVFileType.m4a.rawValue)
    private let fallback = NSSound(named: NSSound.Name("Glass"))
    private var stopTimer: Timer?

    func start() {
        stop()
        if let player {
            player.numberOfLoops = -1
            player.currentTime = 0
            player.play()
        } else {
            fallback?.loops = true
            fallback?.play()
        }
        let timer = Timer(timeInterval: 60, repeats: false) { [weak self] _ in self?.stop() }
        RunLoop.main.add(timer, forMode: .common)
        stopTimer = timer
    }

    func stop() {
        stopTimer?.invalidate()
        stopTimer = nil
        player?.stop()
        fallback?.stop()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private enum Defaults {
        static let duration = "duration"
        static let floatOnTop = "floatOnTop"
        static let width = "width"
    }

    private static let widths: [CGFloat] = [320, 400, 480, 600, 720, 960]
    private static let presets: [Int] = [1, 2, 3, 5, 10, 15, 20, 30, 60] // minutes, ⌘1…⌘9

    private let defaults = UserDefaults.standard
    private let model: TimerModel
    private let view: TimerView
    private var window: TimerWindow!
    private let alarm = AlarmPlayer()
    private var lastSavedDuration: TimeInterval

    override init() {
        let saved = UserDefaults.standard.object(forKey: Defaults.duration) as? Double ?? 5 * 60
        model = TimerModel(duration: saved)
        view = TimerView(model: model)
        lastSavedDuration = model.resetDuration
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()

        model.onChange = { [weak self] in self?.modelDidChange() }
        model.onFinish = { [weak self] in self?.timerFinished() }

        let width = defaults.object(forKey: Defaults.width) as? CGFloat ?? 480
        let size = CGSize(width: width, height: (width * WidgetLayout.widget.aspectRatio).rounded())
        window = TimerWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .miniaturizable], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.title = "Siri Timer"
        window.contentView = view
        window.isReleasedWhenClosed = false
        view.menu = makeContextMenu()
        applyFloatOnTop()

        window.center()
        window.setFrameAutosaveName("TimerWindow")
        // The autosaved frame may carry an old size; the saved width wins.
        setWidth(width, keepCenter: true)

        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }

    // MARK: - Model

    private func modelDidChange() {
        if model.phase != .finished { alarm.stop() }
        if model.phase == .running { requestNotificationPermission() }
        view.modelDidChange()
        if model.resetDuration != lastSavedDuration, model.phase != .running {
            lastSavedDuration = model.resetDuration
            defaults.set(model.resetDuration, forKey: Defaults.duration)
        }
    }

    private func timerFinished() {
        alarm.start()
        if !NSApp.isActive {
            NSApp.requestUserAttention(.criticalRequest)
            postNotification()
        }
    }

    // MARK: - Notifications

    private var notificationsAvailable: Bool { Bundle.main.bundleIdentifier != nil }
    private var askedForNotifications = false

    private func requestNotificationPermission() {
        guard notificationsAvailable, !askedForNotifications else { return }
        askedForNotifications = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    private func postNotification() {
        guard notificationsAvailable else { return }
        let content = UNMutableNotificationContent()
        let minutes = Int(model.resetDuration) / 60, seconds = Int(model.resetDuration) % 60
        content.title = "Timer Done"
        content.body = seconds == 0 ? "\(minutes) min timer finished." : String(format: "%d:%02d timer finished.", minutes, seconds)
        let request = UNNotificationRequest(identifier: "timer-done", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Actions

    @objc func toggleTimer(_ sender: Any?) { model.toggle() }
    @objc func resetTimer(_ sender: Any?) { model.reset() }
    @objc func addSeconds(_ sender: NSMenuItem) { model.adjust(by: TimeInterval(sender.tag)) }

    @objc func applyPreset(_ sender: NSMenuItem) {
        if model.phase == .finished { model.dismiss() }
        model.reset()
        if model.phase == .idle { model.setRemaining(TimeInterval(sender.tag * 60)) }
    }

    @objc func toggleFloatOnTop(_ sender: Any?) {
        defaults.set(!defaults.bool(forKey: Defaults.floatOnTop), forKey: Defaults.floatOnTop)
        applyFloatOnTop()
    }

    @objc func zoomIn(_ sender: Any?) {
        if let w = Self.widths.first(where: { $0 > window.frame.width + 1 }) { setWidth(w, keepCenter: true) }
    }

    @objc func zoomOut(_ sender: Any?) {
        if let w = Self.widths.last(where: { $0 < window.frame.width - 1 }) { setWidth(w, keepCenter: true) }
    }

    @objc func actualSize(_ sender: Any?) { setWidth(480, keepCenter: true) }

    private func applyFloatOnTop() {
        window?.level = defaults.bool(forKey: Defaults.floatOnTop) ? .floating : .normal
    }

    private func setWidth(_ width: CGFloat, keepCenter: Bool) {
        let old = window.frame
        let size = CGSize(width: width, height: (width * WidgetLayout.widget.aspectRatio).rounded())
        let origin = keepCenter ? CGPoint(x: old.midX - size.width / 2, y: old.midY - size.height / 2) : old.origin
        window.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
        defaults.set(width, forKey: Defaults.width)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleTimer(_:)):
            switch model.phase {
            case .running: item.title = "Pause"
            case .paused: item.title = "Resume"
            case .finished: item.title = "Stop Alarm"
            case .idle: item.title = "Start"
            }
            return model.phase != .idle || model.remaining() > 0 || model.resetDuration > 0
        case #selector(toggleFloatOnTop(_:)):
            item.state = defaults.bool(forKey: Defaults.floatOnTop) ? .on : .off
            return true
        case #selector(zoomIn(_:)):
            return window.frame.width < Self.widths.last! - 1
        case #selector(zoomOut(_:)):
            return window.frame.width > Self.widths.first! + 1
        default:
            return true
        }
    }

    // MARK: - Menus

    private func item(_ title: String, _ action: Selector?, _ key: String = "",
                      _ modifiers: NSEvent.ModifierFlags = [.command], tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.tag = tag
        return item
    }

    private func arrow(_ code: Int) -> String { String(Character(UnicodeScalar(code)!)) }

    private func timerItems(withShortcuts: Bool) -> [NSMenuItem] {
        let k = withShortcuts
        let left = arrow(NSLeftArrowFunctionKey), right = arrow(NSRightArrowFunctionKey)
        return [
            item("Start", #selector(toggleTimer(_:)), k ? " " : "", []),
            item("Reset", #selector(resetTimer(_:)), k ? "r" : ""),
            .separator(),
            item("Add 5 Seconds", #selector(addSeconds(_:)), k ? right : "", [], tag: 5),
            item("Subtract 5 Seconds", #selector(addSeconds(_:)), k ? left : "", [], tag: -5),
            item("Add 1 Minute", #selector(addSeconds(_:)), k ? right : "", [.shift], tag: 60),
            item("Subtract 1 Minute", #selector(addSeconds(_:)), k ? left : "", [.shift], tag: -60),
        ]
    }

    private func presetItems(withShortcuts: Bool) -> [NSMenuItem] {
        Self.presets.enumerated().map { index, minutes in
            item(minutes == 1 ? "1 Minute" : "\(minutes) Minutes", #selector(applyPreset(_:)),
                 withShortcuts ? "\(index + 1)" : "", tag: minutes)
        }
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(item("About Siri Timer", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", []))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Hide Siri Timer", #selector(NSApplication.hide(_:)), "h"))
        appMenu.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        appMenu.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:)), "", []))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Quit Siri Timer", #selector(NSApplication.terminate(_:)), "q"))
        addSubmenu(appMenu, title: "Siri Timer", to: main)

        let timerMenu = NSMenu(title: "Timer")
        timerItems(withShortcuts: true).forEach(timerMenu.addItem)
        timerMenu.addItem(.separator())
        presetItems(withShortcuts: true).forEach(timerMenu.addItem)
        addSubmenu(timerMenu, title: "Timer", to: main)

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(item("Float on Top", #selector(toggleFloatOnTop(_:)), "t", [.command, .option]))
        windowMenu.addItem(.separator())
        windowMenu.addItem(item("Zoom In", #selector(zoomIn(_:)), "+"))
        windowMenu.addItem(item("Zoom Out", #selector(zoomOut(_:)), "-"))
        windowMenu.addItem(item("Actual Size", #selector(actualSize(_:)), "0"))
        windowMenu.addItem(.separator())
        windowMenu.addItem(item("Minimize", #selector(NSWindow.miniaturize(_:)), "m"))
        windowMenu.addItem(item("Close", #selector(NSWindow.performClose(_:)), "w"))
        addSubmenu(windowMenu, title: "Window", to: main)
        NSApp.windowsMenu = windowMenu

        return main
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        timerItems(withShortcuts: false).forEach(menu.addItem)
        menu.addItem(.separator())
        let presets = NSMenu()
        presetItems(withShortcuts: false).forEach(presets.addItem)
        addSubmenu(presets, title: "Presets", to: menu)
        menu.addItem(.separator())
        menu.addItem(item("Float on Top", #selector(toggleFloatOnTop(_:)), "", []))
        menu.addItem(item("Quit", #selector(NSApplication.terminate(_:)), "", []))
        return menu
    }

    private func addSubmenu(_ submenu: NSMenu, title: String, to menu: NSMenu) {
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = submenu
        menu.addItem(holder)
    }
}
