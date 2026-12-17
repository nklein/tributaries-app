import Observation
import SwiftUI
import TributariesUI

/// Shows every instance's surface in the one window: each `.content` surface as a
/// tab, and every `.overlay` surface over whichever tab is selected.
@MainActor
@Observable
public final class TabSurfaceHost: SurfaceHost {
    /// Content surfaces, in the order they arrived.
    public private(set) var tabs: [Surface] = []
    /// Overlay surfaces, in the order they arrived; later ones draw on top.
    public private(set) var overlays: [Surface] = []
    /// The selected tab's ID. Nil only when there are no tabs.
    public var selection: String?

    public init() {}

    public var selectedTab: Surface? { tabs.first { $0.id == selection } }

    public func show(_ surface: Surface) {
        switch surface.role {
        case .content:
            if let i = tabs.firstIndex(where: { $0.id == surface.id }) {
                tabs[i] = surface
            } else {
                tabs.append(surface)
            }
            // The first tab is selected; later ones open behind it, so a new instance
            // doesn't take the screen away from whoever is using it.
            if selection == nil { selection = surface.id }
        case .overlay:
            if let i = overlays.firstIndex(where: { $0.id == surface.id }) {
                overlays[i] = surface
            } else {
                overlays.append(surface)
            }
        }
    }

    public func remove(id: String) {
        overlays.removeAll { $0.id == id }
        guard let i = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: i)
        if selection == id {
            // Select the tab that slid into its place, or else the one before it.
            selection = tabs.isEmpty ? nil : tabs[min(i, tabs.count - 1)].id
        }
    }

    /// Selects the next tab, or with `by: -1` the previous, wrapping around.
    public func selectAdjacent(by step: Int) {
        guard !tabs.isEmpty else { return }
        let i = tabs.firstIndex { $0.id == selection } ?? 0
        selection = tabs[((i + step) % tabs.count + tabs.count) % tabs.count].id
    }
}
