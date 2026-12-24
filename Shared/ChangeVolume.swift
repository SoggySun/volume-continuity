import AppIntents

/// What a widget button does. As an audio intent it runs inside the app, which holds the connections.
struct ChangeVolume: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Change Volume"
    static let isDiscoverable = false

    /// nil means every device.
    @Parameter(title: "Device") var device: String?
    @Parameter(title: "Change By") var step: Double?
    @Parameter(title: "Set To") var level: Double?

    init() {}

    /// With neither a step nor a level, mutes or unmutes.
    init(_ device: String?, step: Double? = nil, level: Double? = nil) {
        self.device = device
        self.step = step
        self.level = level
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await Model.shared.settle(device)
        await Model.shared.change(device, step: step, level: level)
        #endif
        return .result()
    }
}

/// For Shortcuts, Siri and Spotlight.
struct SetDeviceVolume: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Set Volume"
    static let description = IntentDescription("Sets the volume of one of your devices, or all of them.")

    @Parameter(title: "Volume", description: "From 0 to 100.", inclusiveRange: (0, 100)) var percent: Int
    @Parameter(title: "Device", description: "Leave empty for all devices.") var device: DeviceEntity?

    static var parameterSummary: some ParameterSummary { Summary("Set volume to \(\.$percent)% on \(\.$device)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await Model.shared.settle(device?.id)
        guard await Model.shared.change(device?.id, level: Double(percent) / 100) else { throw NotConnected() }
        #endif
        return .result()
    }
}

/// For Control Center, the Action button, Shortcuts and Siri.
struct MuteVolume: SetValueIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Mute or Unmute"
    static let description = IntentDescription("Mutes or unmutes one of your devices, or all of them.")

    @Parameter(title: "Muted", default: true) var value: Bool
    @Parameter(title: "Device", description: "Leave empty for all devices.") var device: DeviceEntity?

    static var parameterSummary: some ParameterSummary { Summary("Set muted to \(\.$value) on \(\.$device)") }

    init() {}
    init(_ value: Bool, device: DeviceEntity? = nil) {
        self.device = device
        self.value = value
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await Model.shared.settle(device?.id)
        guard await Model.shared.change(device?.id, mute: value) else { throw NotConnected() }
        #endif
        return .result()
    }
}

struct NotConnected: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "That device isn’t connected. Open Volume Continuity on it and try again." }
}

nonisolated struct DeviceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Device"
    static let defaultQuery = DeviceQuery()

    let id: String
    let name: String
    let symbol: String

    init(_ device: Device) { (id, name, symbol) = (device.id, device.name, device.kind.symbol) }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbol))
    }
}

nonisolated struct DeviceQuery: EnumerableEntityQuery {
    func allEntities() async throws -> [DeviceEntity] { DeviceStore.devices.map(DeviceEntity.init) }
    func entities(for ids: [String]) async throws -> [DeviceEntity] {
        DeviceStore.devices.filter { ids.contains($0.id) }.map(DeviceEntity.init)
    }
    func suggestedEntities() async throws -> [DeviceEntity] { try await allEntities() }
}
