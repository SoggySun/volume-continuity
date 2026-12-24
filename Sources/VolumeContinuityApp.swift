import SwiftUI

@main
struct VolumeContinuityApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    #endif
    private let model = Model.shared

    var body: some Scene {
        #if os(macOS)
        Window("Volume Continuity", id: "main") {
            ContentView(model: model).frame(minWidth: 360, minHeight: 400)
                .modifier(GlassBox(outside: AnyShape(.rect)))  // the window cuts its own corners, to match its shadow
                .ignoresSafeArea()
                .containerBackground(.clear, for: .window)
                .toolbar {
                    ToolbarSpacer(.flexible)
                    ToolbarItem { OptionsMenu(model: model) }
                }
                // Without its window, the app is only in the menu bar.
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate()
                }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        .defaultSize(width: 460, height: 520)
        .windowStyle(.hiddenTitleBar)
        .commands { VolumeCommands(model: model) }
        #else
        WindowGroup {
            ContentView(model: model)
                .background { VolumeControlHost(control: model.volume.control) }
        }
        .commands { VolumeCommands(model: model) }
        #endif
    }
}

/// The menu in the menu bar, on the iPad too, with the shortcuts Music uses.
struct VolumeCommands: Commands {
    let model: Model

    var body: some Commands {
        CommandMenu("Volume") {
            Button("Turn Up") { change(0.05) }.keyboardShortcut(.upArrow)
            Button("Turn Down") { change(-0.05) }.keyboardShortcut(.downArrow)
            Button("Mute or Unmute") { change(nil) }.keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Divider()
            choice("All Devices", nil, key: "0")
            ForEach(Array(model.devices.prefix(9).enumerated()), id: \.element.id) { index, device in
                choice(device.name, device.id, key: Character("\(index + 1)"))
            }
        }
    }

    private func change(_ step: Double?) {
        Task { await model.change(model.selected, step: step) }
    }

    private func choice(_ name: String, _ device: String?, key: Character) -> some View {
        Toggle(name, isOn: Binding(get: { model.selected == device }, set: { _ in model.selected = device }))
            .keyboardShortcut(KeyEquivalent(key))
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var menuPanel: MenuPanel?
    private let dockIcon = DockIcon()

    func applicationWillFinishLaunching(_ notification: Notification) { Installer.run() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuPanel = MenuPanel(model: .shared)
        Task {
            for await level in Observations({ Model.shared.devices[0].level }) { dockIcon.level = level }  // this Mac is always first
        }
        // Opened by the system at login: stay in the menu bar instead of showing a window.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            NSApp.windows.first { $0.identifier?.rawValue == "main" }?.close()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
#endif
