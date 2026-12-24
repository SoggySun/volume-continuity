import Foundation

nonisolated enum DeviceKind: String, Codable, Sendable {
    case iPhone, iPad, mac

    var name: String {
        switch self {
        case .iPhone: "iPhone"
        case .iPad: "iPad"
        case .mac: "Mac"
        }
    }

    var symbol: String {
        switch self {
        case .iPhone: "iphone"
        case .iPad: "ipad"
        case .mac: "macbook"
        }
    }
}

/// One device as the app and the widgets show it.
nonisolated struct Device: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var kind: DeviceKind
    /// nil when the device's current output has no volume control.
    var level: Double?
    /// false while the device is known but away: switched off, on another network, or without the app running.
    var isReachable = true

    var isMuted: Bool { level == 0 }
    var isAdjustable: Bool { isReachable && level != nil }
}

/// The connected devices, and those seen before that are away now, in an order that does not change as they come and go.
nonisolated func shelved(known: [Device], connected: [Device]) -> [Device] {
    let away = known.filter { old in
        // Reinstalling the app gives a device a new id, so the same name and kind counts as the same device.
        !connected.contains { $0.id == old.id || ($0.kind == old.kind && $0.name == old.name) }
    }.map { old in
        var old = old
        old.isReachable = false
        return old
    }
    return (connected + away).sorted { ($0.kind.rawValue, $0.name, $0.id) < ($1.kind.rawValue, $1.name, $1.id) }
}

/// The devices that fit in `count` places, in the same order. Those that are away give way first.
nonisolated func fitting(_ devices: [Device], in count: Int) -> [Device] {
    let kept = Set((devices.filter(\.isReachable) + devices.filter { !$0.isReachable }).prefix(count).map(\.id))
    return devices.filter { kept.contains($0.id) }
}

/// The last known devices, written by the app and read by the widgets.
nonisolated enum DeviceStore {
    #if os(macOS)
    private static let group = "2HK6D32628.app.tarfee.volumelink"
    #else
    private static let group = "group.app.tarfee.volumelink"
    #endif

    static var devices: [Device] {
        get {
            guard let data = UserDefaults(suiteName: group)?.data(forKey: "devices") else { return [] }
            return (try? JSONDecoder().decode([Device].self, from: data)) ?? []
        }
        set { UserDefaults(suiteName: group)?.set(try? JSONEncoder().encode(newValue), forKey: "devices") }
    }
}

/// The same levels with the loudest moved to `loudest` and the others in proportion.
nonisolated func balanced(_ levels: [Double], loudest: Double) -> [Double] {
    let old = levels.max() ?? 0
    return levels.map { old == 0 ? loudest : $0 / old * loudest }
}
