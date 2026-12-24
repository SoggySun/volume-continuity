import SwiftUI
#if os(macOS)
import ServiceManagement
#endif

/// Your devices as they are, with their screens lit as far up as they are loud, and one glass panel to control them.
struct ContentView: View {
    let model: Model
    /// In the panel under the menu bar icon, which is made of glass itself.
    var isMenu = false
    /// Room for the names, which grow with the text size.
    @ScaledMetric(relativeTo: .footnote) private var label = 44.0
    #if os(macOS)
    private let isWide = false
    private var clip: AnyShape { isMenu ? AnyShape(ConcentricRectangle()) : AnyShape(.rect) }  // macOS cuts the corners of the window
    private let isFlat = false
    private var top: Double { isMenu ? 20 : 52 }  // below the title bar
    #else
    private let clip = Rectangle()
    private var top: Double { isWide ? 36 : 20 }
    @Environment(\.verticalSizeClass) private var heightClass
    private var isFlat: Bool { heightClass == .compact }
    @Environment(\.horizontalSizeClass) private var widthClass
    private var isWide: Bool { widthClass == .regular }
    #endif

    var body: some View {
        let devices = model.devices
        let target = devices.first { $0.id == model.selected }
        let isAlone = devices.count == 1
        // Alone, empty places show what else could stand here. Largest first, so a narrow window puts the Mac on the top shelf.
        let places = (devices.map { Place(kind: $0.kind, device: $0) }
            + (isAlone ? [.mac, .iPad, .iPhone].filter { $0 != devices[0].kind }.map { Place(kind: $0) } : []))
            .sorted { $0.kind.size.width > $1.kind.size.width }
        // An iPhone on its side has no height to spare, so the panel moves beside the devices.
        let layout = isFlat ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 12))
        layout {
            if let pairing = model.pairing {
                PairingView(model: model, pairing: pairing).transition(.opacity)
            } else {
                // Names stop growing where they would push the devices out; the panel shows the chosen one at full size.
                Shelf(sizes: places.map(\.kind.size), label: min(label, 64)) {
                    ForEach(places) { place in
                        if let device = place.device {
                            DeviceVolume(model: model, device: device, isSelected: target == nil ? nil : target?.id == device.id)
                                .transition(.scale(0.8, anchor: .bottom).combined(with: .opacity))
                        } else {
                            Awaited(kind: place.kind).padding(.bottom, min(label, 64)).transition(.opacity)
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                VStack(spacing: 12) {
                    if isAlone { Welcome(model: model) }
                    // Alone, this device is all there is to control.
                    ControlPanel(model: model, devices: devices, target: isAlone ? devices[0] : target, isMenu: isMenu)
                        .padding(.bottom, isWide || isFlat ? 12 : 0)
                }
                .frame(maxWidth: isFlat ? 320 : nil)
            }
        }
        .padding([.horizontal, .bottom], 12).padding(.top, top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .bottom)  // the panel follows the corners of the screen
        .background {
            Room(level: (target.map { [$0] } ?? devices).filter(\.isAdjustable).compactMap(\.level).max() ?? 0)
                .contentShape(.rect)
                .onTapGesture { model.selected = nil }
                .clipShape(clip)
                .ignoresSafeArea()
        }
        .animation(.smooth, value: devices.map(\.id))
        .animation(.smooth(duration: 0.4), value: model.selected)
        .animation(.smooth, value: model.pairing == nil)
    }
}

/// A place on the shelf, empty while no device of that kind has been found.
private struct Place: Identifiable {
    let kind: DeviceKind
    var device: Device?
    var id: String { device?.id ?? kind.rawValue }
}

/// The room the devices stand in. What is being controlled lights it from below, as high as it is loud,
/// so the glass panel always has something to bend.
private struct Room: View {
    let level: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            #if os(macOS)
            // The desktop shows through the glass; this keeps the names readable over a dark or bright one.
            isDark ? Color.black.opacity(0.25) : Color.white.opacity(0.6)
            #else
            RadialGradient(colors: [Color(white: isDark ? 0.17 : 1), Color(white: isDark ? 0.05 : 0.88)],
                           center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 700)
            #endif
            LinearGradient(colors: [.volume.opacity(0), .volume.opacity(isDark ? 0.45 : 0.4)], startPoint: .top, endPoint: .bottom)
                .scaleEffect(y: 0.25 + 0.75 * level, anchor: .bottom)
                .opacity(level == 0 ? 0 : 0.35 + 0.65 * level)
                .animation(.smooth(duration: 0.5), value: level)
        }
    }
}

