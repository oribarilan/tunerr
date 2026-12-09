import Testing

@testable import PlayerLayout

@Test func onlyARightClickOrAControlClickOpensTheContextMenu() {
    #expect(MenuBarPress.opensContextMenu(.rightMouse))
    #expect(MenuBarPress.opensContextMenu(.leftMouse(control: true)))
}

@Test func aPlainClickAPressWithNoEventAndAStaleKeyEventOpenTheTunerrMenu() {
    #expect(!MenuBarPress.opensContextMenu(.leftMouse(control: false)))
    #expect(!MenuBarPress.opensContextMenu(nil))
    #expect(!MenuBarPress.opensContextMenu(.other))
}
