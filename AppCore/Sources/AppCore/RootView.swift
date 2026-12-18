import SwiftUI
import TributariesUI

/// The app's one window: a strip of tabs, the selected tab, and the overlays over it.
public struct RootView: View {
    @Bindable var model: AppModel
    @State private var showingSettings = false

    public init(model: AppModel) {
        self.model = model
    }

    private var surfaces: TabSurfaceHost { model.surfaces }
    private var mode: OverlayMode { model.settings.overlayMode }

    public var body: some View {
        #if os(iOS)
        // On iOS a toolbar shows only inside a navigation stack; without one, the
        // overlay and Settings buttons silently vanish.
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.black, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
        #else
        content
        #endif
    }

    private var content: some View {
        VStack(spacing: 0) {
            if !surfaces.tabs.isEmpty {
                TabStrip(surfaces: surfaces)
                Divider()
            }
            ZStack {
                // Only the selected tab is drawn; the others keep running, and a
                // metronome keeps sounding, since their state is in their instances.
                if let tab = surfaces.selectedTab {
                    tab.view.id(tab.id)
                } else {
                    WaitingView(model: model, showSettings: { showingSettings = true })
                }
                ForEach(surfaces.overlays) { overlay in
                    overlay.view
                        .opacity(mode.opacity)
                        // Ghost and hidden overlays let clicks and touches through to the
                        // tab. Disabling them as well stops what isn't a SwiftUI gesture,
                        // such as dots' scroll-wheel and right-click catchers.
                        .allowsHitTesting(mode.takesInput)
                        .disabled(!mode.takesInput)
                }
            }
            .clipped()
        }
        .background(.black)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.settings.overlayMode = mode.next
                } label: {
                    Label(mode.label, systemImage: mode.systemImage)
                }
                .help("\(mode.label). Click to change (⇧⌘O).")
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(surfaces.overlays.isEmpty)

                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Choose the control plane")
                .keyboardShortcut(",", modifiers: .command)
            }
        }
        .background {
            // Next and previous tab, from the keyboard.
            Group {
                Button("Next tab") { surfaces.selectAdjacent(by: 1) }
                    .keyboardShortcut("]", modifiers: [.command, .shift])
                Button("Previous tab") { surfaces.selectAdjacent(by: -1) }
                    .keyboardShortcut("[", modifiers: [.command, .shift])
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(model: model)
        }
    }
}

/// A row of buttons, one per tab, scrolling sideways when there are many.
struct TabStrip: View {
    @Bindable var surfaces: TabSurfaceHost

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(surfaces.tabs) { tab in
                    let selected = tab.id == surfaces.selection
                    Button {
                        surfaces.selection = tab.id
                    } label: {
                        Text(tab.title)
                            .font(.callout)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.08), in: Capsule())
                            .foregroundStyle(selected ? .primary : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// What shows before any instance has a tab: what the app is doing, and why it
/// might be stuck.
struct WaitingView: View {
    let model: AppModel
    let showSettings: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(headline).font(.title3)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
            Button("Settings…", action: showSettings)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }

    private var headline: String {
        switch model.host.status {
        case .serving: "Waiting for the control plane"
        case .failed: "Couldn't start"
        case .starting: "Starting…"
        case .stopped: model.registryEndpoint == nil ? "Looking for a control plane" : "Stopped"
        }
    }

    private var detail: String {
        switch model.host.status {
        case let .serving(config, endpoint):
            "Serving at \(endpoint), and registered with the control plane at \(config.registry) "
                + "once it answers. Instances it creates here will show as tabs."
        case let .failed(_, message):
            message
        case let .starting(config):
            "Registering with \(config.registry)."
        case .stopped:
            if let problem = model.browser.problem {
                problem
            } else if case let .discovered(name) = model.settings.registry {
                "Waiting for \(name) to appear on the network."
            } else {
                "Searching the local network. You can also type a control plane's address in Settings."
            }
        }
    }
}
