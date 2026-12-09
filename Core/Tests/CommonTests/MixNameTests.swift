import Testing

@testable import Common

@Test func theFirstMixOfForestIsForestTwo() {
    #expect(MixName.suggested(for: "Forest", taken: []) == "Forest 2")
}

@Test func theSuggestedNameTakesTheLowestFreeNumber() {
    #expect(MixName.suggested(for: "Forest", taken: ["Forest 2", "Forest 3", "Rain storm 4"]) == "Forest 4")
    #expect(MixName.suggested(for: "Forest", taken: ["Forest 3"]) == "Forest 2")
    #expect(MixName.suggested(for: "Forest", taken: ["Forest, few birds"]) == "Forest 2")
}