/// Where another device will stand once it is found.
private struct Awaited: View {
    let kind: DeviceKind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFaint = false

    var body: some View {
        DeviceBody(kind: kind) { Color.black }
            .compositingGroup()
            .opacity(isFaint ? 0.12 : 0.28)
            .animation(.easeInOut(duration: 1.6).repeatForever(), value: isFaint)
            .onAppear { isFaint = !reduceMotion }
            .accessibilityHidden(true)
    }
}

private struct Welcome: View {
    let model: Model
    @Environment(\.openURL) private var openURL

    #if os(macOS)
    private let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!
    #else
    private let settings = URL(string: UIApplication.openSettingsURLString)!
    #endif

    var body: some View {
        VStack(spacing: 6) {
            Text(model.isBlocked ? "Local Network Is Off" : model.isPaired ? "Looking for Your Devices" : "Pair Your Devices")
                .font(.title3.weight(.semibold))
            Text(model.isBlocked ? "Volume Continuity can’t find your other devices until you allow it to use the local network."
                 : model.isPaired ? "Open Volume Continuity on your other devices. They appear here when they’re on the same Wi\u{2011}Fi."
                 : "Open Volume Continuity on another device on the same Wi\u{2011}Fi, and choose Pair a Device on both.")
                .font(.callout).foregroundStyle(.primary.opacity(0.7))
            Group {
                if model.isBlocked { Button("Open Settings") { openURL(settings) } } else { Button("Pair a Device", action: model.pair) }
            }
            .buttonStyle(.glass).padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 340)
        .padding(.bottom, 8)
    }
}

/// Drag up or down on the device to change its volume. Tap it to control it from the panel.
struct DeviceVolume: View {
    let model: Model
    let device: Device
    /// nil while no device is selected.
    let isSelected: Bool?

    @State private var dragStart: Double?
    /// Follows the finger while dragging, between the 1% steps that are sent.
    @State private var dragLevel: Double?
    /// How far a flick throws the level past where it was let go, before it springs back. Only for show.
    @State private var recoil = 0.0
    /// How far it is pulled past either end: up lifts the device off its shelf, down squashes it.
    @State private var stretch = 0.0
    /// At launch no device has answered yet; until they had the time, none is called away.
    @State private var hasWaited = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var label = 44.0
    #if os(macOS)
    @State private var scrollMonitor: Any?
    /// Where the fingers have scrolled to, past the ends too, how fast, and when.
    @State private var scroll: (target: Double, speed: Double, time: TimeInterval)?
    #endif

    private var level: Double { dragLevel ?? (device.isReachable ? device.level ?? 0 : 0) }
    /// Small devices take a longer pull than their height, so every one can be set to the percent.
    private static let pull = 320.0

    var body: some View {
        standing
            .task {
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(.smooth) { hasWaited = true }
            }
            .scaleEffect(isSelected == false ? 0.96 : 1, anchor: .bottom)
            .animation(dragLevel == nil ? .smooth(duration: 0.35) : .interactiveSpring(duration: 0.12), value: level)
            .animation(.smooth(duration: 0.9), value: device.isReachable)  // waking up takes a moment
            .sensoryFeedback(.selection, trigger: dragLevel.map { Int($0 * 20) }) { old, new in old != nil && new != nil }
            .sensoryFeedback(.impact, trigger: stretch != 0) { _, atEnd in atEnd }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()  // the name is underlined instead
            .onKeyPress(.upArrow) { nudge(0.02) }
            .onKeyPress(.downArrow) { nudge(-0.02) }
            .accessibilityElement()
            .accessibilityLabel("\(device.name) volume")
            .accessibilityValue(spokenLevel)
            .accessibilityAddTraits(isSelected == true ? .isSelected : [])
            .accessibilityAction(.default, select)
            .accessibilityAdjustableAction { _ = nudge($0 == .increment ? 0.05 : -0.05) }
        #if os(macOS)
            .onHover { hovers in hovers ? watchScrolling() : ignoreScrolling() }
            .onDisappear(perform: ignoreScrolling)
        #endif
    }

