import CoreGraphics
import Testing

@testable import Common

@Test func withReduceMotionAPageChangeCrossfadesInPlace() {
    for offset in stride(from: -0.9, through: 0.9, by: 0.3) {
        #expect(ListenLayout.landRise(offset: offset, pull: 40, reduceMotion: true) == 0)
        #expect(
            ListenLayout.captionShift(offset: offset, swipe: 0, entering: 0, pull: 40, reduceMotion: true) == .zero)
        #expect(abs(ListenLayout.landOpacity(offset: offset, reduceMotion: true) - (1 - abs(offset))) < 1e-9)
    }
}

@Test func withReduceMotionAPurposeChangeFadesTheCaptionsWithoutASlide() {
    for swipe in stride(from: 0.0, through: 1, by: 0.25) {
        #expect(
            ListenLayout.captionShift(offset: 0, swipe: swipe, entering: 0, pull: 0, reduceMotion: true) == .zero)
    }
    #expect(ListenLayout.captionOpacity(offset: 0, swipe: 0.5, entering: 0, reduceMotion: true) < 1)
}

@Test func withReduceMotionTheWordsStayAtTheirPlacesAndFade() {
    // Halfway from Relax to Focus: Focus's word stands in the middle or at the right, never between.
    for blend in stride(from: 0.0, through: 1, by: 0.1) {
        let focus = ListenLayout.word(
            place: 1 - blend, restPlace: 1, nextRestPlace: 0, blend: blend, reduceMotion: true)
        #expect(focus.x == 0 || focus.x == 134)
    }
    #expect(ListenLayout.word(place: 0.5, restPlace: 1, nextRestPlace: 0, blend: 0.5, reduceMotion: true).opacity == 0)
}

@Test func withoutReduceMotionThePagesSlideWithDepth() {
    #expect(ListenLayout.landRise(offset: 0.5, pull: 0, reduceMotion: false) == -210)
    #expect(
        ListenLayout.captionShift(offset: 0.5, swipe: 0.25, entering: 0, pull: 0, reduceMotion: false)
            == CGSize(width: -30, height: 130))
    #expect(ListenLayout.word(place: 0.5, restPlace: 1, nextRestPlace: 0, blend: 0.5, reduceMotion: false).x == 67)
}

@Test func aPageBelowFadesOutBeforeTheStreamDropsIt() {
    // One page down, the far land has moved only its share of the page's travel, so it is still on screen. The stream
    // drops the page there, so it must be clear by then, or its far land pops in as a page down starts and lingers
    // over the near land as a page up ends.
    let travel = -ListenLayout.landRise(offset: 1, pull: 0, reduceMotion: false)
    #expect(PaperGeometry.depthOffset(layer: 0, paging: travel) < SceneArtSettings.landHeight)
    #expect(ListenLayout.landOpacity(offset: 0.999, reduceMotion: false) < 0.01)
    // Halfway, the page below still covers the page that leaves upward.
    #expect(ListenLayout.landOpacity(offset: 0.5, reduceMotion: false) == 1)
}

@Test(arguments: [false, true])
func theKindRowFadesWithTheCurrentCaptionDuringASwipe(reduceMotion: Bool) {
    for swipe in stride(from: 0.0, through: 1, by: 0.1) {
        #expect(
            ListenLayout.kindRowOpacity(swipe: swipe, entering: 0)
                == ListenLayout.captionOpacity(offset: 0, swipe: swipe, entering: 0, reduceMotion: reduceMotion))
        #expect(
            ListenLayout.kindRowOpacity(swipe: 0, entering: swipe)
                == ListenLayout.captionOpacity(offset: 0, swipe: 0, entering: swipe, reduceMotion: reduceMotion))
    }
}

/// The iPhone screens of the sun tests: their sizes and their top insets.
private let phones: [(size: CGSize, inset: Double)] = [
    (CGSize(width: 390, height: 844), 47), (CGSize(width: 393, height: 852), 59),
    (CGSize(width: 402, height: 874), 62), (CGSize(width: 440, height: 956), 62),
]

/// Where Home draws the sun of a sky at `angle` on `size`, with the kind row's middle at `rowY`.
private func homeSun(angle: Double, size: CGSize, rowY: Double) -> CGPoint {
    ListenLayout.sunCentre(onArc: PaperGeometry.Arc.home.centre(angle: angle, in: size), kindRowY: rowY)
}

private func restAngle(_ purpose: Purpose) -> Double {
    PurposeSky.home(purpose, look: PlayerLook(sleep: false, scheme: .light)).angle
}

@Test func atRestTheSunOfEveryPurposeStaysBelowTheKindRow() {
    for phone in phones {
        let rowY = ListenLayout.kindRowMiddle(topInset: phone.inset)
        for purpose in Purpose.allCases {
            let sun = homeSun(angle: restAngle(purpose), size: phone.size, rowY: rowY)
            #expect(sun.y - rowY >= 63, "\(purpose) on \(phone.size)")
        }
    }
}

@Test func atEveryStepOfASwipeTheSunStaysBelowTheKindRow() {
    let look = PlayerLook(sleep: false, scheme: .light)
    for phone in phones {
        let rowY = ListenLayout.kindRowMiddle(topInset: phone.inset)
        for purpose in Purpose.allCases {
            for forward in [true, false] {
                let from = PurposeSky.home(purpose, look: look)
                let to = PurposeSky.home(ListenStream.purpose(forward ? 1 : -1, after: purpose), look: look)
                for step in stride(from: 0.0, through: 1, by: 0.05) {
                    let angle = from.blended(toward: to, by: step, forward: forward).angle
                    let sun = homeSun(angle: angle, size: phone.size, rowY: rowY)
                    #expect(sun.y - rowY >= 63, "\(purpose) \(forward) \(step) on \(phone.size)")
                }
            }
        }
    }
}

@Test func theRelaxAndSleepSunsKeepTheirPlacesAndTheFocusSunStaysInTheMiddle() {
    for phone in phones {
        let rowY = ListenLayout.kindRowMiddle(topInset: phone.inset)
        for purpose in [Purpose.relax, .sleep] {
            let arc = PaperGeometry.Arc.home.centre(angle: restAngle(purpose), in: phone.size)
            #expect(homeSun(angle: restAngle(purpose), size: phone.size, rowY: rowY) == arc)
        }
        // Where the Focus arc runs above the limit, the limit holds the sun at it; on a taller phone it keeps its arc.
        let focusArc = PaperGeometry.Arc.home.centre(angle: restAngle(.focus), in: phone.size)
        let focus = homeSun(angle: restAngle(.focus), size: phone.size, rowY: rowY)
        #expect(abs(focus.x - phone.size.width / 2) < 1e-9)
        #expect(abs(focus.y - max(focusArc.y, rowY + 63)) < 1e-9, "\(phone.size)")
        if phone.size.width <= 402 { #expect(focusArc.y < rowY + 63, "\(phone.size): the limit is not used") }
    }
}
