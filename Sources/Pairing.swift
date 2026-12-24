import CommonCrypto
import Foundation
import Network
import Observation

/// The key every paired device has. A device without it can neither connect nor listen in.
nonisolated enum PairingKey {
    /// Not in the keychain: macOS asks for the login password there after every update of an app without a certificate.
    private static let file = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier!).appending(path: "pairing key")

    /// nil until this device has been paired.
    static var saved: Data? { try? Data(contentsOf: file) }

    static func save(_ key: Data) {
        var file = file
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: file.path, contents: key, attributes: [.posixPermissions: 0o600])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
    }

    static func delete() { try? FileManager.default.removeItem(at: file) }

    static func random() -> Data { Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }) }
}

/// What two devices tell each other while they pair.
nonisolated struct Offer: Codable, Sendable {
    var key: Data
    /// Other devices have this key already.
    var isShared: Bool

    /// Both devices come to the same answer. The one that is already paired brings the other into its group.
    func agreed(with other: Offer, showsCode: Bool) -> Data {
        if isShared != other.isShared { return isShared ? key : other.key }
        return showsCode ? key : other.key
    }
}

/// Gives two devices the same key. Both show a code, and entering either one on the other device pairs them.
///
/// The code is stretched into the key of an encrypted connection, over which the real key is sent.
@Observable
final class Pairing {
    enum Progress { case ready, joining, failed }

    let code = String((0..<8).map { _ in alphabet.randomElement()! })
    private(set) var progress = Progress.ready

    @ObservationIgnored private let offer: Offer
    @ObservationIgnored private let done: (Data) -> Void
    /// Different every time, so nobody can work out keys for all codes in advance.
    @ObservationIgnored private let name = "pair-\(UUID())"
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var connections: [NWConnection] = []
    @ObservationIgnored private var others: [String: NWEndpoint] = [:]
    @ObservationIgnored private var entered = ""
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var isOver = false

    /// Pairing uses the same service as `Link`: macOS can hold on to an old list of allowed services after an update.
    static func isName(_ service: String) -> Bool { service.hasPrefix("pair-") }
    /// Without letters that look like digits.
    private static let alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

    init(offer: Offer, done: @escaping (Data) -> Void) {
        self.offer = offer
        self.done = done
    }

    func start() {
        Task { listen(with: await Self.key(code: code, name: name)) }
        let browser = NWBrowser(for: .bonjour(type: Link.service, domain: nil), using: .tcp)
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.update(results) }
        }
        browser.start(queue: .main)
    }

    private func listen(with key: Data) {
        guard !isOver, let listener = try? NWListener(using: Link.parameters(key: key, isPairing: true)) else { return }
        self.listener = listener
        listener.service = .init(name: name, type: Link.service)
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.exchange(over: connection, showsCode: true) }
        }
        listener.start(queue: .main)
    }

    func stop() {
        isOver = true
        timeout?.cancel()
        listener?.cancel()
        browser?.cancel()
        connections.forEach { $0.cancel() }
    }

    /// The code as it was meant: no spaces or dashes, and no letters that are not in any code.
    static func clean(_ code: String) -> String {
        code.uppercased()
            .replacing("O", with: "0").replacing("I", with: "1").replacing("L", with: "1")
            .filter(alphabet.contains)
    }

    func join(_ code: String) {
        guard progress != .joining, !isOver else { return }
        entered = Self.clean(code)
        progress = .joining
        for (name, endpoint) in others { attempt(name, at: endpoint) }
        // A device that refuses the code does not say so; the connection just never comes about.
        timeout = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, !isOver { progress = .failed }
        }
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        let old = others
        others = [:]
        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint, Self.isName(name), name != self.name else { continue }
            others[name] = result.endpoint
            if progress == .joining, old[name] == nil { attempt(name, at: result.endpoint) }
        }
    }

    /// Nearby devices do not say whose they are; only the one that shows the code accepts it.
    private func attempt(_ name: String, at endpoint: NWEndpoint) {
        let code = entered
        Task {
            let key = await Self.key(code: code, name: name)
            guard !isOver, progress == .joining else { return }
            let connection = NWConnection(to: endpoint, using: Link.parameters(key: key, isPairing: true))
            exchange(over: connection, showsCode: false)
        }
    }

    private func exchange(over connection: NWConnection, showsCode: Bool) {
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard let self, let connection else { return }
                switch state {
                case .ready:
                    connection.send(self.offer)
                case .failed, .waiting, .cancelled:
                    self.connections.removeAll { $0 === connection }
                    connection.cancel()
                default: break
                }
            }
        }
        connection.receive(Offer.self) { [weak self] in self?.finish($0, showsCode: showsCode) }
        connection.start(queue: .main)
    }

    private func finish(_ other: Offer, showsCode: Bool) {
        guard !isOver, other.key.count == offer.key.count else { return }
        isOver = true
        done(offer.agreed(with: other, showsCode: showsCode))
        Task {
            try? await Task.sleep(for: .seconds(1))  // the other device may still be receiving
            stop()
        }
    }

    /// Slow on purpose: guessing a code from a recorded connection takes this long per guess.
    @concurrent
    private nonisolated static func key(code: String, name: String) async -> Data {
        var key = Data(count: 32)
        let salt = Array(name.utf8)
        let status = key.withUnsafeMutableBytes {
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), code, code.utf8.count, salt, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, $0.bindMemory(to: UInt8.self).baseAddress, 32)
        }
        precondition(status == kCCSuccess)  // an all-zero key would let anyone in
        return key
    }
}
