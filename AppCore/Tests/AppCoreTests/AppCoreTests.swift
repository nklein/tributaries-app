import Foundation
import Network
import SwiftUI
import Synchronization
import Testing
import TributariesKit
import TributariesUI

@testable import AppCore

private func surface(_ id: String, _ role: Surface.Role = .content) -> Surface {
    Surface(id: id, role: role) { Color.clear }
}

@MainActor
struct TabSurfaceHostTests {
    @Test func contentBecomesTabsAndOverlaysStayApart() {
        let host = TabSurfaceHost()
        #expect(host.selectedTab == nil)
        host.show(surface("newton-fractal#1"))
        host.show(surface("dots#2", .overlay))
        host.show(surface("metronome#3"))
        #expect(host.tabs.map(\.id) == ["newton-fractal#1", "metronome#3"])
        #expect(host.overlays.map(\.id) == ["dots#2"])
        // The first tab is selected, and later ones don't take over.
        #expect(host.selection == "newton-fractal#1")
        host.remove(id: "dots#2")
        #expect(host.overlays.isEmpty)
    }

    @Test func showingAgainReplacesInPlace() {
        let host = TabSurfaceHost()
        host.show(surface("a#1"))
        host.show(surface("b#2"))
        host.show(Surface(id: "a#1", title: "renamed") { Color.clear })
        #expect(host.tabs.map(\.title) == ["renamed", "b#2"])
    }

    @Test func removingTheSelectedTabSelectsANeighbor() {
        let host = TabSurfaceHost()
        for id in ["a#1", "b#2", "c#3"] { host.show(surface(id)) }
        host.selection = "b#2"
        host.remove(id: "b#2")
        #expect(host.selection == "c#3")
        host.remove(id: "c#3")
        #expect(host.selection == "a#1")
        host.remove(id: "nothing#9")
        #expect(host.selection == "a#1")
        host.remove(id: "a#1")
        #expect(host.selection == nil && host.tabs.isEmpty)
    }

    @Test func removingAnotherTabKeepsTheSelection() {
        let host = TabSurfaceHost()
        for id in ["a#1", "b#2", "c#3"] { host.show(surface(id)) }
        host.selection = "c#3"
        host.remove(id: "a#1")
        #expect(host.selection == "c#3")
    }

    @Test func adjacentTabsWrapAround() {
        let host = TabSurfaceHost()
        host.selectAdjacent(by: 1)
        #expect(host.selection == nil)
        for id in ["a#1", "b#2", "c#3"] { host.show(surface(id)) }
        host.selectAdjacent(by: -1)
        #expect(host.selection == "c#3")
        host.selectAdjacent(by: 1)
        #expect(host.selection == "a#1")
    }
}

struct OverlayModeTests {
    @Test func cyclesThroughThreeStates() {
        #expect(OverlayMode.interactive.next == .ghost)
        #expect(OverlayMode.ghost.next == .hidden)
        #expect(OverlayMode.hidden.next == .interactive)
    }

    @Test func onlyInteractiveTakesInput() {
        #expect(OverlayMode.allCases.map(\.opacity) == [1, 0.5, 0])
        #expect(OverlayMode.allCases.map(\.takesInput) == [true, false, false])
    }
}

struct AppSettingsTests {
    private func freshDefaults() -> UserDefaults {
        let name = "AppCoreTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func roundTripsThroughUserDefaults() {
        let defaults = freshDefaults()
        #expect(AppSettings.load(from: defaults) == AppSettings())
        for registry in [AppSettings.Registry.discovered(name: "studio"), .typed(endpoint: "10.0.0.2:5700"), .none] {
            let settings = AppSettings(registry: registry, advertiseHost: "10.0.0.9", overlayMode: .ghost)
            settings.save(to: defaults)
            #expect(AppSettings.load(from: defaults) == settings)
        }
    }

    @Test func unreadableSettingsGiveTheDefaults() {
        let defaults = freshDefaults()
        defaults.set(Data("nonsense".utf8), forKey: AppSettings.key)
        #expect(AppSettings.load(from: defaults) == AppSettings())
    }

    @Test func endpointsAreChecked() {
        #expect(validEndpoint(" 192.168.1.20:5700 ") == "192.168.1.20:5700")
        #expect(validEndpoint("studio.local:5700") == "studio.local:5700")
        #expect(validEndpoint("[fe80::1]:5700") == "[fe80::1]:5700")
        for bad in ["", "studio", "studio:", ":5700", "studio:0", "studio:70000", "fe80::1:5700", "a b:1"] {
            #expect(validEndpoint(bad) == nil, "\(bad)")
        }
    }
}

/// A sink that does nothing, for a host to serve.
final class NullSink: Sink {
    func configure(_ config: [String: JSONValue]) throws {}
    func reset() {}
    func runStateChanged(_ state: RunState) {}
    func receive(_ snapshot: Snapshot) {}
    func exit() async {}
}

let nullSpec = FactorySpec(name: "null", description: "Does nothing.", input: PortSpec(.single, 1)) { _ in NullSink() }

@MainActor
struct HostControllerTests {
    // Nothing listens on port 9, so registration just keeps retrying in the background.
    let a = HostController.Config(registry: "127.0.0.1:9", advertiseHost: "host-a")
    let b = HostController.Config(registry: "127.0.0.1:9", advertiseHost: "host-b")

    private func controller() -> HostController {
        HostController { config in
            try ComponentHost(specs: [nullSpec], listen: "127.0.0.1:0", advertiseHost: config.advertiseHost, registry: config.registry)
        }
    }

