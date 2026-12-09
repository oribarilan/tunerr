import Foundation
import Testing

@testable import Common

@Test func theCreditsDecodeAndEachHasAFreesoundPageAnAuthorAndALicense() throws {
    let credits = try credits()

    #expect(!credits.isEmpty)
    for credit in credits {
        #expect(credit.url.scheme == "https" && credit.url.host() == "freesound.org", "\(credit.url)")
        #expect(!credit.author.isEmpty, "\(credit.url)")
        #expect(!credit.license.isEmpty, "\(credit.url)")
        #expect(!credit.files.isEmpty, "\(credit.url)")
    }
}

@Test func everyCreditNamesABundledScene() throws {
    let scenes = Set(try SceneCatalog(folder: scenesFolder).scenes.map(\.id))

    for credit in try credits() {
        #expect(scenes.contains(credit.scene), "\(credit.scene) \(credit.url)")
    }
}
