import Foundation
import dnssd
import Network
import Observation

/// The volume of the device this app is running on.
protocol VolumeSource: AnyObject {
    /// 0...1, or nil when the current output has no volume control (HDMI, for example).
    var level: Double? { get }
    var onChange: () -> Void { get set }
    func set(_ level: Double)
}

/// What a device tells anyone connected to it. Sent on connect and on every volume change.
nonisolated struct DeviceState: Codable, Sendable {
    var name: String
    var kind: DeviceKind
    var level: Double?
}

nonisolated struct SetVolume: Codable, Sendable {
    var level: Double
}

/// Makes this device's volume available on the local network, and finds the other devices.
///
/// Each direction is its own connection: a device connects out to every device it wants to
/// control, and answers connections from devices that want to control it.
@Observable
final class Link {
    private(set) var remotes: [Remote] = []
    /// The person has turned off local network access for the app.
    private(set) var isBlocked = false

    @ObservationIgnored let local: any VolumeSource
    @ObservationIgnored private let id: String
    @ObservationIgnored private let name: String
    @ObservationIgnored private let kind: DeviceKind
    @ObservationIgnored private(set) var key: Data
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var controllers: [NWConnection] = []

    static let service = "_volumelink._tcp"

    init(id: String, name: String, kind: DeviceKind, key: Data, local: any VolumeSource) {
        self.id = id
        self.name = name
        self.kind = kind
        self.key = key
        self.local = local
        local.onChange = { [weak self] in self?.broadcast() }
    }

    /// Lets go of every device and looks for those with the new key.
    func use(_ key: Data) {
        self.key = key
        remotes.forEach { $0.disconnect() }
        remotes = []
        listen()
        browse()
    }

    // MARK: Being controlled

    func listen() {
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        controllers.forEach { $0.cancel() }
        guard let listener = try? NWListener(using: Self.parameters(key: key)) else { return retryListening() }
        self.listener = listener
        listener.service = .init(name: id, type: Self.service)
        listener.newConnectionHandler = { connection in
            MainActor.assumeIsolated { self.accept(connection) }
        }
        listener.stateUpdateHandler = { state in
            MainActor.assumeIsolated {
                if case .failed = state { self.retryListening() }
            }
        }
        listener.start(queue: .main)
    }

    private func retryListening() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            listen()
        }
    }

    private func accept(_ connection: NWConnection) {
        controllers.append(connection)
        connection.stateUpdateHandler = { [weak connection] state in
            MainActor.assumeIsolated {
                guard let connection else { return }
                switch state {
                case .ready:
                    connection.send(self.state)
                case .failed, .cancelled:
                    self.controllers.removeAll { $0 === connection }
                    connection.cancel()
                default: break
                }
            }
        }
        connection.receive(SetVolume.self) { self.local.set(min(max($0.level, 0), 1)) }
        connection.start(queue: .main)
    }

    private var state: DeviceState { DeviceState(name: name, kind: kind, level: local.level) }

    private func broadcast() {
        let state = state
        for connection in controllers where connection.state == .ready { connection.send(state) }
    }

    // MARK: Controlling others

    func browse() {
        browser?.stateUpdateHandler = nil
        browser?.cancel()
        let browser = NWBrowser(for: .bonjour(type: Self.service, domain: nil), using: .tcp)
        self.browser = browser
        browser.browseResultsChangedHandler = { results, _ in
            MainActor.assumeIsolated { self.update(results) }
        }
        browser.stateUpdateHandler = { state in
            MainActor.assumeIsolated {
                if case .waiting(.dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied))) = state {
                    self.isBlocked = true
                } else {
                    self.isBlocked = false
                }
                guard case .failed = state else { return }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    self.browse()
                }
            }
        }
        browser.start(queue: .main)
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        var found: [String: NWEndpoint] = [:]
        for result in results {
            if case .service(let name, _, _, _) = result.endpoint, name != id, !Pairing.isName(name) { found[name] = result.endpoint }
        }
        for remote in remotes where found[remote.id] == nil { remote.disconnect() }
        remotes.removeAll { found[$0.id] == nil }
        for (id, endpoint) in found.sorted(by: { $0.key < $1.key }) {
            if !remotes.contains(where: { $0.id == id }) { remotes.append(Remote(id: id)) }
            remotes.first { $0.id == id }?.connect(to: endpoint) { [key] in Self.parameters(key: key) }
        }
    }

    // MARK: Transport

    /// TLS with a pre-shared key: a device without the key can neither connect nor read the traffic.
    /// While pairing, a one-time key exchange comes on top, so a recording stays unreadable even to someone who learns the code.
    static func parameters(key: Data, isPairing: Bool = false) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let secret = key.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("VolumeLink".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(
            tls.securityProtocolOptions, secret as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(
            tls.securityProtocolOptions,
            tls_ciphersuite_t(rawValue: UInt16(isPairing ? TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256 : TLS_PSK_WITH_AES_128_GCM_SHA256))!)

        // A resumed session would skip the key check.
        sec_protocol_options_set_tls_resumption_enabled(tls.securityProtocolOptions, false)

        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true  // notices a device that left without saying goodbye
        tcp.keepaliveIdle = 30  // links stay open all day, so check rarely to spare the battery
        tcp.keepaliveInterval = 5
        tcp.keepaliveCount = 3

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
        return parameters
    }
}

