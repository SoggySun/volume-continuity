import Foundation
import Testing

final class FakeVolume: VolumeSource {
    var onChange: () -> Void = {}
    private(set) var level: Double?
    init(_ level: Double) { self.level = level }
    func set(_ level: Double) { self.level = level; onChange() }
}

/// Runs real links against each other over Bonjour and TLS on this Mac.
@Suite(.serialized)
struct LinkTests {
    let key = Data(repeating: 1, count: 32)

    func link(_ name: String, _ volume: FakeVolume, key: Data) -> Link {
        Link(id: "test-\(name)-\(UUID())", name: name, kind: .mac, key: key, local: volume)
    }

    func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            try? await Task.sleep(for: .seconds(0.1))
        }
        return condition()
    }

    func remote(_ name: String, in link: Link) -> Remote? { link.remotes.first { $0.state?.name == name } }

    @Test func eachDeviceControlsTheOther() async throws {
        let volumeA = FakeVolume(0.2), volumeB = FakeVolume(0.8)
        let a = link("A", volumeA, key: key), b = link("B", volumeB, key: key)
        for link in [a, b] { link.listen(); link.browse() }

        #expect(await eventually { remote("B", in: a)?.level == 0.8 && remote("A", in: b)?.level == 0.2 })
        let bSeenByA = try #require(remote("B", in: a)), aSeenByB = try #require(remote("A", in: b))

        // A drag: many values at once, the last one has to win.
        for step in 0...100 { bSeenByA.level = Double(step) / 200 }
        #expect(await eventually { volumeB.level == 0.5 })
        aSeenByB.level = 0.9
        #expect(await eventually { volumeA.level == 0.9 })

        // A change made on the device itself shows up on the other one.
        volumeB.set(0.1)
        #expect(await eventually { bSeenByA.level == 0.1 })

        // Out-of-range values are clamped by the receiver.
        aSeenByB.level = 7
        #expect(await eventually { volumeA.level == 1 })

        // A device that drops off comes back by itself.
        b.listen()
        #expect(await eventually { !bSeenByA.isConnected })
        #expect(await eventually { bSeenByA.isConnected })
    }

    @Test func wrongKeyIsRejected() async throws {
        let mine = link("Mine", FakeVolume(0.3), key: key)
        let stranger = link("Stranger", FakeVolume(0.5), key: Data(repeating: 2, count: 32))
        mine.listen()
        stranger.browse()
        #expect(await eventually { !stranger.remotes.isEmpty })
        try await Task.sleep(for: .seconds(3))
        #expect(remote("Mine", in: stranger) == nil)
        #expect(stranger.remotes.allSatisfy { !$0.isConnected })
    }
}
