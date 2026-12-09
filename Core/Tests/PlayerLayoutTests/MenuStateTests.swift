import Testing

@testable import PlayerLayout

@Test func openingTheMenuWithNothingPlayingOpensTheSceneList() {
    var menu = MenuState()
    menu.menuOpened(playing: false)
    #expect(menu.section == .scenes)
}

@Test func openingTheMenuWhileASceneIsPlayingOpensNoSection() {
    var menu = MenuState()
    menu.scenesClicked()
    menu.menuOpened(playing: true)
    #expect(menu.section == .none)
}

@Test func openingTheMenuAgainWhilePausedBringsTheListBack() {
    var menu = MenuState()
    menu.tuneClicked()
    menu.menuOpened(playing: false)
    #expect(menu.section == .scenes)
}

@Test func pickingASceneClosesTheSceneList() {
    var menu = MenuState()
    menu.menuOpened(playing: false)
    menu.scenePicked()
    #expect(menu.section == .none)
}

@Test func tuneAndScenesCloseEachOther() {
    var menu = MenuState()
    menu.scenesClicked()
    menu.tuneClicked()
    #expect(menu.section == .tune)
    menu.scenesClicked()
    #expect(menu.section == .scenes)
}

@Test func aSecondClickOnTheSameButtonClosesItsSection() {
    var menu = MenuState()
    menu.tuneClicked()
    menu.tuneClicked()
    #expect(menu.section == .none)
    menu.scenesClicked()
    menu.scenesClicked()
    #expect(menu.section == .none)
}
