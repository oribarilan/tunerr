import Foundation
import Testing

@testable import Common

struct QuietTimeTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)

    private func minutes(_ count: Double) -> Date { start.addingTimeInterval(count * 60) }

    @Test func noInstallWhileAScenePlays() {
        let quiet = QuietTime(playing: true, menuOpen: false, at: start)
        #expect(!quiet.allowsInstall(at: minutes(120)))
    }

    @Test func noInstallWhileTheMenuIsOpen() {
        let quiet = QuietTime(playing: false, menuOpen: true, at: start)
        #expect(!quiet.allowsInstall(at: minutes(60)))
    }

    @Test func anInstallAfterFifteenMinutesWithNoSoundAndTheMenuClosed() {
        let quiet = QuietTime(playing: false, menuOpen: false, at: start)
        #expect(!quiet.allowsInstall(at: minutes(14.9)))
        #expect(quiet.allowsInstall(at: minutes(15)))
    }

    @Test func theQuietTimeStartsWhenTheSoundStops() {
        var quiet = QuietTime(playing: true, menuOpen: false, at: start)
        quiet.playingChanged(false, at: minutes(60))
        #expect(!quiet.allowsInstall(at: minutes(74)))
        #expect(quiet.allowsInstall(at: minutes(75)))
    }

    @Test func openingTheMenuStartsTheQuietTimeAgain() {
        var quiet = QuietTime(playing: false, menuOpen: false, at: start)
        quiet.menuChanged(open: true, at: minutes(5))
        quiet.menuChanged(open: false, at: minutes(6))
        #expect(!quiet.allowsInstall(at: minutes(15)))
        #expect(quiet.allowsInstall(at: minutes(21)))
    }
}
