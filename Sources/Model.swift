import Observation
import SwiftUI
import WidgetKit

/// Owns this device's volume and its link to the others.
@Observable
final class Model {
    static let shared = Model()

    let volume = SystemVolume()
    /// The device the panel and the menu commands control; nil means all of them.
    var selected: String?
    /// Set while this device is waiting to be paired.
    private(set) var pairing: Pairing?
    private(set) var isPaired: Bool
    private let link: Link
    private let id: String
    private let name: String
    private let kind: DeviceKind
    private var level: Double?
    /// Every other device seen so far, so one that is away keeps its place.
    private var known: [Device] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(known), forKey: "known") }
    }
    /// What to go back to when a device is turned up from silence.
    @ObservationIgnored private var beforeMute: [String: Double] = [:]
    @ObservationIgnored private let launch = Date.now

    private init() {
        #if os(macOS)
        name = Host.current().localizedName ?? "Mac"
        kind = .mac
        #else
        name = UIDevice.current.name
        kind = UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
        #endif
        let defaults = UserDefaults.standard
        id = defaults.string(forKey: "id") ?? UUID().uuidString
        defaults.set(id, forKey: "id")
        let key = PairingKey.saved
        isPaired = key != nil
        // Without the key, devices from before can no longer be reached.
        known = key == nil ? [] : defaults.data(forKey: "known").flatMap { try? JSONDecoder().decode([Device].self, from: $0) } ?? []

        link = Link(id: id, name: name, kind: kind, key: key ?? PairingKey.random(), local: volume)
        level = volume.level
        let broadcast = volume.onChange
        volume.onChange = { [weak self] in
            self?.level = self?.volume.level
            broadcast()
        }
        link.listen()
        link.browse()

        Task {
            try? await Task.sleep(for: .seconds(2))  // until the others have answered, they would all look away
            for await devices in Observations({ self.devices }) {
                remember(devices)
                publish(devices)
                try? await Task.sleep(for: .seconds(0.3))  // a drag is many changes; the widget needs the last one
            }
        }
    }

    /// This device first, then the others, including known ones that cannot be reached right now.
    var devices: [Device] {
        let connected = link.remotes.filter(\.isConnected).compactMap { remote in
            remote.state.map { Device(id: remote.id, name: $0.name, kind: $0.kind, level: remote.level) }
        }
        return [Device(id: id, name: name, kind: kind, level: level)] + shelved(known: known, connected: connected)
    }

    /// The person has not allowed the app to use the local network.
    var isBlocked: Bool { link.isBlocked }

    func forget(_ device: String) {
        known.removeAll { $0.id == device }
        if selected == device { selected = nil }
    }

    func pair() {
        let pairing = Pairing(offer: Offer(key: link.key, isShared: isPaired)) { [weak self] key in
            PairingKey.save(key)
            self?.isPaired = true
            self?.use(key)
        }
        self.pairing = pairing
        pairing.start()
        Task {
            try? await Task.sleep(for: .seconds(600))
            if self.pairing === pairing { stopPairing() }  // forgotten, with the code still on the screen
        }
    }

    func stopPairing() {
        pairing?.stop()
        pairing = nil
    }

    func unpair() {
        stopPairing()
        PairingKey.delete()
        isPaired = false
        use(PairingKey.random())
    }

    private func use(_ key: Data) {
        pairing = nil
        guard key != link.key else { return }
        selected = nil
        known = []
        link.use(key)
    }

    private func remember(_ devices: [Device]) {
        let others = Array(devices.dropFirst())
        guard others != known else { return }
        known = others
    }

    /// Call before levels start to move, so silence can be undone.
    func willChange(_ devices: [Device]) {
        for device in devices { if let level = device.level, level > 0 { beforeMute[device.id] = level } }
    }

    /// Where to start from when turning devices up or down together: from silence, the balance they had before it.
    func balance(of devices: [Device]) -> [Double] {
        let levels = devices.map { $0.level ?? 0 }
        return levels.contains { $0 > 0 } ? levels : devices.map { beforeMute[$0.id] ?? 0 }
    }

    func set(_ device: String, to level: Double) {
        let level = min(max(level, 0), 1)
        if device == id { volume.set(level) } else { link.remotes.first { $0.id == device }?.level = level }
    }

    /// The app may have been started just for a widget or Siri, so give the link a moment to find the device.
    func settle(_ device: String?) async {
        let deadline = (device == nil ? launch : .now) + 3
        while .now < deadline, devices.contains(where: { !$0.isReachable && (device == nil || $0.id == device) }) {
            try? await Task.sleep(for: .seconds(0.1))
        }
    }

    /// With neither a step nor a level: mutes, unmutes, or does whichever changes something.
    /// Returns false when there was nothing to change it on.
    @discardableResult
    func change(_ device: String?, step: Double? = nil, level: Double? = nil, mute: Bool? = nil) async -> Bool {
        let targets = devices.filter { (device == nil || $0.id == device) && $0.isAdjustable }
        let muting = mute ?? targets.contains { !$0.isMuted }  // several devices always end up the same way
        if step == nil { willChange(targets) }
        for target in targets {
            let current = target.level ?? 0
            if let step {
                // Land on whole steps, so devices that differ slightly line up.
                set(target.id, to: ((current + step) / abs(step)).rounded() * abs(step))
            } else if let level {
                set(target.id, to: level)
            } else if muting {
                set(target.id, to: 0)
            } else if current == 0 {
                set(target.id, to: beforeMute[target.id] ?? 0.3)
            }
        }
        try? await Task.sleep(for: .seconds(0.2))  // the new levels are reported back within this
        publish(devices)
        return !targets.isEmpty
    }

    private func publish(_ devices: [Device]) {
        let old = DeviceStore.devices
        guard devices != old else { return }
        DeviceStore.devices = devices
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        // The names Siri knows. The system allows only a few of these updates, so not on every volume change.
        if devices.map(\.name) != old.map(\.name) { VolumeShortcuts.updateAppShortcutParameters() }
    }
}