    /// The device over its name.
    private var standing: some View {
        GeometryReader { space in
            VStack(spacing: 8) {
                DeviceBody(kind: device.kind) { screen }
                    .shadow(color: .black.opacity(0.14), radius: 1.5, y: 1)
                    .shadow(color: .black.opacity(0.24), radius: 22, y: 14)
                    .scaleEffect(y: 1 + min(stretch, 0), anchor: .bottom)
                    .scaleEffect(dragLevel == nil || reduceMotion ? 1 : 1.04)
                    .animation(.bouncy(duration: 0.35), value: dragLevel == nil)
                    .offset(y: -max(stretch, 0) * 200)
                Text(device.name)
                    .font(.footnote.weight(.medium)).underline(isFocused)
                    .foregroundStyle(.primary.opacity(isSelected == false || !device.isReachable ? 0.6 : 1))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .frame(width: space.size.width + 20, height: label - 8, alignment: .top)
            }
            .frame(width: space.size.width)
            .contentShape(.rect.inset(by: -10))
            .gesture(drag(height: max(space.size.height, Self.pull)), isEnabled: device.isAdjustable)
            .onTapGesture(perform: select)
        }
    }

    private var spokenLevel: String {
        if !device.isReachable { return "Not connected" }
        return device.level?.formatted(.percent.precision(.fractionLength(0))) ?? "Set by the output"
    }

    private func select() { model.selected = isSelected == true ? nil : device.id }
    private func set(_ level: Double) { model.set(device.id, to: level) }

    /// Lit up to the level. Screens that are not selected go to sleep.
    private var screen: some View {
        GeometryReader { space in
            let level = level + recoil, size = space.size
            ZStack {
                Wallpaper(level: level)
                number(in: size).opacity(device.isReachable ? 1 : 0)
                Image(systemName: "wifi.slash")
                    .font(.system(size: min(size.width, size.height) * 0.2, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .opacity(device.isReachable || !hasWaited ? 0 : 1)
                Color.black.opacity(isSelected == false ? 0.6 : 0).allowsHitTesting(false)
            }
            .environment(\.colorScheme, .light)  // glass looks the same on the drawn screens in Dark Mode
        }
    }

    /// Glass, where the clock is on a lock screen.
    @ViewBuilder
    private func number(in space: CGSize) -> some View {
        let height = min(space.width * 0.27, space.height * 0.25)
        Group {
            if device.level != nil {
                let digits = NumberShape(value: level * 100)
                Color.clear.glassEffect(.regular.tint(.white.opacity(0.75)), in: digits)
                    .background { digits.fill(.white.opacity(0.75)) }
                    .environment(\.appearsActive, true)  // the Mac dims glass in windows behind others
                    .shadow(color: .black.opacity(0.18), radius: height * 0.08, y: height * 0.03)
            } else {
                Text("Fixed").font(.system(size: height * 0.7, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
        }
        .frame(width: space.width * 0.84, height: height)
        .padding(.top, space.height * 0.17)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func drag(height: Double) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = dragStart ?? begin()
                pull(to: start - value.translation.height / height)
            }
            .onEnded { release(speed: -$0.velocity.height / height) }
    }

    private func begin() -> Double {
        model.willChange([device])
        dragStart = level
        return level
    }

    /// Follows the finger. Past either end only the device itself gives a little.
    private func pull(to target: Double) {
        let new = min(max(target, 0), 1)
        stretch = reduceMotion ? 0 : 0.08 * tanh((target - new) * 3)  // gives less the further it is pulled
        let step = (new * 100).rounded() / 100, last = ((dragLevel ?? -1) * 100).rounded() / 100
        dragLevel = new
        if step != last { model.set(device.id, to: step) }
    }

    /// `speed` is in full ranges per second. It only shapes the recoil; the volume stays where it was let go.
    private func release(speed: Double) {
        let kick = stretch == 0 && abs(speed) > 0.3 ? 0.1 * tanh(speed / 1.5) : 0
        dragStart = nil
        dragLevel = nil
        withAnimation(.bouncy(duration: 0.45, extraBounce: 0.25)) { stretch = 0 }
        guard kick != 0, !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.1)) { recoil = kick } completion: {
            withAnimation(.bouncy(duration: 0.45, extraBounce: 0.25)) { recoil = 0 }
        }
    }

    private func nudge(_ step: Double) -> KeyPress.Result {
        guard device.isAdjustable, let level = device.level else { return .ignored }
        model.willChange([device])
        set(level + step)
        return .handled
    }

    #if os(macOS)
    /// Two fingers on the trackpad over a device move its volume the way the fingers go.
    private func watchScrolling() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.hasPreciseScrollingDeltas else { return event }  // a mouse wheel
            scroll(event)
            return nil
        }
    }

