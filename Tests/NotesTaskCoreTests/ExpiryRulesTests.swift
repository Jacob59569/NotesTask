import XCTest
@testable import NotesTaskCore

final class ExpiryRulesTests: XCTestCase {
    let hour: TimeInterval = 3600
    let day: TimeInterval = 86400
    let now = Date(timeIntervalSince1970: 1_765_270_800) // 2025-12-09 09:00 UTC

    var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func card(_ stage: Stage, expiresIn offset: TimeInterval, company: String = "A") -> Vacancy {
        Vacancy(company: company, stage: stage, expiresAt: now.addingTimeInterval(offset), createdAt: now)
    }

    // MARK: Archive

    func testRegularCardIsArchivedTwoHoursAfterExpiry() {
        let v = card(.screening, expiresIn: -2 * hour + 60)
        XCTAssertFalse(ExpiryRules.isArchived(v, now: now))
        XCTAssertTrue(ExpiryRules.isArchived(v, now: now.addingTimeInterval(60)))
    }

    func testOfferIsArchivedAtItsExpiry() {
        let moved = ExpiryRules.move(card(.liveCoding, expiresIn: hour), to: .offer, newExpiry: nil, now: now)
        XCTAssertEqual(moved.expiresAt, now.addingTimeInterval(4 * day))
        XCTAssertFalse(ExpiryRules.isArchived(moved, now: now.addingTimeInterval(4 * day - 1)))
        XCTAssertTrue(ExpiryRules.isArchived(moved, now: now.addingTimeInterval(4 * day)))
    }

    // MARK: Status

    func testStatuses() {
        XCTAssertEqual(ExpiryRules.status(of: card(.screening, expiresIn: 3 * hour), now: now), .active(remaining: 3 * hour))
        XCTAssertEqual(ExpiryRules.status(of: card(.screening, expiresIn: 20 * 60), now: now), .soon(remaining: 20 * 60))
        XCTAssertEqual(ExpiryRules.status(of: card(.screening, expiresIn: -40 * 60), now: now), .expired(untilArchive: 80 * 60))
        XCTAssertEqual(ExpiryRules.status(of: card(.screening, expiresIn: -3 * hour), now: now), .archived)
    }

    func testOfferDayCounter() {
        let offer = ExpiryRules.move(card(.liveCoding, expiresIn: hour), to: .offer, newExpiry: nil, now: now)
        XCTAssertEqual(ExpiryRules.status(of: offer, now: now), .offer(day: 1, untilArchive: 4 * day))
        let late = now.addingTimeInterval(3 * day + 23 * hour)
        XCTAssertEqual(ExpiryRules.status(of: offer, now: late), .offer(day: 4, untilArchive: hour))
    }

    // MARK: Moving

    func testMoveToRegularColumnUsesNewExpiry() {
        let newTime = now.addingTimeInterval(2 * day)
        let moved = ExpiryRules.move(card(.screening, expiresIn: hour), to: .techInterview, newExpiry: newTime, now: now)
        XCTAssertEqual(moved.stage, .techInterview)
        XCTAssertEqual(moved.expiresAt, newTime)
        XCTAssertEqual(moved.stageEnteredAt, now)
    }

    func testMoveBackwardsIsAllowed() {
        let newTime = now.addingTimeInterval(day)
        let moved = ExpiryRules.move(card(.liveCoding, expiresIn: hour), to: .screening, newExpiry: newTime, now: now)
        XCTAssertEqual(moved.stage, .screening)
        XCTAssertEqual(moved.expiresAt, newTime)
    }

    func testRestoreBringsCardBack() {
        let archived = card(.techInterview, expiresIn: -5 * hour)
        XCTAssertTrue(ExpiryRules.isArchived(archived, now: now))
        let restored = ExpiryRules.restore(archived, newExpiry: now.addingTimeInterval(day), now: now)
        XCTAssertFalse(ExpiryRules.isArchived(restored, now: now))
        XCTAssertEqual(restored.stage, .techInterview)
    }

    func testNextStatusChange() {
        let a = card(.screening, expiresIn: 3 * hour)   // turns "soon" in 2 h
        let b = card(.techInterview, expiresIn: -30 * 60) // archived in 1.5 h
        XCTAssertEqual(ExpiryRules.nextStatusChange(in: [a, b], after: now), now.addingTimeInterval(1.5 * hour))
        XCTAssertNil(ExpiryRules.nextStatusChange(in: [card(.screening, expiresIn: -3 * hour)], after: now))
    }

    // MARK: Board layout

