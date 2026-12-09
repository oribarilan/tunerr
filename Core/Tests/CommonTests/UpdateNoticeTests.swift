import Testing

@testable import Common

/// The Mac updater forwards Sparkle's user driver callbacks to `UpdateNotice` one to one, with Sparkle's names and
/// values, so these tests check the mapping from Sparkle's callbacks to the notice.
@MainActor
struct UpdateNoticeTests {
    let notice = UpdateNotice()

    @Test func noUpdateShowsCheckForUpdates() {
        #expect(notice.version == nil)
        #expect(notice.menuTitle == "Check for Updates…")
    }

    @Test func sparkleNeverShowsAScheduledUpdateItself() {
        #expect(UpdateNotice.supportsGentleReminders)
        #expect(!UpdateNotice.sparkleShowsScheduledUpdates)
    }

    @Test func anUpdateThatSparkleLeavesToTunerrShowsTheNotice() {
        notice.willShowUpdate(version: "1.1.0", sparkleShowsIt: false)
        #expect(notice.version == "1.1.0")
        #expect(notice.menuTitle == "Update to Tunerr 1.1.0…")
    }

    @Test func anUpdateInSparklesOwnWindowShowsNoNotice() {
        notice.willShowUpdate(version: "1.1.0", sparkleShowsIt: true)
        #expect(notice.version == nil)
        #expect(notice.menuTitle == "Check for Updates…")
    }

    @Test func theNoticeGoesAwayWhenTheUserOpensTheUpdate() {
        notice.willShowUpdate(version: "1.1.0", sparkleShowsIt: false)
        notice.didReceiveUserAttention()
        #expect(notice.version == nil)
    }

    /// Sparkle ends the session when the user installs, skips the version or closes the window.
    @Test func theNoticeGoesAwayAtTheEndOfTheSession() {
        notice.willShowUpdate(version: "1.1.0", sparkleShowsIt: false)
        notice.willFinishUpdateSession()
        #expect(notice.version == nil)
        #expect(notice.menuTitle == "Check for Updates…")
    }
}
