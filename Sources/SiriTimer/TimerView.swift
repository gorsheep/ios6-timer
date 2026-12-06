import AppKit

/// Shows the widget and turns scrolling, dragging, clicks and keys into timer changes.
final class TimerView: NSView {
    let model: TimerModel
    private let renderer = WidgetRenderer(layout: .widget)
    private var layout: WidgetLayout { renderer.layout }

    /// Extra seconds shown on the ruler on top of the model's value: rubber-band
    /// overshoot while dragging, and the remaining distance of a snap animation.
    private var visualOffset: TimeInterval = 0
    /// Unclamped overshoot past 0 or the maximum during a gesture.
    private var overshoot: TimeInterval = 0
    private var snap: (from: TimeInterval, start: CFTimeInterval, duration: CFTimeInterval)?
    private var pendingSnap: DispatchWorkItem?
    private var isScrolling = false
    /// Set once a gesture has sprung back from an end; its leftover momentum is dropped.
    private var ignoringMomentum = false
    private var finishedAt: CFTimeInterval?

    private enum Drag { case ruler, window(startMouse: NSPoint, startOrigin: NSPoint, moved: Bool) }
    private var drag: Drag?

    private var frameTimer: Timer?

    private static let tickSnapDuration: CFTimeInterval = 0.3
    private static let edgeSnapDuration: CFTimeInterval = 0.2
    private static let rubberBandLimit: TimeInterval = 25

