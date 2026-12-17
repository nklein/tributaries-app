import Foundation
import Logging
import Observation
import TributariesKit

/// Runs the one `ComponentHost`, restarting it whenever what's wanted changes.
///
/// Callers say what they want with `want(_:)`; the controller stops the old host
/// and starts a new one, one change at a time, and catches up with the latest
/// wish when a change arrives mid-restart.
@MainActor
@Observable
public final class HostController {
    /// Where to register, and the host this device is reached at.
    public struct Config: Equatable, Sendable {
        public var registry: String
        public var advertiseHost: String

        public init(registry: String, advertiseHost: String) {
            self.registry = registry
            self.advertiseHost = advertiseHost
        }
    }

    public enum Status: Equatable, Sendable {
        case stopped
        case starting(Config)
        /// Listening at `endpoint` and registering, retrying until the control plane answers.
        case serving(Config, endpoint: String)
        case failed(Config, message: String)
    }

    public private(set) var status: Status = .stopped

    @ObservationIgnored private let makeHost: (Config) throws -> ComponentHost
    @ObservationIgnored private var host: ComponentHost?
    /// What the host was last started with (nil once stopped), whether or not it worked.
    @ObservationIgnored private var applied: Config?
    @ObservationIgnored private var wanted: Config?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var restartRequested = false
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(makeHost: @escaping (Config) throws -> ComponentHost) {
        self.makeHost = makeHost
    }

    /// A controller that serves `specs` on every interface, at any free port.
    public convenience init(specs: [FactorySpec], logger: Logger = Logger(label: "tributaries")) {
        self.init { config in
            try ComponentHost(
                specs: specs, listen: "[::]:0", advertiseHost: config.advertiseHost,
                registry: config.registry, logger: logger
            )
        }
    }

    /// Runs a host with `config`, or none if it's nil. Returns at once.
    public func want(_ config: Config?) {
        wanted = config
        Task { await reconcile() }
    }

    /// Stops and starts the host again, if it's running or wanted, such as to register
    /// again with a control plane that restarted. Returns at once.
    public func restart() {
        guard wanted != nil else { return }
        restartRequested = true
        Task { await reconcile() }
    }

    /// Waits until the host matches the last `want`.
    public func settle() async {
        guard busy || applied != wanted || restartRequested else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// The endpoint the host is serving at, if it is.
    public var endpoint: String? {
        if case let .serving(_, endpoint) = status { endpoint } else { nil }
    }

    private func reconcile() async {
        guard !busy else { return }
        busy = true
        while applied != wanted || restartRequested {
            restartRequested = false
            let target = wanted
            if let host {
                self.host = nil
                await host.stop()
            }
            applied = nil
            status = .stopped
            if let target {
                status = .starting(target)
                do {
                    let host = try makeHost(target)
                    try await host.start()
                    self.host = host
                    status = .serving(target, endpoint: host.endpoint)
                } catch {
                    status = .failed(target, message: "\(error)")
                }
                applied = target
            }
        }
        busy = false
        let waiters = self.waiters
        self.waiters = []
        for waiter in waiters { waiter.resume() }
    }
}
