import Foundation
import Network
import Observation
import Synchronization

/// The DNS-SD service type control planes advertise.
public let controlPlaneServiceType = "_tributaries._tcp"

/// A control plane found on the local network.
public struct FoundControlPlane: Identifiable, Equatable, Sendable {
    /// The DNS-SD service name, such as the control plane's host name.
    public var name: String
    /// The TXT record's free-text `description`, if any.
    public var description: String?
    /// The TXT record's `proto`, such as `tributaries.v1`.
    public var proto: String?
    public var endpoint: NWEndpoint

    public var id: String { name }

    /// Whether it speaks the protocol this app does. One that doesn't say is given
    /// the benefit of the doubt.
    public var compatible: Bool { proto == nil || proto == "tributaries.v1" }
}

/// Browses the local network for control planes with `NWBrowser`.
@MainActor
@Observable
public final class ControlPlaneBrowser {
    /// What's on the network now, by name.
    public private(set) var found: [FoundControlPlane] = []
    /// Why browsing isn't working, such as local network access being denied.
    public private(set) var problem: String?
    /// Called after `found` changes.
    @ObservationIgnored public var onChange: (() -> Void)?

    @ObservationIgnored private var browser: NWBrowser?
    private let type: String

    public init(type: String = controlPlaneServiceType) {
        self.type = type
    }

    public func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.update(results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case let .failed(error), let .waiting(error):
                    self?.problem = "Can't search the local network: \(error.localizedDescription)"
                case .ready:
                    self?.problem = nil
                default:
                    break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    public func stop() {
        browser?.cancel()
        browser = nil
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        var found: [FoundControlPlane] = []
        for result in results {
            guard case let .service(name, _, _, _) = result.endpoint else { continue }
            var txt: [String: String] = [:]
            if case let .bonjour(record) = result.metadata { txt = record.dictionary }
            let plane = FoundControlPlane(name: name, description: txt["description"], proto: txt["proto"], endpoint: result.endpoint)
            // The same service can show up once per interface: keep one.
            if !found.contains(where: { $0.name == name }) { found.append(plane) }
        }
        found.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard found != self.found else { return }
        self.found = found
        onChange?()
    }
}

/// Finds the `host:port` a DNS-SD service is at, by connecting to it and asking the
/// connection where it went. IPv4 first, since it needs no scope; IPv6 if that
/// fails. Nil if it can't be reached within `timeout`.
public func resolve(_ endpoint: NWEndpoint, timeout: Duration = .seconds(3)) async -> String? {
    if let found = await resolve(endpoint, ipv4Only: true, timeout: timeout) { return found }
    return await resolve(endpoint, ipv4Only: false, timeout: timeout)
}

private func resolve(_ endpoint: NWEndpoint, ipv4Only: Bool, timeout: Duration) async -> String? {
    let parameters = NWParameters.tcp
    if ipv4Only, let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
        ip.version = .v4
    }
    let connection = NWConnection(to: endpoint, using: parameters)
    let done = Mutex(false)
    return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
        let finish: @Sendable (String?) -> Void = { answer in
            let first = done.withLock { done in
                defer { done = true }
                return !done
            }
            guard first else { return }
            connection.cancel()
            continuation.resume(returning: answer)
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                finish(connection.currentPath?.remoteEndpoint.flatMap(hostPort))
            case .failed, .cancelled:
                finish(nil)
            default:
                break
            }
        }
        let queue = DispatchQueue(label: "tributaries.resolve")
        connection.start(queue: queue)
        let (seconds, attoseconds) = timeout.components
        queue.asyncAfter(deadline: .now() + Double(seconds) + Double(attoseconds) / 1e18) { finish(nil) }
    }
}

/// An endpoint as `host:port`, with an IPv6 host in brackets.
func hostPort(_ endpoint: NWEndpoint) -> String? {
    guard case let .hostPort(host, port) = endpoint else { return nil }
    // Network gives an address with the interface it was found on, such as
    // 192.168.1.5%en0. gRPC can't resolve that, and doesn't need it: drop it.
    func unscoped(_ address: CustomDebugStringConvertible) -> String {
        let text = "\(address)"
        return text.firstIndex(of: "%").map { String(text[..<$0]) } ?? text
    }
    switch host {
    case let .ipv4(address):
        return "\(unscoped(address)):\(port.rawValue)"
    case let .ipv6(address):
        return "[\(unscoped(address))]:\(port.rawValue)"
    case let .name(name, _):
        return "\(name):\(port.rawValue)"
    @unknown default:
        return nil
    }
}