    func testTimelineSortsAcrossColumnsAndGroupsSameTime() {
        let tenInFirst = card(.screening, expiresIn: 1 * hour, company: "Ten")
        let nineInSecond = card(.techInterview, expiresIn: 0.5 * hour, company: "Nine")
        let sameA = card(.liveCoding, expiresIn: 5 * hour, company: "SameA")
        let sameB = card(.offer, expiresIn: 5 * hour, company: "SameB")
        let gone = card(.screening, expiresIn: -3 * hour, company: "Gone")

        let days = BoardLayout.days(from: [tenInFirst, sameA, gone, nineInSecond, sameB], now: now, calendar: utc)
        let rows = days.flatMap(\.rows)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0].columns[1].map(\.company), ["Nine"])   // 9:30 row, second column, on top
        XCTAssertEqual(rows[1].columns[0].map(\.company), ["Ten"])
        XCTAssertEqual(rows[2].columns[2].map(\.company), ["SameA"])  // same time, same row
        XCTAssertEqual(rows[2].columns[3].map(\.company), ["SameB"])
        XCTAssertFalse(rows.flatMap { $0.columns.flatMap { $0 } }.contains { $0.company == "Gone" })
    }

    func testTimelineSplitsByDay() {
        let today = card(.screening, expiresIn: hour)
        let tomorrow = card(.screening, expiresIn: day)
        let days = BoardLayout.days(from: [today, tomorrow], now: now, calendar: utc)
        XCTAssertEqual(days.count, 2)
    }

    func testArchiveListNewestFirst() {
        let older = card(.screening, expiresIn: -10 * hour, company: "Older")
        let newer = card(.screening, expiresIn: -3 * hour, company: "Newer")
        XCTAssertEqual(BoardLayout.archived([older, newer], now: now).map(\.company), ["Newer", "Older"])
    }

    // MARK: Text

    func testDurationText() {
        XCTAssertEqual(DurationText.short(20 * 60), "20 min")
        XCTAssertEqual(DurationText.short(2 * hour + 50 * 60), "2 h 50 min")
        XCTAssertEqual(DurationText.short(3 * day + 4 * hour), "3 d 4 h")
    }

    func testBadgeText() {
        let v = card(.screening, expiresIn: -40 * 60)
        let status = ExpiryRules.status(of: v, now: now)
        XCTAssertEqual(DurationText.badge(for: status, expiresAt: v.expiresAt, now: now, calendar: utc), "Expired · archived in 1 h 20 min")
    }

    // MARK: Storage format

    func testOldFileWithMissingFieldsStillDecodes() throws {
        let json = #"{"version":1,"resumes":[],"vacancies":[{"company":"Old","stage":"techInterview","expiresAt":"2025-12-09T09:00:00Z"}]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try decoder.decode(LibraryData.self, from: Data(json.utf8))
        XCTAssertEqual(data.vacancies.first?.company, "Old")
        XCTAssertEqual(data.vacancies.first?.stage, .techInterview)
        XCTAssertEqual(data.vacancies.first?.color, .white)
    }

    // MARK: Hold

    func testHoldTurnsCardGrayAndArchivesWhenItEnds() {
        let held = ExpiryRules.hold(card(.techInterview, expiresIn: -hour), days: 3, now: now)
        XCTAssertEqual(ExpiryRules.status(of: held, now: now), .onHold(untilArchive: 3 * day))
        XCTAssertFalse(ExpiryRules.isArchived(held, now: now.addingTimeInterval(3 * day - 1)))
        XCTAssertTrue(ExpiryRules.isArchived(held, now: now.addingTimeInterval(3 * day)))
        XCTAssertEqual(ExpiryRules.archiveReason(for: held), .holdEnded)
    }

    func testMovingClearsHold() {
        let held = ExpiryRules.hold(card(.screening, expiresIn: hour), days: 5, now: now)
        let moved = ExpiryRules.move(held, to: .techInterview, newExpiry: now.addingTimeInterval(day), now: now)
        XCTAssertNil(moved.holdUntil)
        XCTAssertEqual(ExpiryRules.status(of: moved, now: now), .active(remaining: day))
    }

    func testWaitingFreezesOwnTimerAndResumesIt() {
        // 3 h left, wait for 2 days, stop waiting: still 3 h left.
        let held = ExpiryRules.hold(card(.screening, expiresIn: 3 * hour), days: 7, now: now)
        let later = now.addingTimeInterval(2 * day)
        XCTAssertEqual(ExpiryRules.status(of: held, now: later), .onHold(untilArchive: 5 * day))
        let resumed = ExpiryRules.removeHold(held, now: later)
        XCTAssertEqual(ExpiryRules.status(of: resumed, now: later), .active(remaining: 3 * hour))
    }

    func testRestartingWaitKeepsFreezePoint() {
        let first = ExpiryRules.hold(card(.screening, expiresIn: 3 * hour), days: 3, now: now)
        let restarted = ExpiryRules.hold(first, days: 5, now: now.addingTimeInterval(day))
        XCTAssertEqual(restarted.holdStartedAt, now)
        XCTAssertEqual(restarted.holdUntil, now.addingTimeInterval(6 * day))
    }

    func testHeldCardSitsOnTimelineAtHoldEnd() {
        let held = ExpiryRules.hold(card(.screening, expiresIn: hour, company: "Held"), days: 3, now: now)
        let other = card(.offer, expiresIn: day, company: "Other")
        let rows = BoardLayout.days(from: [held, other], now: now, calendar: utc).flatMap(\.rows)
        XCTAssertEqual(rows.map { $0.columns.flatMap { $0 }.first?.company }, ["Other", "Held"])
    }

    // MARK: Manual archive

    func testArchiveNowAndRestore() {
        let archived = ExpiryRules.archiveNow(card(.liveCoding, expiresIn: day), now: now)
        XCTAssertTrue(ExpiryRules.isArchived(archived, now: now))
        XCTAssertEqual(ExpiryRules.archiveReason(for: archived), .manual)
        let restored = ExpiryRules.restore(archived, newExpiry: now.addingTimeInterval(day), now: now)
        XCTAssertFalse(ExpiryRules.isArchived(restored, now: now))
        XCTAssertNil(restored.archivedManuallyAt)
    }

    func testMeetingURLAddsScheme() {
        var v = card(.screening, expiresIn: hour)
        v.meetingLink = "meet.google.com/abc-defg-hij"
        XCTAssertEqual(v.meetingURL?.absoluteString, "https://meet.google.com/abc-defg-hij")
    }
}
