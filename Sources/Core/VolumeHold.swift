import Foundation

/// Decides what the phone's volume buttons do while they drive the TV, and how the phone's own
/// volume gets put back. The phone's volume is held at `resting` so every press moves it and can
/// be seen; `original` is the person's own volume, which must be back in place whenever we let go.
struct VolumeHold: Equatable {
    enum Effect: Equatable {
        /// Set the phone's volume.
        case set(Float)
        /// Send a key to the TV.
        case press(RemoteKey)
        /// The person's volume is back; nothing is left to undo.
        case restored
    }

    static let resting: Float = 0.5
    private static let tolerance: Float = 0.001

    /// The person's own volume, kept until we've seen it put back.
    private(set) var original: Float?
    private(set) var isHolding = false
    /// Volumes we've set but not yet seen arrive, so they aren't taken for presses.
    private var expected: [Float] = []

    /// Starts holding the volume. `current` is the phone's volume now.
    mutating func start(current: Float) -> [Effect] {
        guard !isHolding else { return [] }
        // If an earlier restore hasn't landed and the volume still sits at our resting value,
        // `current` is ours, not the person's: keep the volume we already know is theirs.
        if original == nil || !Self.same(current, Self.resting) {
            original = current
        }
        isHolding = true
        return Self.same(current, Self.resting) ? [] : [.set(Self.resting)]
    }

    /// Stops holding the volume and puts the person's back.
    mutating func stop() -> [Effect] {
        guard isHolding else { return [] }
        isHolding = false
        guard let original, !Self.same(original, Self.resting) else {
            // Already where it belongs (bar a press in flight, which lands at the person's own hand).
            self.original = nil
            return [.restored]
        }
        expected = Array((expected + [original]).suffix(4))
        return [.set(original)]
    }

    /// The phone's volume moved from `old` to `new`.
    mutating func volumeChanged(from old: Float, to new: Float) -> [Effect] {
        if let index = expected.firstIndex(where: { Self.same($0, new) }) {
            // One of our own sets arriving.
            expected.removeFirst(index + 1)
            // A restore that landed after we'd taken hold again: back to resting, no press.
            if isHolding { return Self.same(new, Self.resting) ? [] : [.set(Self.resting)] }
            guard let original, Self.same(new, original) else { return [] }
            self.original = nil
            return [.restored]
        }
        // After we let go, a change is the person's own, never the TV's.
        guard isHolding, !Self.same(new, Self.resting) else { return [] }
        return [.press(new > old ? .volumeUp : .volumeDown), .set(Self.resting)]
    }

    private static func same(_ a: Float, _ b: Float) -> Bool { abs(a - b) < tolerance }
}
