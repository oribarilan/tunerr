import Testing

@testable import PlayerLayout

private func command(_ key: MenuKey, in menu: MenuState = MenuState(), command: Bool = false, slider: Bool = false)
    -> MenuCommand?
{
    menu.command(for: key, command: command, sliderFocused: slider)
}

@Test func eachMenuKeyHasItsCommand() {
    #expect(command(.character(" ")) == .togglePlay)
    #expect(command(.character("1")) == .purpose(0))
    #expect(command(.character("2")) == .purpose(1))
    #expect(command(.character("3")) == .purpose(2))
    #expect(command(.character("t")) == .toggleTune)
    #expect(command(.character("L")) == .toggleScenes)
    #expect(command(.character("r")) == .remix)
    #expect(command(.character(","), command: true) == .openSettings)
    #expect(command(.escape) == .close)
    #expect(command(.character("x")) == nil)
    #expect(command(.character("r"), command: true) == nil)
}

@Test func whileASliderHasFocusOnlyEscActs() {
    for key in [MenuKey.character(" "), .character("1"), .character("t"), .character("r"), .up, .down, .enter] {
        #expect(command(key, slider: true) == nil)
    }
    #expect(command(.character(","), command: true, slider: true) == nil)
    #expect(command(.escape, slider: true) == .close)
}

@Test func commandWClosesTheMenuAsEscDoesEvenWhileASliderHasFocus() {
    #expect(command(.character("w"), command: true) == .close)
    #expect(command(.character("W"), command: true) == .close)
    #expect(command(.character("w"), command: true, slider: true) == .close)
    #expect(command(.character("w")) == nil)
}

@Test func theArrowKeysAndReturnActOnlyInTheSceneList() {
    var menu = MenuState()
    #expect(command(.down, in: menu) == nil)
    #expect(command(.enter, in: menu) == nil)
    menu.tuneClicked()
    #expect(command(.up, in: menu) == nil)

    menu.scenesClicked()
    #expect(command(.down, in: menu) == .moveSelection(1))
    #expect(command(.up, in: menu) == .moveSelection(-1))
    #expect(command(.enter, in: menu) == .startSelection)
}

@Test func leftCollapsesAndRightExpandsTheSelectedGroupInTheSceneList() {
    var menu = MenuState()
    #expect(command(.left, in: menu) == nil)
    #expect(command(.right, in: menu) == nil)

    menu.scenesClicked()
    #expect(command(.left, in: menu) == .collapseSelection)
    #expect(command(.right, in: menu) == .expandSelection)
    #expect(command(.left, in: menu, slider: true) == nil)
}

@Test func aCollapseMovesTheSelectionToItsGroupsHeaderInsideTheList() {
    var menu = MenuState()
    menu.scenesClicked()
    menu.moveSelection(by: 4, rows: 9)
    menu.select(row: 1, rows: 5)
    #expect(menu.selection == 1)
    menu.select(row: 7, rows: 5)
    #expect(menu.selection == 4)

    menu.tuneClicked()
    menu.select(row: 1, rows: 5)
    #expect(menu.selection == nil)
}

@Test func theListOpensWithTheSelectionOnItsStartRow() {
    var menu = MenuState()
    menu.startRow = 1
    menu.menuOpened(playing: false)
    #expect(menu.selection == 1)
    menu.scenesClicked()
    menu.scenesClicked()
    #expect(menu.selection == 1)
}

@Test func twoDownArrowsSelectTheThirdSceneOfTheList() {
    var menu = MenuState()
    menu.menuOpened(playing: false)
    #expect(menu.selection == 0)

    menu.moveSelection(by: 1, rows: 9)
    menu.moveSelection(by: 1, rows: 9)

    #expect(menu.selection == 2)
}

@Test func theSelectionStopsAtTheEndsOfTheListAndGoesWhenItCloses() {
    var menu = MenuState()
    menu.scenesClicked()
    menu.moveSelection(by: -1, rows: 3)
    #expect(menu.selection == 0)
    for _ in 0..<5 { menu.moveSelection(by: 1, rows: 3) }
    #expect(menu.selection == 2)

    menu.scenePicked()
    #expect(menu.selection == nil)
    menu.scenesClicked()
    #expect(menu.selection == 0)
}
