import Foundation
import Logging
import Observation
import SwiftUI
import TributariesKit
import TributariesUI
#if os(iOS)
import UIKit
#endif

/// The app's state: its surfaces, the control planes on the network, the
/// settings, and the host, which it keeps running with the settings in effect.
@MainActor
@Observable
public final class AppModel {
    public let surfaces: TabSurfaceHost
    public let browser: ControlPlaneBrowser
    public let host: HostController

    /// Saved whenever it changes; a change of control plane or advertised host
    /// restarts the host.
    public var settings: AppSettings {
        didSet {
            settings.save(to: defaults)
            update()
        }
    }

    /// False while the app is in the background on iPadOS, or quitting.
    public private(set) var active = true
    /// The addresses found control planes resolved to, by name.
    public private(set) var resolved: [String: String] = [:]

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var resolving: Set<String> = []
    /// The control planes on the network at the last update.
    @ObservationIgnored private var present: Set<String> = []
    /// Every control plane seen since launch.
    @ObservationIgnored private var seen: Set<String> = []

    /// - Parameters:
    ///   - specs: the factories to serve; by default every component's.
    ///   - browse: whether to search the network for control planes. Tests turn it off.
    public init(
        defaults: UserDefaults = .standard,
        specs: ((any SurfaceHost) -> [FactorySpec])? = nil,
        browse: Bool = true,
        logger: Logger = Logger(label: "tributaries")
    ) {
        let surfaces = TabSurfaceHost()
        self.surfaces = surfaces
        self.defaults = defaults
        self.settings = AppSettings.load(from: defaults)
        self.browser = ControlPlaneBrowser()
        self.host = HostController(specs: (specs ?? makeAppSpecs)(surfaces), logger: logger)
        browser.onChange = { [weak self] in self?.update() }
        if browse { browser.start() }
        update()
    }

    /// The host this device is advertised at: the setting, or else the LAN address.
    public var advertiseHost: String {
        settings.advertiseHost.isEmpty ? (primaryLANAddress() ?? "localhost") : settings.advertiseHost
    }

    /// The `host:port` of the chosen control plane, once known.
    public var registryEndpoint: String? {
        switch settings.registry {
        case .none: nil
        case let .typed(endpoint): endpoint
        case let .discovered(name): resolved[name]
        }
    }

    /// Stops the host while inactive, and starts it again when active.
    public func setActive(_ active: Bool) {
        guard active != self.active else { return }
        self.active = active
        update()
    }

    /// Follows the scene through the background and back. Only on iPadOS, which
    /// suspends background apps; a Mac app keeps serving until it quits.
    public func scenePhaseChanged(to phase: ScenePhase) {
        #if os(iOS)
        switch phase {
        case .background:
            // Ask for time to unregister and exit the instances before suspension.
            let task = UIApplication.shared.beginBackgroundTask(withName: "Stop serving")
            setActive(false)
            Task {
                await host.settle()
                UIApplication.shared.endBackgroundTask(task)
            }
        case .active:
            setActive(true)
        default:
            break
        }
        #endif
    }

    /// Stops the host, for quitting.
    public func shutDown() async {
        setActive(false)
        browser.stop()
        await host.settle()
    }

    private func update() {
        // With nothing chosen, take the first control plane found, so that the app
        // works on the network with no typing.
        if settings.registry == .none, let first = browser.found.first(where: \.compatible) {
            settings.registry = .discovered(name: first.name)
            return  // didSet calls update again
        }
        // A control plane that left and came back may be at a new port: look it up
        // again. While it's gone, keep the old address, which the host retries.
        let present = Set(browser.found.map(\.name))
        for name in present.subtracting(self.present) {
            resolved[name] = nil
            // Our control plane is back. If it restarted, it has forgotten us, and
            // factories register only when they start: so start again.
            if case .discovered(name) = settings.registry, seen.contains(name) { host.restart() }
        }
        seen.formUnion(present)
        self.present = present
        if case let .discovered(name) = settings.registry, resolved[name] == nil, !resolving.contains(name),
           let plane = browser.found.first(where: { $0.name == name })
        {
            resolving.insert(name)
            Task {
                let endpoint = await resolve(plane.endpoint)
                resolving.remove(name)
                if let endpoint { resolved[name] = endpoint }
                update()
            }
        }
        guard active, let registry = registryEndpoint else {
            host.want(nil)
            return
        }
        host.want(HostController.Config(registry: registry, advertiseHost: advertiseHost))
    }

    /// Forgets the address of a discovered control plane and looks it up again,
    /// such as when it restarted at a different port.
    public func refreshDiscovered() {
        resolved = [:]
        update()
    }
}
