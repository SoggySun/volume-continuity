import Foundation
import Testing

/// Pairs real devices over Bonjour and TLS on this Mac.
@Suite(.serialized)
struct PairingTests {
    let a = Data(repeating: 1, count: 32), b = Data(repeating: 2, count: 32)

    func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<120 {
            if condition() { return true }
            try? await Task.sleep(for: .seconds(0.1))
        }
        return condition()
    }

    @Test func bothDevicesComeToTheSameKey() {
        for (first, second, expected) in [(false, false, a), (true, false, a), (false, true, b), (true, true, a)] {
            let shows = Offer(key: a, isShared: first), enters = Offer(key: b, isShared: second)
            #expect(shows.agreed(with: enters, showsCode: true) == expected)
            #expect(enters.agreed(with: shows, showsCode: false) == expected)
        }
    }

    @Test func codesForgiveHowTheyAreTyped() {
        #expect(Pairing.clean("abcd-2o1l ") == "ABCD2011")
        #expect(Pairing.clean("U!") == "")
    }

    @Test func onlyTheRightCodePairs() async {
        var keyA: Data?, keyB: Data?
        let shows = Pairing(offer: Offer(key: a, isShared: false)) { keyA = $0 }
        let enters = Pairing(offer: Offer(key: b, isShared: true)) { keyB = $0 }
        shows.start()
        enters.start()
        defer { shows.stop(); enters.stop() }

        enters.join(shows.code == "00000000" ? "11111111" : "00000000")
        #expect(await eventually { enters.progress == .failed })
        #expect(keyA == nil && keyB == nil)

        enters.join(shows.code.lowercased())
        #expect(await eventually { keyA != nil && keyB != nil })
        #expect(keyA == b && keyB == b)  // the one that was already paired keeps its key
    }

    @Test func aNewKeyConnectsRunningDevices() async {
        let keys = [PairingKey.random(), PairingKey.random()], ids = keys.map { _ in "test-\(UUID())" }
        let links = zip(ids, keys).map { Link(id: $0, name: "Pair", kind: .mac, key: $1, local: FakeVolume(0.5)) }
        // Other tests may have left devices behind.
        func seen(by index: Int) -> Remote? { links[index].remotes.first { $0.id == ids[1 - index] } }
        for link in links { link.listen(); link.browse() }
        #expect(await eventually { seen(by: 0) != nil && seen(by: 1) != nil })
        #expect(seen(by: 0)?.isConnected == false && seen(by: 1)?.isConnected == false)
        links[1].use(keys[0])
        #expect(await eventually { seen(by: 0)?.isConnected == true && seen(by: 1)?.isConnected == true })
    }
}
