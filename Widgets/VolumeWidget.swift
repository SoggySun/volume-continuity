import AppIntents
import SwiftUI
import WidgetKit

@main
struct VolumeWidgets: WidgetBundle {
    var body: some Widget {
        VolumeWidget()
        MuteControl()
    }
}

/// Small is laid out like Apple's Batteries widget; the larger ones draw the devices as the app does.
struct VolumeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "volume", provider: Provider()) { entry in
            VolumeWidgetView(devices: entry.devices)
                .tint(.volume)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Volume")
        .description("See and change the volume of all your devices.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// Mutes one device, or all of them, from Control Center, the Lock Screen or the Action button.
struct MuteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "mute", provider: MuteProvider()) { state in
            ControlWidgetToggle(state.name, isOn: state.isMuted, action: MuteVolume(false, device: state.device)) { isMuted in
                Label(isMuted ? "Muted" : state.status, systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }
            .tint(.volume)
        }
        .displayName("Mute")
        .description("Mutes and unmutes the device you choose. Leave it empty for all devices.")
        .promptsForUserConfiguration()
    }
}

struct ChooseDevice: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Device"
    @Parameter(title: "Device", description: "Leave empty for all devices.") var device: DeviceEntity?
}

nonisolated struct MuteProvider: AppIntentControlValueProvider {
    struct State {
        var device: DeviceEntity?
        var name: String
        var isMuted: Bool
        var status: String
    }

    func previewValue(configuration: ChooseDevice) -> State {
        State(device: nil, name: configuration.device?.name ?? "All Devices", isMuted: false, status: "On")
    }

    func currentValue(configuration: ChooseDevice) async throws -> State {
        let chosen = configuration.device
        let devices = DeviceStore.devices.filter { (chosen == nil || $0.id == chosen?.id) && $0.isAdjustable }
        let loudest = devices.compactMap(\.level).max()
        return State(device: chosen, name: chosen?.name ?? "All Devices", isMuted: loudest == 0,
                     status: loudest.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "Not Connected")
    }
}

nonisolated struct Entry: TimelineEntry {
    let date = Date()
    let devices: [Device]
}

/// The app reloads the widget whenever a volume changes, so there is only ever one entry.
nonisolated struct Provider: TimelineProvider {
    static let sample = [
        Device(id: "1", name: "iPhone", kind: .iPhone, level: 0.6),
        Device(id: "2", name: "iPad", kind: .iPad, level: 0.35),
        Device(id: "3", name: "MacBook", kind: .mac, level: 0.8),
    ]

    func placeholder(in context: Context) -> Entry { Entry(devices: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let devices = DeviceStore.devices
        completion(Entry(devices: devices.isEmpty && context.isPreview ? Self.sample : fitting(devices, in: 4)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(devices: fitting(DeviceStore.devices, in: 4))], policy: .never))
    }
}

private extension Device {
    var spoken: String {
        "\(name), " + (isReachable ? level?.formatted(.percent.precision(.fractionLength(0))) ?? "set by the output" : "not connected")
    }
}