    init(model: TimerModel) {
        self.model = model
        super.init(frame: NSRect(origin: .zero, size: CGSize(width: 480, height: 480 * WidgetLayout.widget.aspectRatio)))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var scale: CGFloat { bounds.width / layout.size.width }
    private var pointsPerSecondOnScreen: CGFloat { layout.pointsPerSecond * scale }

    // MARK: - State changes

    /// Called by the owner whenever the model changes.
    func modelDidChange() {
        if model.phase == .finished {
            if finishedAt == nil { finishedAt = CACurrentMediaTime() }
        } else {
            finishedAt = nil
        }
        updateFrameTimer()
        needsDisplay = true
    }

    private var needsFrames: Bool {
        model.phase == .running || model.phase == .finished || snap != nil
    }

    private func updateFrameTimer() {
        if needsFrames, frameTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.frame() }
            RunLoop.main.add(timer, forMode: .common)
            frameTimer = timer
        } else if !needsFrames, let timer = frameTimer {
            timer.invalidate()
            frameTimer = nil
        }
    }

    private func frame() {
        let now = CACurrentMediaTime()
        if let snap {
            let t = min(1, (now - snap.start) / snap.duration)
            let eased = 1 - pow(1 - t, 3)
            visualOffset = snap.from * (1 - eased)
            if t >= 1 { self.snap = nil; visualOffset = 0 }
        }
        if !isScrolling, drag == nil { model.tick() }
        needsDisplay = true
        updateFrameTimer()
    }

    private func beginInteraction() {
        if model.phase == .finished { model.dismiss() }
        pendingSnap?.cancel()
        pendingSnap = nil
        if snap != nil {
            // Grab the ruler where it is mid-animation.
            snap = nil
            overshoot = 0
            let shown = model.remaining() + visualOffset
            visualOffset = 0
            model.setRemaining(shown)
        }
    }

    /// Moves the ruler by `seconds` (positive = more time), with a rubber band past the ends.
    private func applyDelta(_ seconds: TimeInterval) {
        let raw = model.remaining() + overshoot + seconds
        let clamped = min(max(raw, 0), TimerModel.maxDuration)
        overshoot = raw - clamped
        let limit = Self.rubberBandLimit
        visualOffset = limit * overshoot / (abs(overshoot) + limit)
        model.setRemaining(clamped)
    }

    /// Springs the ruler to the nearest tick (or back from past an end).
    private func snapToTick() {
        pendingSnap?.cancel()
        pendingSnap = nil
        let fromEdge = overshoot != 0
        let shown = model.remaining() + visualOffset
        let target = min(max((model.remaining() / Design.tickInterval).rounded() * Design.tickInterval, 0),
                         TimerModel.maxDuration)
        overshoot = 0
        model.setRemaining(target)
        model.settle()
        visualOffset = shown - model.remaining()
        if abs(visualOffset) > 0.001 {
            snap = (visualOffset, CACurrentMediaTime(), fromEdge ? Self.edgeSnapDuration : Self.tickSnapDuration)
        } else {
            visualOffset = 0
        }
        updateFrameTimer()
        needsDisplay = true
    }

    // MARK: - Scrolling

    override func scrollWheel(with event: NSEvent) {
        guard event.hasPreciseScrollingDeltas else {
            // Mouse wheel: one tick per notch.
            let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX
            guard delta != 0 else { return }
            beginInteraction()
            snapToTick()
            model.adjust(by: delta > 0 ? Design.tickInterval : -Design.tickInterval)
            return
        }

        // Trackpad / Magic Mouse: the ruler follows the fingers, then coasts on momentum.
        let isMomentum = !event.momentumPhase.isEmpty
        if event.phase == .mayBegin || event.phase == .began {
            ignoringMomentum = false
            beginInteraction()
            isScrolling = true
        }
        if isMomentum, ignoringMomentum {
            if event.momentumPhase == .ended || event.momentumPhase == .cancelled { ignoringMomentum = false }
            return
        }
        if event.momentumPhase == .began {
            beginInteraction()
            isScrolling = true
        }

        if event.scrollingDeltaX != 0 {
            if pendingSnap != nil { beginInteraction() }
            isScrolling = true
            applyDelta(Double(event.scrollingDeltaX / pointsPerSecondOnScreen))
        }

        if isMomentum, overshoot != 0, event.momentumPhase != .ended, event.momentumPhase != .cancelled {
            // Coasted past an end: bounce back right away instead of pushing against it.
            ignoringMomentum = true
            isScrolling = false
            snapToTick()
        } else if event.momentumPhase == .ended || event.momentumPhase == .cancelled {
            isScrolling = false
            snapToTick()
        } else if event.phase == .ended || event.phase == .cancelled {
            isScrolling = false
            if overshoot != 0 {
                // Released past an end: spring back now, and drop the momentum that follows.
                ignoringMomentum = true
                snapToTick()
            } else {
                // Momentum, if any, starts right after the fingers lift; snap only if it doesn't.
                let work = DispatchWorkItem { [weak self] in self?.snapToTick() }
                pendingSnap = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
            }
        }
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        if p.y / scale >= layout.labelBaseline - layout.labelFontSize {
            beginInteraction()
            drag = .ruler
        } else if let window {
            drag = .window(startMouse: NSEvent.mouseLocation, startOrigin: window.frame.origin, moved: false)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        switch drag {
        case .ruler:
            applyDelta(Double(event.deltaX / pointsPerSecondOnScreen))
        case let .window(startMouse, startOrigin, moved):
            let mouse = NSEvent.mouseLocation
            let dx = mouse.x - startMouse.x, dy = mouse.y - startMouse.y
            if moved || hypot(dx, dy) > 3 {
                drag = .window(startMouse: startMouse, startOrigin: startOrigin, moved: true)
                window?.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
            }
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let ended = drag
        drag = nil
        switch ended {
        case .ruler:
            snapToTick()
        case let .window(_, _, moved):
            if !moved, event.clickCount == 1 { model.toggle() }
        case nil:
            break
        }
    }

    // MARK: - Keyboard (fallback when the menu doesn't take the key first)

    override func keyDown(with event: NSEvent) {
        let big = event.modifierFlags.contains(.shift)
        switch Int(event.keyCode) {
        case 49: model.toggle()                                      // space
        case 51, 117: model.reset()                                  // delete, forward delete
        case 53: model.dismiss()                                     // escape
        case 123: model.adjust(by: big ? -60 : -Design.tickInterval) // left
        case 124: model.adjust(by: big ? 60 : Design.tickInterval)   // right
        default: super.keyDown(with: event)
        }
    }

    // MARK: - Drawing

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        DispatchQueue.main.async { [weak self] in self?.window?.invalidateShadow() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var alpha: CGFloat = 1
        if let finishedAt {
            let t = CACurrentMediaTime() - finishedAt
            alpha = 0.6 + 0.4 * CGFloat(cos(t * 2 * .pi))
        }
        let s = scale
        ctx.saveGState()
        ctx.scaleBy(x: s, y: s)
        renderer.draw(in: ctx, value: model.remaining() + visualOffset, scale: s, digitsAlpha: alpha)
        ctx.restoreGState()
    }
}
