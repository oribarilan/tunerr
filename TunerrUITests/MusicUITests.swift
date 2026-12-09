import XCTest

/// The music scenes on the simulator: All scenes lists them under Music, they play, and Tune has their Tempo.
@MainActor
final class MusicUITests: XCTestCase {
    func testLofiShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()

        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        let lofi = app.buttons["scene.lofi"]
        XCTAssertTrue(lofi.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("lofi")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Lo-fi")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.sliders["keys.volume"].exists)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    /// Each Lofi layer row opens to an Amount and a Distance with the prototype's labels (lofi.html:197-202), and no
    /// recording toggles.
    func testLofiLayersShowAmountAndDistanceInTune() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["allScenes"].waitForExistence(timeout: 10))
        app.openScene("lofi")
        app.buttons["tune"].tap()
        let layers = [
            ("drums", "Drums", "Busy", "Room"), ("hats", "Hats", "Busy", "Room"), ("keys", "Keys", "Comping", "Space"),
            ("bass", "Bass", "Walk", "Space"), ("melody", "Melody", "How often", "Echo"),
            ("vinyl", "Crackle", "Crackle", "Muffle"),
        ]
        for (id, name, amount, distance) in layers {
            let expand = app.buttons["\(id).expand"]
            XCTAssertTrue(expand.waitForExistence(timeout: 3), id)
            expand.tap()
            XCTAssertEqual(app.sliders["\(id).amount"].label, "\(name), \(amount)")
            XCTAssertEqual(app.sliders["\(id).distance"].label, "\(name), \(distance)")
            XCTAssertFalse(app.descendants(matching: .any)["\(id).recordingA"].exists, id)
        }
    }

    /// Lounge lists under Music beside Lofi, plays, and Tune has its Tempo and layers.
    func testLoungeShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()

        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        XCTAssertTrue(app.buttons["scene.lounge"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["scene.lofi"].exists)
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("lounge")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Lounge")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.sliders["guitar.volume"].exists)
        let vibes = app.buttons["vibes.expand"]
        XCTAssertTrue(vibes.waitForExistence(timeout: 3))
        vibes.tap()
        XCTAssertEqual(app.sliders["vibes.amount"].label, "Vibes, Phrases")
        XCTAssertEqual(app.sliders["vibes.distance"].label, "Vibes, Space")
        XCTAssertFalse(app.descendants(matching: .any)["vibes.recordingA"].exists)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    /// Jam lists under Music beside Lofi, plays, and Tune has its Tempo and layers.
    func testJamShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()

        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        XCTAssertTrue(app.buttons["scene.jam"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["scene.lofi"].exists)
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("jam")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Jam")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.sliders["clav.volume"].exists)
        let horn = app.buttons["horn.expand"]
        XCTAssertTrue(horn.waitForExistence(timeout: 3))
        horn.tap()
        XCTAssertEqual(app.sliders["horn.amount"].label, "Horn, Blow")
        XCTAssertEqual(app.sliders["horn.distance"].label, "Horn, Hall")
        XCTAssertFalse(app.descendants(matching: .any)["horn.recordingA"].exists)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    /// Techno lists under Music beside Lofi, plays, and Tune shows Tempo and the Chords row with Busy and Space. The
    /// crash and risers have no row.
    func testTechnoShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()
        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        XCTAssertTrue(app.buttons["scene.techno"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["scene.lofi"].exists)
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("techno")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Techno")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.sliders["stab.volume"].exists)
        XCTAssertFalse(app.sliders["build.volume"].exists)
        let expand = app.buttons["stab.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        expand.tap()
        XCTAssertEqual(app.sliders["stab.amount"].label, "Chords, Busy")
        XCTAssertEqual(app.sliders["stab.distance"].label, "Chords, Space")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    /// Kalimba lists under Music beside Lofi, plays, and Tune shows Tempo and the pad row with Glow and Space.
    func testKalimbaShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()
        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        XCTAssertTrue(app.buttons["scene.kalimba"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["scene.lofi"].exists)
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("kalimba")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Kalimba")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.sliders["kalimba.volume"].exists)
        let pad = app.buttons["pad.expand"]
        XCTAssertTrue(pad.waitForExistence(timeout: 3))
        pad.tap()
        XCTAssertEqual(app.sliders["pad.amount"].label, "Pad, Glow")
        XCTAssertEqual(app.sliders["pad.distance"].label, "Pad, Space")
        XCTAssertFalse(app.descendants(matching: .any)["pad.recordingA"].exists)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    /// Drift lists under Music beside Lofi, plays, and Tune has no Tempo row. The Pads row has Space and no Amount;
    /// the Drone row has Fifth and Space.
    func testDriftShowsUnderMusicAndPlays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()
        let music = app.buttons["Music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        music.tap()
        XCTAssertTrue(app.buttons["scene.drift"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["scene.lofi"].exists)
        XCTAssertFalse(app.buttons["scene.forest"].exists)

        app.openScene("drift")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Drift")
        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["pad.volume"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.sliders["Tempo"].exists)
        let pad = app.buttons["pad.expand"]
        XCTAssertTrue(pad.waitForExistence(timeout: 3))
        pad.tap()
        XCTAssertEqual(app.sliders["pad.distance"].label, "Pads, Space")
        XCTAssertFalse(app.sliders["pad.amount"].exists)
        let drone = app.buttons["drone.expand"]
        XCTAssertTrue(drone.waitForExistence(timeout: 3))
        drone.tap()
        XCTAssertEqual(app.sliders["drone.amount"].label, "Drone, Fifth")
        XCTAssertEqual(app.sliders["drone.distance"].label, "Drone, Space")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }
}
