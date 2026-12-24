import Testing

struct ShelvedTests {
    let mac = Device(id: "m", name: "Studio", kind: .mac, level: 0.5)
    let pad = Device(id: "p", name: "iPad", kind: .iPad, level: 0.2)

    @Test func aDeviceThatLeavesKeepsItsPlaceAndComesBack() {
        let together = shelved(known: [], connected: [mac, pad])
        let apart = shelved(known: together, connected: [mac])
        #expect(apart.map(\.id) == together.map(\.id))
        #expect(apart.map(\.isReachable) == [false, true])
        #expect(apart[0].level == 0.2)
        #expect(!apart[0].isAdjustable)
        #expect(shelved(known: apart, connected: [pad, mac]) == together)
    }

    @Test func aReinstalledDeviceReplacesItself() {
        let reinstalled = Device(id: "new", name: "iPad", kind: .iPad, level: 0.9)
        #expect(shelved(known: [pad], connected: [reinstalled]) == [reinstalled])
    }

    @Test func awayDevicesGiveWayInAWidget() {
        let away = shelved(known: [Device(id: "a", name: "A", kind: .iPad, level: 1)], connected: [pad, mac])
        #expect(fitting(away, in: 2).map(\.id) == ["p", "m"])
        #expect(fitting(away, in: 4) == away)
    }

    @Test func twoConnectedDevicesMayShareAName() {
        let twin = Device(id: "q", name: "iPad", kind: .iPad, level: 0.9)
        #expect(shelved(known: [], connected: [twin, pad]) == [pad, twin])
    }
}
