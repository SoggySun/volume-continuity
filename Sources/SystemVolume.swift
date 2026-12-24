import Foundation

#if os(iOS)
import AVFAudio
import MediaPlayer
import SwiftUI

/// iOS has no call that sets the volume, so this moves the slider inside Apple's own volume control.
/// A silent, mixable loop keeps the app awake so other devices can reach it while it is in the background.
final class SystemVolume: VolumeSource {
    var onChange: () -> Void = {}
    let control = MPVolumeView(frame: CGRect(x: -400, y: -400, width: 200, height: 40))

    private let session = AVAudioSession.sharedInstance()
    private var player: AVAudioPlayer?
    private var observers: [Any] = []

    init() {
        observers.append(session.observe(\.outputVolume) { [weak self] _, _ in
            Task { @MainActor in
                self?.onChange()
                try? await Task.sleep(for: .seconds(0.5))  // the slider can settle a little later
                self?.onChange()
            }
        })
        let center = NotificationCenter.default
        for name in [AVAudioSession.resumptionRecommendationNotification,  // after a phone call, for example
                     AVAudioSession.mediaServicesWereResetNotification,
                     UIApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stayAwake() }
            })
        }
        stayAwake()
    }

    /// `outputVolume` is rounded to 5%; the slider has the exact level, once it has caught up.
    var level: Double? {
        let rounded = Double(session.outputVolume)
        guard let exact = slider.map({ Double($0.value) }), abs(exact - rounded) < 0.03 else { return rounded }
        return exact
    }

    func set(_ level: Double) {
        guard let slider else { return }
        slider.setValue(Float(level), animated: false)
        slider.sendActions(for: .valueChanged)
        onChange()  // changes too small to move `outputVolume` are not reported
    }

    private var slider: UISlider? { control.subviews.lazy.compactMap { $0 as? UISlider }.first }

    private func stayAwake() {
        try? session.setCategory(.playback, options: .mixWithOthers)
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Self.silence)
        player?.numberOfLoops = -1
        player?.play()
    }

    /// Ten seconds of 8 kHz mono 16-bit silence as a WAV file.
    private static let silence: Data = {
        let rate: UInt32 = 8000, bytes = rate * 2 * 10
        var wav = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: "RIFF".utf8); add(36 + bytes)
        wav.append(contentsOf: "WAVEfmt ".utf8); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        wav.append(contentsOf: "data".utf8); add(bytes)
        wav.append(Data(count: Int(bytes)))
        return wav
    }()
}

/// The volume control only works while it is in a window. Having it there also hides the system volume overlay.
struct VolumeControlHost: UIViewRepresentable {
    let control: MPVolumeView
    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.isUserInteractionEnabled = false
        host.accessibilityElementsHidden = true
        host.addSubview(control)
        return host
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

#else
import AudioToolbox

/// Volume of whichever output the Mac is using right now.
final class SystemVolume: VolumeSource {
    var onChange: () -> Void = {}

    private var device = AudioObjectID(kAudioObjectUnknown)
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private lazy var deviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        MainActor.assumeIsolated { self?.follow() }
    }
    private lazy var volumeListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        MainActor.assumeIsolated { self?.onChange() }
    }

    init() {
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(Self.system, &address, .main, deviceListener)
        follow()
    }

    /// 0 while muted, so every device can show a single number.
    var level: Double? {
        guard let volume: Float32 = read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, 0) else { return nil }
        let muted: UInt32 = read(kAudioDevicePropertyMute, 0) ?? 0
        return muted == 1 ? 0 : Double(volume)
    }

    func set(_ level: Double) {
        write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(level))
        if level > 0 { write(kAudioDevicePropertyMute, UInt32(0)) }
    }

    /// Moves the listeners to the current default output.
    private func follow() {
        let watched = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
        for selector in watched {
            var address = Self.address(selector)
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, volumeListener)
        }
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(Self.system, &address, 0, nil, &size, &device)
        for selector in watched {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(device, &address, .main, volumeListener)
        }
        onChange()
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func read<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
        var address = Self.address(selector), value = initial, size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func write<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ value: T) {
        var address = Self.address(selector), value = value, settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return }
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
#endif
