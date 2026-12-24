import Testing

struct BalanceTests {
    @Test func devicesKeepTheirBalance() {
        #expect(balanced([0.8, 0.4], loudest: 0.4) == [0.4, 0.2])
        #expect(balanced([0.8, 0.4], loudest: 0) == [0, 0])
        #expect(balanced([0, 0], loudest: 0.3) == [0.3, 0.3])
        #expect(balanced([], loudest: 0.3).isEmpty)
    }
}
