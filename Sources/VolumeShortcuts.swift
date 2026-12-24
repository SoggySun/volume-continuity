import AppIntents

struct VolumeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: MuteVolume(true), phrases: [
            "Mute everything with \(.applicationName)",
            "Mute \(\.$device) with \(.applicationName)",
        ], shortTitle: "Mute", systemImageName: "speaker.slash.fill")
        AppShortcut(intent: MuteVolume(false), phrases: [
            "Unmute everything with \(.applicationName)",
            "Unmute \(\.$device) with \(.applicationName)",
        ], shortTitle: "Unmute", systemImageName: "speaker.wave.2.fill")
        AppShortcut(intent: SetDeviceVolume(), phrases: [
            "Set the volume with \(.applicationName)",
            "Set the volume of \(\.$device) with \(.applicationName)",
        ], shortTitle: "Set Volume", systemImageName: "slider.horizontal.3")
    }
}