    private func ignoreScrolling() {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        if scroll != nil { scroll = nil; release(speed: 0) }
    }

    /// Momentum after the fingers lift is ignored, so a flick only recoils and never runs away to full volume.
    private func scroll(_ event: NSEvent) {
        guard event.momentumPhase.isEmpty else { return }
        if !event.phase.isDisjoint(with: [.ended, .cancelled]) {
            guard let scroll else { return }
            self.scroll = nil
            // Fingers that rested before lifting are not a flick.
            return release(speed: event.timestamp - scroll.time < 0.05 ? scroll.speed : 0)
        }
        let up = event.scrollingDeltaY * (event.isDirectionInvertedFromDevice ? -1 : 1) / Self.pull
        guard up != 0 else { return }
        if scroll == nil {
            // Not `device`: that is the one from when the pointer arrived.
            guard let now = model.devices.first(where: { $0.id == device.id }), now.isAdjustable, let level = now.level else { return }
            model.willChange([now])
            scroll = (level, 0, event.timestamp)
        }
        guard let last = scroll else { return }
        let target = last.target + up, elapsed = event.timestamp - last.time
        scroll = (target, elapsed > 0 ? up / elapsed : last.speed, event.timestamp)
        pull(to: target)
    }
    #endif
}

/// Controls every device at once, or the selected one.
struct ControlPanel: View {
    let model: Model
    let devices: [Device]
    let target: Device?
    var isMenu = false

    #if os(macOS)
    private static let corner = Edge.Corner.Style.fixed(8)
    #else
    private static let corner = Edge.Corner.Style.fixed(26)
    #endif
    @State private var dragLevel: Double?
    /// The devices and their levels when the drag began, so they keep their balance.
    @State private var before: (devices: [Device], levels: [Double]) = ([], [])

