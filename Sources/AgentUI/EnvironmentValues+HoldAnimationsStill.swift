import SwiftUI

private struct HoldAnimationsStillKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the views hold their never-ending animations still: a
    /// working spinner draws one fixed frame rather than turning. Off by
    /// default; a host sets it only where a moving picture would be caught
    /// at a different phase each time — a screenshot proof, above all — so
    /// those pictures differ only when the interface really did. It doesn't
    /// touch the short, settling animations of a layout; only the ones that
    /// would never stop on their own.
    public var holdAnimationsStill: Bool {
        get { self[HoldAnimationsStillKey.self] }
        set { self[HoldAnimationsStillKey.self] = newValue }
    }
}