/// Another device, as seen from this one.
@Observable
final class Remote: Identifiable {
    let id: String
    /// nil until the device has introduced itself, which needs the right key.
    private(set) var state: DeviceState?
    private(set) var isConnected = false
    /// The level the user just picked. Shown instead of the reported one until the device catches up.
    private var picked: Double?

    @ObservationIgnored private var connection: NWConnection?
    @ObservationIgnored private var unsent: Double?
    @ObservationIgnored private var isSending = false
    @ObservationIgnored private var release: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?

    init(id: String) { self.id = id }

    var level: Double? {
        get { picked ?? state?.level }
        set {
            guard let newValue, isConnected else { return }
            picked = newValue
            unsent = newValue
            flush()
            release?.cancel()
            release = Task {
                try? await Task.sleep(for: .seconds(0.6))
                if !Task.isCancelled { picked = nil }
            }
        }
    }

    /// Sends only the newest level once the previous one is out, so a fast drag never queues up.
    private func flush() {
        guard !isSending, let level = unsent, let connection else { return }
        unsent = nil
        isSending = true
        connection.send(SetVolume(level: level)) { [weak self] in
            guard let self, self.connection === connection else { return }
            isSending = false
            flush()
        }
    }

    func connect(to endpoint: NWEndpoint, using parameters: @escaping @MainActor () -> NWParameters) {
        guard connection == nil else { return }
        retry?.cancel()
        let connection = NWConnection(to: endpoint, using: parameters())
        self.connection = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard let self, let connection, self.connection === connection else { return }
                switch state {
                case .ready:
                    self.isConnected = true
                case .failed, .waiting, .cancelled:
                    self.disconnect()
                    self.retry = Task {
                        try? await Task.sleep(for: .seconds(2))
                        if !Task.isCancelled { self.connect(to: endpoint, using: parameters) }
                    }
                default: break
                }
            }
        }
        connection.receive(DeviceState.self) { [weak self] in self?.state = $0 }
        connection.start(queue: .main)
    }

    func disconnect() {
        retry?.cancel()
        let old = connection
        connection = nil
        old?.cancel()
        isConnected = false
        isSending = false
        unsent = nil
    }
}

extension NWConnection {
    func send(_ message: some Encodable, done: @escaping @MainActor () -> Void = {}) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        let context = ContentContext(
            identifier: "message", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        send(content: data, contentContext: context, completion: .contentProcessed { _ in
            MainActor.assumeIsolated { done() }
        })
    }

    /// Delivers every message of the given type; closes the connection when the other side goes away.
    func receive<Message: Decodable & SendableMetatype>(
        _ type: Message.Type, handler: @escaping @MainActor (Message) -> Void
    ) {
        receiveMessage { data, context, _, error in
            MainActor.assumeIsolated {
                let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                if error != nil || (metadata as? NWProtocolWebSocket.Metadata)?.opcode == .close {
                    self.forceCancel()
                    return
                }
                if let data, let message = try? JSONDecoder().decode(type, from: data) { handler(message) }
                self.receive(type, handler: handler)
            }
        }
    }
}
