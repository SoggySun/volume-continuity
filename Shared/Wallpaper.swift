import SwiftUI
import CoreText

nonisolated extension Color {
    /// The blue of the lit screens.
    static let volume = Color(red: 0.12, green: 0.47, blue: 1.00)
}

/// The picture on every drawn screen: light that stands as high as the volume, under a sleeping screen.
struct Wallpaper: View {
    /// 0 is dark, 1 is lit to the top.
    var level: Double

    private static let night = [Color(red: 0.03, green: 0.04, blue: 0.07), Color(red: 0.05, green: 0.06, blue: 0.10), Color(red: 0.03, green: 0.04, blue: 0.07)]
    private static let dusk = [Color(red: 0.05, green: 0.08, blue: 0.20), Color(red: 0.06, green: 0.12, blue: 0.28), Color(red: 0.04, green: 0.07, blue: 0.18)]
    private static let surface = [Color(red: 0.30, green: 0.62, blue: 1.00), Color(red: 0.52, green: 0.80, blue: 1.00), Color(red: 0.28, green: 0.55, blue: 1.00)]
    private static let water = [Color(red: 0.10, green: 0.40, blue: 0.95), Color(red: 0.16, green: 0.52, blue: 1.00), Color(red: 0.10, green: 0.28, blue: 0.86)]
    private static let floor = [Color(red: 0.08, green: 0.16, blue: 0.62), Color(red: 0.12, green: 0.34, blue: 0.90), Color(red: 0.24, green: 0.66, blue: 0.98)]

    var body: some View {
        let y = Float(1 - level) * 1.06  // silence is fully dark
        let deep = y + (1.15 - y) * 0.36
        // The surface dips a little in the middle, as water in a glass does.
        MeshGradient(width: 3, height: 5, points: [
            [0, -0.4], [0.5, -0.4], [1, -0.4],
            [0, y - 0.05], [0.5, y - 0.035], [1, y - 0.05],
            [0, y], [0.5, y + 0.015], [1, y],
            [0, deep], [0.6, deep - 0.06], [1, deep + 0.04],
            [0, 1.5], [0.4, 1.5], [1, 1.5],
        ], colors: Self.night + Self.dusk + Self.surface + Self.water + Self.floor)
    }
}

/// A whole number as an outline, so it can be made of glass. Counts through every number on the way.
nonisolated struct NumberShape: Shape {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let text = NSAttributedString(string: "\(Int(value.rounded()))", attributes: [.font: Self.font])
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(CTLineCreateWithAttributedString(text)) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            for (glyph, place) in zip(glyphs, places) {
                guard let letter = CTFontCreatePathForGlyph(Self.font, glyph, nil) else { continue }
                outline.addPath(letter, transform: CGAffineTransform(translationX: place.x, y: place.y))
            }
        }
        // Digits stand on the bottom of the rect at a fixed height; only a number too wide for it shrinks.
        let bounds = outline.boundingBoxOfPath, height = CTFontGetCapHeight(Self.font)
        guard bounds.width > 0, rect.height > 0 else { return Path() }
        let scale = min(rect.height / height, rect.width / bounds.width)
        return Path(outline).applying(CGAffineTransform(a: scale, b: 0, c: 0, d: -scale,
                                                        tx: rect.midX - bounds.midX * scale,
                                                        ty: rect.midY + height * scale / 2))
    }

    /// The rounded system font with digits of equal width, at a size that only sets precision.
    private static var font: CTFont {
        #if os(macOS)
        let base = NSFont.monospacedDigitSystemFont(ofSize: 100, weight: .semibold)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 100) } ?? base
        #else
        let base = UIFont.monospacedDigitSystemFont(ofSize: 100, weight: .semibold)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 100) } ?? base
        #endif
    }
}
