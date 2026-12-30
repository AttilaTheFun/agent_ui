import SwiftUI

/// A small working spinner that turns while the agent works, but holds
/// still — one fixed frame of fading spokes — where `holdAnimationsStill`
/// is set in the environment (a screenshot proof, say), so the picture is
/// the same every time. A drop-in for `ProgressView().controlSize(…)`.
struct HoldableSpinner: View {
    var controlSize: ControlSize = .small
    @Environment(\.holdAnimationsStill) private var still

    var body: some View {
        if still {
            StillSpinner(diameter: Self.diameter(controlSize))
        } else {
            ProgressView().controlSize(controlSize)
        }
    }

    /// About what the system's spinner takes at each size, so holding it
    /// still doesn't move what's beside it.
    static func diameter(_ size: ControlSize) -> CGFloat {
        switch size {
        case .mini: 11
        case .small: 16
        case .regular: 20
        case .large: 22
        default: 16
        }
    }
}

/// A spinner that doesn't turn: a ring of spokes, each fainter than the one
/// before, as the system's looks the moment it stops.
private struct StillSpinner: View {
    var diameter: CGFloat
    private let spokes = 8

    var body: some View {
        ZStack {
            ForEach(0 ..< spokes, id: \.self) { spoke in
                Capsule()
                    .fill(.secondary)
                    .frame(width: diameter * 0.13, height: diameter * 0.30)
                    .offset(y: -diameter * 0.33)
                    .opacity(Double(spoke + 1) / Double(spokes))
                    .rotationEffect(.degrees(Double(spoke) / Double(spokes) * 360))
            }
        }
        .frame(width: diameter, height: diameter)
    }
}
