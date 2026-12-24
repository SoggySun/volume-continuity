#if os(macOS)
import SwiftUI

/// The icon in the menu bar and the glass panel under it.
/// `MenuBarExtra` cannot do this: its window has a fixed grey background and corners that do not fit the controls inside.
final class MenuPanel: NSObject, NSWindowDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private static let size = CGSize(width: 340, height: 400)
    /// Around the panel, for the shadow of the glass.
    private static let margin = 40.0

    init(model: Model) {
        super.init()
        let image = NSImage(systemSymbolName: "hifispeaker.2.fill", accessibilityDescription: "Volume Continuity")
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: .leftMouseDown)  // opens on press, as every menu does

        panel.contentView = NSHostingView(rootView:
            ContentView(model: model, isMenu: true)
                .frame(width: Self.size.width, height: Self.size.height)
                .modifier(GlassBox())
                .padding(Self.margin)
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false  // the glass brings its own
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
    }

    @objc func toggle() {
        if panel.isVisible { return close() }
        guard let button = item.button, let window = button.window, let screen = window.screen ?? .main else { return }
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil)), margin = Self.margin, size = Self.size
        let x = min(max(icon.midX - size.width / 2, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - size.width - 8)
        let frame = CGRect(x: x, y: icon.minY - 6 - size.height, width: size.width, height: size.height)
        panel.setFrame(frame.insetBy(dx: -margin, dy: -margin), display: true)
        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
    }

    private func close() {
        panel.orderOut(nil)
        item.button?.highlight(false)
    }

    /// Clicked somewhere else. A click on the icon closes the panel through `toggle`.
    func windowDidResignKey(_ notification: Notification) {
        if let icon = item.button?.window?.frame, icon.contains(NSEvent.mouseLocation), NSEvent.pressedMouseButtons != 0 { return }
        close()
    }
}

/// The glass behind the panel and the window. The controls inside follow the corners of `shape`.
struct GlassBox: ViewModifier {
    private static let shape = RoundedRectangle(cornerRadius: 38, style: .continuous)
    var outside = AnyShape(shape)

    func body(content: Content) -> some View {
        content.containerShape(Self.shape).glassEffect(.regular, in: outside)
    }
}

/// Borderless windows do not take the keyboard unless they say so.
private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }  // Esc; the rest follows from no longer being key
}
#endif