    private var controlled: [Device] { (target.map { [$0] } ?? devices).filter(\.isAdjustable) }
    private var isAway: Bool { target?.isReachable == false }
    private var status: LocalizedStringKey {
        let connected = devices.count { $0.isReachable }
        return if isAway { "Not connected" }
        else if target != nil || dragLevel != nil { "\(Int((level * 100).rounded()))%" }
        else if connected < devices.count { "\(connected) of \(devices.count) connected" }
        else { "\(devices.count) devices" }
    }
    /// For several devices, the loudest: turning it down never pushes another one up.
    private var level: Double { dragLevel ?? controlled.compactMap(\.level).max() ?? 0 }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: target?.kind.symbol ?? "macbook.and.iphone")
                    .font(.title3).dynamicTypeSize(...DynamicTypeSize.xLarge).contentTransition(.symbolEffect(.replace))
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(target?.name ?? "All Devices").font(.headline).lineLimit(1)
                    Text(status)
                        .font(.subheadline).monospacedDigit().foregroundStyle(.primary.opacity(0.7))
                }
                .contentTransition(.opacity)
                Spacer(minLength: 0)
                if let target, isAway {
                    Button("Forget") { model.forget(target.id) }
                        .font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(height: RoundButton.size)
                        .background(.fill.secondary, in: .capsule).contentShape(.capsule)
                        .accessibilityLabel("Forget \(target.name)")
                        .transition(.blurReplace)
                } else {
                    Button { change(nil) } label: {
                        Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill", variableValue: level)
                            .contentTransition(.symbolEffect(.replace)).modifier(RoundButton())
                    }
                    .accessibilityLabel(level == 0 ? "Unmute" : "Mute")
                    .disabled(controlled.isEmpty)
                    .transition(.blurReplace)
                }
                if model.selected != nil {
                    Button { model.selected = nil } label: { Image(systemName: "xmark").modifier(RoundButton()) }
                        .accessibilityLabel("Control all devices")
                        .transition(.blurReplace)
                }
                #if os(macOS)
                // One of the two, or the name does not fit.
                if isMenu, model.selected == nil { OptionsMenu(model: model, isMenu: true).menuStyle(.button).fixedSize().transition(.blurReplace) }
                #else
                if model.selected == nil, devices.count > 1 {
                    Button(action: model.pair) { Image(systemName: "plus").modifier(RoundButton()) }
                        .accessibilityLabel("Pair a Device")
                        .transition(.blurReplace)
                }
                #endif
            }
            .buttonStyle(.plain)
            if isAway, let target {
                Text("Open Volume Continuity on that \(target.kind.name) to connect it.")
                    .font(.subheadline).foregroundStyle(.primary.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .transition(.blurReplace)
            } else {
                volume.disabled(controlled.isEmpty).transition(.blurReplace)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 18)
        .frame(maxWidth: 480)
        .glassEffect(.regular, in: .rect(corners: .concentric(minimum: Self.corner), isUniform: true))
    }

    private var volume: some View {
        HStack(spacing: 2) {
            step("speaker.minus.fill", "Turn down", -0.01)
            Slider(value: Binding(get: { level }, set: drag), in: 0...1) { Text("Volume") } onEditingChanged: { editing in
                before = editing ? (controlled, model.balance(of: controlled)) : ([], [])
                if editing { model.willChange(controlled) } else { dragLevel = nil }
            }
            .labelsHidden()
            .accessibilityValue(Text(level, format: .percent.precision(.fractionLength(0))))
            .animation(dragLevel == nil ? .smooth(duration: 0.35) : nil, value: level)
            step("speaker.plus.fill", "Turn up", 0.01)
        }
    }

    private func drag(to new: Double) {
        let new = (new * 100).rounded() / 100
        guard !before.devices.isEmpty, new != dragLevel else { return }
        dragLevel = new
        for (device, level) in zip(before.devices, balanced(before.levels, loudest: new)) {
            model.set(device.id, to: level)
        }
    }

    /// Hold to keep going.
    private func step(_ symbol: String, _ label: LocalizedStringKey, _ step: Double) -> some View {
        Button { change(step) } label: {
            Image(systemName: symbol).dynamicTypeSize(...DynamicTypeSize.xLarge).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(.primary.opacity(0.7))
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private func change(_ step: Double?) {
        Task { await model.change(target?.id, step: step) }
    }
}

#if os(macOS)
struct OptionsMenu: View {
    let model: Model
    /// Next to the round buttons of the panel, not in a toolbar.
    var isMenu = false
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Menu {
            if isMenu {
                // The same as opening the app again from Finder, which brings its window back.
                Button("Open Window") { NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: .init()) }
            }
            Button("Pair a Device…", action: model.pair)
            Toggle("Open at Login", isOn: $opensAtLogin)
            Button("Quit Volume Continuity") { NSApp.terminate(nil) }
        } label: {
            if isMenu { Image(systemName: "ellipsis").modifier(RoundButton()) } else { Image(systemName: "ellipsis") }
        }
        .menuIndicator(.hidden)
        .accessibilityLabel("Options")
        .onChange(of: opensAtLogin) { _, on in
            try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
#endif

/// The same quiet circle on every platform; the system's bordered buttons and menus differ on the Mac.
private struct RoundButton: ViewModifier {
    #if os(macOS)
    static let size = 30.0
    #else
    static let size = 40.0
    #endif

    func body(content: Content) -> some View {
        content.font(.body.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.xLarge).frame(width: Self.size, height: Self.size)
            .background(.fill.secondary, in: .circle).contentShape(.circle)
    }
}
