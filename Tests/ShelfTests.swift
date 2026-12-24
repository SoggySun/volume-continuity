import CoreGraphics
import Testing

struct ShelfTests {
    let shelf = Shelf(sizes: [DeviceKind.mac, .iPad, .iPhone].map(\.size))

    @Test func aPhoneScreenPutsTheMacOnItsOwnShelf() {
        #expect(shelf.arrangement(in: CGSize(width: 378, height: 660)).rows == [0..<1, 1..<3])
    }

    @Test func aWideWindowUsesOneShelf() {
        #expect(shelf.arrangement(in: CGSize(width: 1000, height: 400)).rows == [0..<3])
    }

    @Test func everythingFitsOrNothingIsDrawn() {
        for width in stride(from: 0.0, through: 1200, by: 50) {
            for height in stride(from: 0.0, through: 1200, by: 50) {
                let (scale, rows) = shelf.arrangement(in: CGSize(width: width, height: height))
                for row in rows {
                    #expect(shelf.sizes[row].reduce(0) { $0 + $1.width } * scale <= width)
                }
                #expect(rows.reduce(0) { $0 + (shelf.sizes[$1].map(\.height).max() ?? 0) * scale + shelf.label } <= height + 0.01)
            }
        }
    }
}