struct VolumeWidgetView: View {
    let devices: [Device]
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if devices.isEmpty {
            Text("Open Volume Continuity to find your devices.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        } else {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
    }

    /// Up to four rings; tapping one mutes or unmutes that device.
    private var small: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach([0, 2], id: \.self) { row in
                GridRow {
                    ForEach([row, row + 1], id: \.self) { index in
                        if index < devices.count { Ring(device: devices[index]) } else { Ring(device: nil) }
                    }
                }
            }
        }
    }

    /// Tap a screen where the volume should be; its bottom edge mutes.
    private var medium: some View {
        HStack(spacing: 14) {
            ForEach(devices) { device in
                VStack(spacing: 10) {
                    LitDevice(device: device, showsNumber: true)
                        .accessibilityElement().accessibilityLabel(device.spoken)
                        .overlay { LevelZones(device: device, axis: .vertical, stops: 10) }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    HStack(spacing: 8) {
                        StepButton(device: device.id, name: device.name, step: -0.02)
                        StepButton(device: device.id, name: device.name, step: 0.02)
                    }
                }
                .disabled(!device.isAdjustable)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var large: some View {
        VStack(spacing: 0) {
            ForEach(devices) { device in
                HStack(spacing: 12) {
                    Button(intent: ChangeVolume(device.id)) {
                        LitDevice(device: device).frame(width: 56, height: 50).contentShape(.rect)
                    }
                    .buttonStyle(.plain).disabled(!device.isAdjustable)
                    .accessibilityLabel(device.isMuted ? "Unmute \(device.name)" : "Mute \(device.name)")
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(device.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            Spacer()
                            Percent(level: device.isReachable ? device.level : nil).font(.subheadline).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            StepButton(device: device.id, name: device.name, step: -0.02)
                            LevelSlider(device: device).frame(height: 32)
                            StepButton(device: device.id, name: device.name, step: 0.02)
                        }
                        .disabled(!device.isAdjustable)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text("All Devices").font(.subheadline.weight(.medium))
                Spacer()
                Button(intent: ChangeVolume(nil)) {
                    Image(systemName: "speaker.slash.fill").modifier(RoundLabel())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mute or unmute all devices")
                StepButton(device: nil, name: "All devices", step: -0.05)
                StepButton(device: nil, name: "All devices", step: 0.05)
            }
            .padding(.top, 12)
        }
    }
}

/// The Batteries ring, with the device in the middle. Tap to mute or unmute.
struct Ring: View {
    let device: Device?

    var body: some View {
        if let device, device.isReachable, let level = device.level {
            Button(intent: ChangeVolume(device.id)) { ring(device.kind.symbol, level) }
                .buttonStyle(.plain)
                .accessibilityLabel(device.spoken)
                .accessibilityHint(device.isMuted ? "Unmutes" : "Mutes")
        } else {
            ring(device?.kind.symbol, 0).opacity(device == nil ? 1 : 0.5)
                .accessibilityElement().accessibilityLabel(device?.spoken ?? "").accessibilityHidden(device == nil)
        }
    }

    private func ring(_ symbol: String?, _ level: Double) -> some View {
        GeometryReader { space in
            let size = min(space.size.width, space.size.height), line = size * 0.11
            ZStack {
                Circle().stroke(.fill.secondary, lineWidth: line)
                Circle().trim(from: 0, to: level)
                    .stroke(.tint, style: .init(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.36))
                        .foregroundStyle(level == 0 ? .secondary : .primary)
                }
            }
            .padding(line / 2)
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .contentShape(.rect)
    }
}

struct Percent: View {
    let level: Double?
    var body: some View {
        Group {
            if let level {
                Text(level, format: .percent.precision(.fractionLength(0))).contentTransition(.numericText(value: level))
            } else {
                Text("–")
            }
        }
        .monospacedDigit()
    }
}

/// The same quiet circle as in the app. Sized by hand: the system style is too wide for four devices side by side.
struct RoundLabel: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.caption.weight(.bold)).frame(width: 28, height: 28)
            .background(.fill.secondary, in: .circle).contentShape(.circle)
    }
}

struct StepButton: View {
    let device: String?
    let name: String
    let step: Double

    var body: some View {
        Button(intent: ChangeVolume(device, step: step)) {
            Image(systemName: step < 0 ? "minus" : "plus").modifier(RoundLabel())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(step < 0 ? "\(name) down" : "\(name) up")
    }
}

/// The device with its screen lit to its volume. On tinted and clear Home Screens, where colours are lost, only an outline and the level.
struct LitDevice: View {
    let device: Device
    var showsNumber = false
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var level: Double { device.isReachable ? device.level ?? 0 : 0 }

    var body: some View {
        Group {
            if renderingMode == .fullColor {
                DeviceBody(kind: device.kind) { Wallpaper(level: level).overlay { number.foregroundStyle(.white) } }
            } else {
                GeometryReader { space in
                    let shape = RoundedRectangle(cornerRadius: min(space.size.width, space.size.height) * 0.14, style: .continuous)
                    Rectangle().fill(.fill.quaternary)
                        .overlay { Rectangle().opacity(0.28).offset(y: space.size.height * (1 - level)).widgetAccentable() }
                        .overlay { number }
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(.primary.opacity(0.4)) }
                }
            }
        }
        .aspectRatio(device.kind.size, contentMode: .fit)
        .animation(.smooth, value: level)
    }

    @ViewBuilder
    private var number: some View {
        if showsNumber, device.isAdjustable {
            GeometryReader { space in
                NumberShape(value: level * 100)
                    .frame(width: space.size.width * 0.84, height: min(space.size.width * 0.29, space.size.height * 0.27))
                    .padding(.top, space.size.height * 0.17)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }
}

/// Widgets only get taps, never drags, so a slider is a drawing under a row of clear buttons: tap where the volume should be.
struct LevelZones: View {
    let device: Device
    let axis: Axis
    let stops: Int

    var body: some View {
        let zones = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        zones {
            ForEach(0...stops, id: \.self) { index in
                let value = Double(axis == .horizontal ? index : stops - index) / Double(stops)
                Button(intent: ChangeVolume(device.id, level: value)) {
                    Color.clear.contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityHidden(true)  // the buttons for louder and quieter do the same without 21 stops
    }
}

struct LevelSlider: View {
    let device: Device

    var body: some View {
        GeometryReader { space in
            let knob = 24.0, travel = (space.size.width - knob) * (device.level ?? 0)
            ZStack(alignment: .leading) {
                Capsule().fill(.fill.secondary).frame(height: 6)
                Capsule().fill(.tint).frame(width: knob / 2 + travel, height: 6).widgetAccentable()
                Capsule().fill(.white).shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                    .frame(width: knob, height: 16)
                    .offset(x: travel)
            }
            .frame(maxHeight: .infinity)
        }
        .overlay { LevelZones(device: device, axis: .horizontal, stops: 20) }
        .animation(.smooth, value: device.level)
    }
}
