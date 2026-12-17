/// How the overlays (such as dots) are shown over the selected tab. In every
/// mode they keep running and emitting.
public enum OverlayMode: String, CaseIterable, Sendable, Codable {
    /// Fully drawn, and it takes clicks and touches.
    case interactive
    /// Half drawn, and clicks and touches pass through to the tab beneath.
    case ghost
    /// Not drawn, and clicks and touches pass through to the tab beneath.
    case hidden

    public var opacity: Double {
        switch self {
        case .interactive: 1
        case .ghost: 0.5
        case .hidden: 0
        }
    }

    public var takesInput: Bool { self == .interactive }

    /// The mode after this one: interactive, ghost, hidden, and around again.
    public var next: OverlayMode {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    public var label: String {
        switch self {
        case .interactive: "Overlay: interactive"
        case .ghost: "Overlay: ghost"
        case .hidden: "Overlay: hidden"
        }
    }

    public var systemImage: String {
        switch self {
        case .interactive: "square.on.square"
        case .ghost: "square.on.square.dashed"
        case .hidden: "eye.slash"
        }
    }
}
