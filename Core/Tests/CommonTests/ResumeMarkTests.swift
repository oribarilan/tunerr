import Foundation
import Testing

@testable import Common

@Suite(.serialized)
struct ResumeMarkTests {
    let suite = "ResumeMarkTests"
    let now = Date(timeIntervalSinceReferenceDate: 1000)

    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    private func freshMark() throws -> ResumeMark {
        defaults.removePersistentDomain(forName: suite)
        return ResumeMark(defaults: defaults)
    }

    @Test func aMarkYoungerThanTwoMinutesResumes() throws {
        let mark = try freshMark()
        mark.set(at: now)
        #expect(mark.take(at: now.addingTimeInterval(119)))
    }

    @Test func aMarkOfTwoMinutesOrMoreDoesNotResume() throws {
        let mark = try freshMark()
        mark.set(at: now)
        #expect(!mark.take(at: now.addingTimeInterval(120)))
    }

    @Test func anExpiredMarkIsDeleted() throws {
        let mark = try freshMark()
        mark.set(at: now)
        #expect(!mark.take(at: now.addingTimeInterval(600)))
        #expect(defaults.object(forKey: ResumeMark.key) == nil)
    }

    @Test func aMarkDatedInTheFutureDoesNotResume() throws {
        let mark = try freshMark()
        mark.set(at: now.addingTimeInterval(60))
        #expect(!mark.take(at: now))
    }

    @Test func aClearedMarkDoesNotResume() throws {
        let mark = try freshMark()
        mark.set(at: now)
        mark.clear()
        #expect(!mark.take(at: now.addingTimeInterval(1)))
    }

    @Test func noMarkDoesNotResume() throws {
        #expect(!(try freshMark()).take(at: now))
    }

    @Test func aMarkWorksOnce() throws {
        let mark = try freshMark()
        mark.set(at: now)
        #expect(mark.take(at: now.addingTimeInterval(1)))
        #expect(!mark.take(at: now.addingTimeInterval(2)))
    }
}
