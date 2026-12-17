import AppCore
import SwiftUI

/// The one model, shared by the scene and, on the Mac, the app delegate that stops
/// the host on quit.
@MainActor
enum Shared {
    static let model = AppModel()
}

@main
struct TributariesApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        #if os(macOS)
        // One window: an instance's view can only be shown in one place.
        Window("Tributaries", id: "main") { root }
            .defaultSize(width: 1100, height: 750)
        #else
        WindowGroup { root }
        #endif
    }

    private var root: some View {
        RootView(model: Shared.model)
            .onChange(of: scenePhase) { _, phase in Shared.model.scenePhaseChanged(to: phase) }
    }
}

#if os(macOS)
import AppKit

/// Unregisters and exits every instance before the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await Shared.model.shutDown()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
