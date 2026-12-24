#if os(macOS)
import AppKit

/// The Dock icon, filled with light as high as this Mac's volume.
/// It mixes two pictures of the app icon, one empty and one full, which `Logo/mac-icon/install_icon.py` renders.
final class DockIcon: NSObject {
    private static let styleKey = "AppleIconAppearanceTheme"
    private var watching: [Any] = []

    /// nil when the current output has no volume of its own.
    var level: Double? { didSet { if level != oldValue { draw() } } }

    override init() {
        super.init()
        watching.append(NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.draw() }
        })
        UserDefaults.standard.addObserver(self, forKeyPath: Self.styleKey, context: nil)
    }

    nonisolated override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        Task { @MainActor in self.draw() }
    }

    /// Which picture fits the icon style chosen in System Settings; nil for clear and tinted icons, which only the system can draw.
    nonisolated static func isDark(style: String?, systemIsDark: Bool) -> Bool? {
        switch style {
        case nil, "RegularLight": false
        case "RegularDark": true
        case "RegularAutomatic": systemIsDark
        default: nil
        }
    }

    private func draw() {
        let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard let level, let dark = Self.isDark(style: UserDefaults.standard.string(forKey: Self.styleKey), systemIsDark: systemIsDark)
        else { return NSApp.applicationIconImage = nil }  // back to the still icon
        NSApp.applicationIconImage = Self.image(level: level, dark: dark)
    }

    static func image(level: Double, dark: Bool) -> NSImage {
        NSImage(size: NSSize(width: 256, height: 256), flipped: false) { canvas in
            NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
                let tile = canvas.insetBy(dx: 25, dy: 25)  // the margin every Mac icon has
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowColor = .black.withAlphaComponent(0.3)
                shadow.shadowBlurRadius = 6
                shadow.set()
                NSImage(resource: .dockEmpty).draw(in: tile)
                NSGraphicsContext.restoreGraphicsState()
                guard level > 0 else { return }

                // The surface dips a little in the middle, as on the screens in the app.
                let y = tile.minY + tile.height * level, dip = level < 1 ? 4.0 : 0
                let light = NSBezierPath()
                light.move(to: NSPoint(x: tile.minX, y: canvas.minY))
                light.line(to: NSPoint(x: tile.minX, y: y + dip))
                light.curve(to: NSPoint(x: tile.maxX, y: y + dip), controlPoint: NSPoint(x: tile.midX, y: y - 2 * dip))
                light.line(to: NSPoint(x: tile.maxX, y: canvas.minY))
                light.addClip()
                NSImage(resource: .dockFull).draw(in: tile)
                // Brightest at the surface. Only where the icon is, not in its corners.
                NSGraphicsContext.current?.compositingOperation = .sourceAtop
                NSGradient(starting: NSColor(red: 0.66, green: 0.86, blue: 1, alpha: 0.9), ending: NSColor(red: 0.36, green: 0.70, blue: 1, alpha: 0))?
                    .draw(in: NSRect(x: tile.minX, y: y - 34, width: tile.width, height: 34 + dip), angle: -90)
            }
            return true
        }
    }
}
#endif
