import Testing

struct DockIconTests {
    @Test func theLiveIconFollowsTheIconStyle() {
        #expect(DockIcon.isDark(style: nil, systemIsDark: true) == false)
        #expect(DockIcon.isDark(style: "RegularDark", systemIsDark: false) == true)
        #expect(DockIcon.isDark(style: "RegularAutomatic", systemIsDark: true) == true)
        #expect(DockIcon.isDark(style: "TintedDark", systemIsDark: true) == nil)
    }
}