    @Test func startsRestartsAndStops() async {
        let host = controller()
        #expect(host.status == .stopped)
        host.want(a)
        await host.settle()
        let first = try? #require(host.endpoint)
        #expect(first?.hasPrefix("host-a:") == true)

        // Asking again for what's running changes nothing.
        host.want(a)
        await host.settle()
        #expect(host.endpoint == first)

        host.want(b)
        await host.settle()
        #expect(host.endpoint?.hasPrefix("host-b:") == true)

        host.want(nil)
        await host.settle()
        #expect(host.status == .stopped)
    }

    @Test func restartsOnRequest() async {
        let host = controller()
        host.restart()  // nothing wanted: nothing to do
        await host.settle()
        #expect(host.status == .stopped)
        host.want(a)
        await host.settle()
        let first = host.endpoint
        host.restart()
        await host.settle()
        // A new host, at a new port.
        #expect(host.endpoint != nil && host.endpoint != first)
        host.want(nil)
        await host.settle()
    }

    @Test func catchesUpWithTheLatestWish() async {
        let host = controller()
        host.want(a)
        host.want(nil)
        host.want(b)
        await host.settle()
        #expect(host.endpoint?.hasPrefix("host-b:") == true)
        host.want(nil)
        await host.settle()
    }

    @Test func reportsAHostThatCantStart() async {
        let host = HostController { config in
            try ComponentHost(specs: [nullSpec], listen: "not an endpoint", advertiseHost: config.advertiseHost, registry: config.registry)
        }
        host.want(a)
        await host.settle()
        guard case .failed(a, _) = host.status else {
            Issue.record("expected failed, got \(host.status)")
            return
        }
        // And it doesn't retry until asked for something else.
        host.want(nil)
        await host.settle()
        #expect(host.status == .stopped)
    }
}

@MainActor
struct AppModelTests {
    private func model() -> (AppModel, UserDefaults) {
        let name = "AppCoreTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (AppModel(defaults: defaults, specs: { _ in [nullSpec] }, browse: false), defaults)
    }

    @Test func waitsUntilAControlPlaneIsChosen() async {
        let (model, _) = model()
        await model.host.settle()
        #expect(model.host.status == .stopped)
        #expect(model.registryEndpoint == nil)
    }

    @Test func aTypedEndpointStartsTheHostAndIsSaved() async {
        let (model, defaults) = model()
        model.settings.registry = .typed(endpoint: "127.0.0.1:9")
        model.settings.advertiseHost = "10.1.2.3"
        await model.host.settle()
        #expect(model.host.endpoint?.hasPrefix("10.1.2.3:") == true)
        #expect(AppSettings.load(from: defaults).registry == .typed(endpoint: "127.0.0.1:9"))
        await model.shutDown()
        #expect(model.host.status == .stopped)
    }

    @Test func stopsWhileInactive() async {
        let (model, _) = model()
        model.settings.registry = .typed(endpoint: "127.0.0.1:9")
        await model.host.settle()
        #expect(model.host.endpoint != nil)
        model.setActive(false)
        await model.host.settle()
        #expect(model.host.status == .stopped)
        model.setActive(true)
        await model.host.settle()
        #expect(model.host.endpoint != nil)
        await model.shutDown()
    }

    @Test func theAdvertisedHostDefaultsToTheLANAddress() {
        let (model, _) = model()
        #expect(model.advertiseHost == (primaryLANAddress() ?? "localhost"))
        model.settings.advertiseHost = "studio.local"
        #expect(model.advertiseHost == "studio.local")
    }
}

struct EndpointTests {
    @Test func hostPortFormats() {
        #expect(hostPort(.hostPort(host: "192.168.1.5", port: 5700)) == "192.168.1.5:5700")
        // As NWConnection reports a LAN peer: with the interface it was reached on.
        #expect(hostPort(.hostPort(host: .ipv4(IPv4Address("192.168.1.5%en0")!), port: 5700)) == "192.168.1.5:5700")
        #expect(hostPort(.hostPort(host: "2001:db8::5", port: 5700)) == "[2001:db8::5]:5700")
        #expect(hostPort(.hostPort(host: "fe80::1%lo0", port: 5700)) == "[fe80::1]:5700")
        #expect(hostPort(.service(name: "x", type: "_tributaries._tcp", domain: "local.", interface: nil)) == nil)
    }
}

/// Advertises a service the way a control plane will, and finds it.
@MainActor
struct DiscoveryTests {
    @Test(.timeLimit(.minutes(1)))
    func findsAndResolvesAnAdvertisedControlPlane() async throws {
        let type = "_tribtest\(Int.random(in: 100...999))._tcp"
        let name = "test plane \(UUID().uuidString.prefix(6))"
        let listener = try NWListener(using: .tcp)
        listener.service = NWListener.Service(
            name: name, type: type,
            txtRecord: NWTXTRecord(["proto": "tributaries.v1", "description": "A test, in a test"])
        )
        listener.newConnectionHandler = { $0.cancel() }
        let port = Mutex<UInt16?>(nil)
        listener.stateUpdateHandler = { state in
            if case .ready = state { port.withLock { $0 = listener.port?.rawValue } }
        }
        listener.start(queue: .main)
        defer { listener.cancel() }

        let browser = ControlPlaneBrowser(type: type)
        browser.start()
        defer { browser.stop() }
        var plane: FoundControlPlane?
        for _ in 0..<200 {
            plane = browser.found.first { $0.name == name }
            if plane != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let found = try #require(plane)
        #expect(found.description == "A test, in a test")
        #expect(found.proto == "tributaries.v1" && found.compatible)

        let endpoint = try #require(await resolve(found.endpoint))
        let listening = try #require(port.withLock { $0 })
        #expect(endpoint.hasSuffix(":\(listening)"))
    }
}
