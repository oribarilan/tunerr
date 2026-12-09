import Testing

@testable import Conductor

@Test(arguments: 1...20 as ClosedRange<UInt64>)
func remixInFocusGivesNewVolumesInsideTheFocusLimitsAndAnotherAllowedSection(seed: UInt64) {
    var conductor = conductor(seed: seed, scene: forestLikeScene(), purpose: .focus)
    _ = conductor.run(to: 10)
    let before = conductor.section.id

    let undo = conductor.remix()
    let commands = conductor.advance(to: 10.1)

    for (id, control) in conductor.controls {
        let volume = control[.volume]!
        #expect((0.30...0.65).contains(volume))
        #expect(volume != undo.volumes[id])
    }
    #expect(conductor.section.id != before)
    #expect(["calm", "breezy"].contains(conductor.section.id))
    #expect(commands.reports.map(\.line) == [conductor.section.note!])
}

@Test func undoBringsBackTheVolumesAndTheSectionFromBeforeTheRemix() {
    var conductor = conductor(scene: forestLikeScene(), purpose: .focus)
    _ = conductor.run(to: 10)
    let volumes = conductor.controls.mapValues { $0[.volume] }

    let undo = conductor.remix()
    _ = conductor.run(from: 10.1, to: 12)
    conductor.undo(undo)
    let commands = conductor.run(from: 12.1, to: 12.1)

    #expect(conductor.controls.mapValues { $0[.volume] } == volumes)
    #expect(conductor.section.id == "calm")
    #expect(commands.reports.map(\.line) == ["The forest turns calm"])
}

@Test func undoKeepsTheSectionWhenThePurposeNoLongerAllowsIt() {
    var conductor = conductor(scene: forestLikeScene(), purpose: .relax)
    conductor.undo(RemixUndo(volumes: ["birds": 0.2], section: "lively"))
    conductor.purpose = .focus
    _ = conductor.run(to: 1)
    #expect(conductor.controls["birds"]?[.volume] == 0.2)
    #expect(["calm", "breezy"].contains(conductor.section.id))
}

@Test func remixStartsTheSameSectionAgainWhenThePurposeAllowsNoOther() {
    var scene = forestLikeScene()
    scene.allowedSections[.focus] = ["calm"]
    var conductor = conductor(scene: scene, purpose: .focus)
    _ = conductor.remix()
    let commands = conductor.run(to: 1)
    #expect(conductor.section.id == "calm")
    #expect(commands.reports.isEmpty)
}

@Test func remixVolumesStayInsideEachPurposesLimits() {
    for (purpose, limits) in [(Purpose.relax, 0.25...0.85), (.focus, 0.30...0.65), (.sleep, 0.15...0.50)] {
        var conductor = conductor(scene: forestLikeScene(), purpose: purpose)
        let volumes = (0..<200).flatMap { _ in
            _ = conductor.remix()
            return conductor.controls.values.map { $0[.volume]! }
        }
        #expect(volumes.allSatisfy { limits.contains($0) })
        // The draws cover the range rather than sitting at one value.
        #expect(volumes.min()! < limits.lowerBound + 0.05 && volumes.max()! > limits.upperBound - 0.05)
    }
}

@Test func theWindIsGustingOnlyWhileAGustPlays() throws {
    var conductor = conductor(scene: testScene())
    var gust: Gust?
    var time = 0.0
    while gust == nil, time < 120 {
        time += 0.1
        _ = conductor.advance(to: time)
        gust = conductor.elementStates[0].gusts.first
    }
    let found = try #require(gust)
    #expect(conductor.gustingElements(at: found.start - 0.01).isEmpty)
    #expect(conductor.gustingElements(at: found.start) == ["wind"])
    #expect(conductor.gustingElements(at: found.end - 0.01) == ["wind"])
    #expect(conductor.gustingElements(at: found.end).isEmpty)
}
