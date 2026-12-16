/// One hotkey, two behaviours:
/// - **Tap** (shorter than `holdThreshold`) toggles mute.
/// - **Hold** flips it only while held: push-to-talk when muted, a cough button when live.
///
/// The flip happens on key-down, so there's no delay before you're heard; the release decides whether
/// it sticks.
public struct HotkeyGesture: Sendable, Equatable {
    public var holdThreshold: Double
    private var pressedAt: Double?
    private var mutedBeforePress = false

    public init(holdThreshold: Double = 0.35) {
        self.holdThreshold = holdThreshold
    }

    /// Key went down. Returns the new mute state to apply now, or nil for a key-repeat.
    public mutating func press(at t: Double, muted: Bool) -> Bool? {
        guard pressedAt == nil else { return nil }
        pressedAt = t
        mutedBeforePress = muted
        return !muted
    }

    /// Key came up. Returns the mute state to apply now, or nil to keep the current one.
    public mutating func release(at t: Double) -> Bool? {
        guard let start = pressedAt else { return nil }
        pressedAt = nil
        let held = t - start >= holdThreshold
        return held ? mutedBeforePress : nil
    }

    public var isPressed: Bool { pressedAt != nil }
}
