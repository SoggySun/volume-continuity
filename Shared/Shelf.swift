import SwiftUI

nonisolated extension DeviceKind {
    /// Real size in millimetres. The Mac is open, seen from the front.
    // shortcut: one model per kind (iPhone 15, iPad Pro 11, MacBook Pro 14), send the real size over the link if others matter.
    var size: CGSize {
        switch self {
        case .iPhone: CGSize(width: 71.6, height: 147.6)
        case .iPad: CGSize(width: 177.5, height: 249.7)
        case .mac: CGSize(width: 336, height: 229)
        }
    }
}

/// Stands devices side by side at true relative size, on as many shelves as makes them largest.
nonisolated struct Shelf: Layout {
    /// One per subview, in millimetres.
    var sizes: [CGSize]
    /// Height under each device for its name.
    var label = 44.0
    private static let gap = CGSize(width: 24, height: 10)

    /// Points per millimetre, and which devices go on which shelf.
    func arrangement(in space: CGSize) -> (scale: Double, rows: [Range<Int>]) {
        var best = (scale: 0.0, rows: [Range<Int>]())
        guard !sizes.isEmpty else { return best }
        for breaks in 0..<(1 << min(sizes.count - 1, 8)) {  // each bit starts a new shelf after that device
            var rows: [Range<Int>] = [], start = 0
            for index in sizes.indices where index == sizes.count - 1 || breaks & (1 << index) != 0 {
                rows.append(start..<index + 1)
                start = index + 1
            }
            let widths = rows.map { row in
                (space.width - Self.gap.width * Double(row.count)) / sizes[row].reduce(0) { $0 + $1.width }
            }
            let height = (space.height - Double(rows.count) * label - Double(rows.count - 1) * Self.gap.height)
                / rows.reduce(0) { $0 + tallest($1) }
            let scale = max(min(widths.min() ?? 0, height), 0)
            if scale > best.scale { best = (scale, rows) }
        }
        return best
    }

    private func tallest(_ row: Range<Int>) -> Double { Double(sizes[row].map(\.height).max() ?? 0) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (scale, rows) = arrangement(in: bounds.size)
        let heights = rows.map { tallest($0) * scale + label }
        var y = bounds.midY - (heights.reduce(0, +) + Self.gap.height * Double(rows.count - 1)) / 2
        for (row, height) in zip(rows, heights) {
            y += height
            let width = sizes[row].reduce(0) { $0 + $1.width } * scale + Self.gap.width * Double(row.count - 1)
            var x = bounds.midX - width / 2
            for index in row {
                let size = CGSize(width: sizes[index].width * scale, height: sizes[index].height * scale + label)
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .bottomLeading, proposal: ProposedViewSize(size))
                x += size.width + Self.gap.width
            }
            y += Self.gap.height
        }
    }
}

/// A plain drawing of the device around whatever its screen shows.
struct DeviceBody<Screen: View>: View {
    let kind: DeviceKind
    @ViewBuilder let screen: Screen

    var body: some View {
        GeometryReader { space in
            let mm = space.size.height / kind.size.height
            switch kind {
            case .iPhone:
                slab(mm, corner: 11.5, rim: 0.9, bezel: 2.4)
                    .overlay(alignment: .top) {
                        Capsule().fill(.black).frame(width: 20 * mm, height: 6 * mm).padding(.top, 5.2 * mm)
                    }
                    .background(alignment: .topLeading) { button(mm, y: 29, height: 6).offset(x: -mm) }
                    .background(alignment: .topLeading) { button(mm, y: 42, height: 11).offset(x: -mm) }
                    .background(alignment: .topLeading) { button(mm, y: 56, height: 11).offset(x: -mm) }
                    .background(alignment: .topTrailing) { button(mm, y: 47, height: 18).offset(x: mm) }
            case .iPad:
                slab(mm, corner: 11, rim: 1, bezel: 7.2)
            case .mac:
                VStack(spacing: 0) {
                    let lid = UnevenRoundedRectangle(topLeadingRadius: 9 * mm, topTrailingRadius: 9 * mm)
                    lid.fill(.black)
                        .overlay {
                            screen
                                .overlay(alignment: .top) {
                                    UnevenRoundedRectangle(bottomLeadingRadius: 2.5 * mm, bottomTrailingRadius: 2.5 * mm)
                                        .fill(.black).frame(width: 37 * mm, height: 6.4 * mm)
                                }
                                .clipShape(.rect(topLeadingRadius: 4 * mm, topTrailingRadius: 4 * mm))
                                .padding([.horizontal, .top], 5 * mm).padding(.bottom, 9 * mm)
                        }
                        .overlay { lid.strokeBorder(Self.metal, lineWidth: max(mm, 1)) }
                        .padding(.horizontal, 12 * mm)
                    UnevenRoundedRectangle(bottomLeadingRadius: 6 * mm, bottomTrailingRadius: 6 * mm)
                        .fill(Self.metal)
                        .overlay {
                            LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                                .clipShape(.rect(bottomLeadingRadius: 6 * mm, bottomTrailingRadius: 6 * mm))
                        }
                        .frame(height: 9 * mm)
                        .overlay(alignment: .top) {
                            UnevenRoundedRectangle(bottomLeadingRadius: 3 * mm, bottomTrailingRadius: 3 * mm)
                                .fill(.black.opacity(0.25)).frame(width: 46 * mm, height: 3.4 * mm)
                        }
                }
            }
        }
    }

    /// Aluminium, lit from the front: it darkens only where it turns away at the sides.
    private static var metal: LinearGradient {
        LinearGradient(stops: [.init(color: Color(white: 0.42), location: 0), .init(color: Color(white: 0.80), location: 0.03),
                               .init(color: Color(white: 0.70), location: 0.5),
                               .init(color: Color(white: 0.80), location: 0.97), .init(color: Color(white: 0.42), location: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }

    private func slab(_ mm: Double, corner: Double, rim: Double, bezel: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner * mm, style: .continuous)
        return shape.fill(.black)
            .overlay {
                screen
                    .clipShape(.rect(cornerRadius: max(corner - bezel - rim, 3.5) * mm, style: .continuous))
                    .padding((bezel + rim) * mm)
            }
            .overlay { shape.strokeBorder(Self.metal, lineWidth: max(rim * mm, 1)) }
    }

    private func button(_ mm: Double, y: Double, height: Double) -> some View {
        RoundedRectangle(cornerRadius: 0.6 * mm).fill(Self.metal)
            .frame(width: 3 * mm, height: height * mm).padding(.top, y * mm)
    }
}
