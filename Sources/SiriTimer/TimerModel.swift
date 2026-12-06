import Foundation

/// Countdown state. Time is derived from the clock (an end date), so it never drifts.
final class TimerModel {
    enum Phase { case idle, running, paused, finished }

    static let maxDuration: TimeInterval = 60 * 60

    private(set) var phase: Phase = .idle
    /// The duration Reset returns to, and that Start uses when the timer reads 0.
    private(set) var resetDuration: TimeInterval
    private var storedRemaining: TimeInterval
    private var endDate: Date?

    var onChange: (() -> Void)?
    var onFinish: (() -> Void)?

    init(duration: TimeInterval) {
        let d = TimerModel.clamp(duration)
        resetDuration = d
        storedRemaining = d
    }

    func remaining(at now: Date = Date()) -> TimeInterval {
        if phase == .running, let endDate { return max(0, endDate.timeIntervalSince(now)) }
        return storedRemaining
    }

    /// Sets the time left. While running, the countdown keeps going from the new value.
    func setRemaining(_ value: TimeInterval, now: Date = Date()) {
        let v = TimerModel.clamp(value)
        switch phase {
        case .running:
            endDate = now.addingTimeInterval(v)
        case .idle:
            storedRemaining = v
            resetDuration = v
        case .paused:
            storedRemaining = v
        case .finished:
            phase = .idle
            storedRemaining = v
            resetDuration = v
        }
        onChange?()
    }

    func adjust(by delta: TimeInterval) {
        if phase == .finished { dismiss() }
        setRemaining(remaining() + delta)
        settle()
    }

    func toggle() {
        switch phase {
        case .running: pause()
        case .finished: dismiss()
        case .idle, .paused: start()
        }
    }

    func start() {
        guard phase == .idle || phase == .paused else { return }
        var r = remaining()
        if r <= 0 { r = resetDuration }
        guard r > 0 else { return }
        if phase == .idle { resetDuration = r }
        endDate = Date().addingTimeInterval(r)
        phase = .running
        onChange?()
    }

    func pause() {
        guard phase == .running else { return }
        storedRemaining = remaining()
        endDate = nil
        phase = .paused
        onChange?()
    }

    /// Back to the chosen duration; when already there, clears to zero.
    func reset() {
        let wasAtDuration = phase == .idle && storedRemaining == resetDuration
        endDate = nil
        phase = .idle
        storedRemaining = wasAtDuration ? 0 : resetDuration
        onChange?()
    }

    /// Silences a finished timer and re-arms it with the same duration.
    func dismiss() {
        guard phase == .finished else { return }
        phase = .idle
        storedRemaining = resetDuration
        onChange?()
    }

    /// Called after the user sets a value: a running timer dialed down to zero just stops, silently.
    func settle() {
        guard phase == .running, remaining() <= 0 else { return }
        endDate = nil
        phase = .idle
        storedRemaining = 0
        onChange?()
    }

    /// Advances the clock; fires `onFinish` when a running timer reaches zero.
    func tick(now: Date = Date()) {
        guard phase == .running, remaining(at: now) <= 0 else { return }
        endDate = nil
        storedRemaining = 0
        phase = .finished
        onChange?()
        onFinish?()
    }

    private static func clamp(_ v: TimeInterval) -> TimeInterval {
        min(max(v, 0), maxDuration)
    }
}
