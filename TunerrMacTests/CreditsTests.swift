import Testing

@testable import Tunerr

/// The Credits pane shows Sparkle's license in full under Software, from the THIRD-PARTY-NOTICES that the app bundles.
@MainActor
struct CreditsTests {
    @Test func theCreditsPaneHasSparklesFullLicense() throws {
        let notices = try #require(SettingsWindowController.thirdPartyNotices)
        #expect(notices.contains("Sparkle 2.10.1"))
        #expect(notices.contains("Copyright (c) 2006-2013 Andy Matuschak."))
        // The last notice in Sparkle's file, for code that Sparkle bundles.
        #expect(notices.contains("SUSignatureVerifier.m:"))
        #expect(notices.hasSuffix("POSSIBILITY OF SUCH DAMAGE.\n"))
    }
}
