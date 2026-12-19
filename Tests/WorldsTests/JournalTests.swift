import Foundation
import XCTest
import Worlds

final class JournalTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func journalURL() -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("Still/journal.json")
    }

    func testMissingFileReturnsAnEmptyJournal() throws {
        let url = journalURL()
        let journal = try Journal.load(from: url)
        XCTAssertEqual(journal.selected, .island)
        XCTAssertNil(journal.deadline)
        XCTAssertNil(journal.focusWorld)
        for world in WorldID.allCases {
            XCTAssertEqual(journal[world], ProgressState())
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testCreditsOriginalWorldOnceAtDeadline() {
        var journal = Journal()
        journal.selected = .pond
        journal[.pond].focus = 3
        journal.start(minutes: 2, now: now)
        journal.selected = .garden
        let end = now.addingTimeInterval(120)
        XCTAssertEqual(journal.deadline, end)
        XCTAssertEqual(journal.focusWorld, .pond)
        XCTAssertNil(journal.finishIfDue(now: end.addingTimeInterval(-0.01)))
        XCTAssertEqual(journal[.pond].focus, 3)
        XCTAssertEqual(journal.finishIfDue(now: end), .pond)
        XCTAssertNil(journal.deadline)
        XCTAssertNil(journal.focusWorld)
        XCTAssertNil(journal.finishIfDue(now: end))
        XCTAssertEqual(journal[.pond].focus, 4)
        XCTAssertEqual(journal.selected, .garden)
        XCTAssertEqual(journal[.garden].focus, 0)
    }

    func testCancellationAndInvalidDurationsDoNotEarnFocus() {
        var journal = Journal()
        journal.start(minutes: 1, now: now)
        journal.cancel()
        journal.start(minutes: 0, now: now)
        journal.start(minutes: -1, now: now)
        XCTAssertNil(journal.deadline)
        XCTAssertNil(journal.focusWorld)
        XCTAssertNil(journal.finishIfDue(now: now.addingTimeInterval(60)))
        XCTAssertEqual(journal[.island].focus, 0)
    }

    func testRestoresProgressAndSettlesOverdueSessionAcrossLaunches() throws {
        let url = journalURL()
        var journal = Journal()
        journal[.island].items.append(Item("tree", V(440, 600), 123, 2))
        journal.start(minutes: 25, now: now)
        journal.selected = .ocean
        journal[.ocean].values["depth"] = 0.75
        try journal.save(to: url)

        var resumed = try Journal.load(from: url)
        XCTAssertEqual(resumed, journal)
        let later = now.addingTimeInterval(3600)
        XCTAssertEqual(resumed.finishIfDue(now: later), .island)
        try resumed.save(to: url)

        var reopened = try Journal.load(from: url)
        XCTAssertNil(reopened.finishIfDue(now: later))
        XCTAssertEqual(reopened[.island].focus, 1)
        XCTAssertEqual(reopened[.island].items, journal[.island].items)
        XCTAssertEqual(reopened[.ocean], journal[.ocean])
    }

    func testFailedEncodingPreservesPreviousSaveAndCorruptDataThrows() throws {
        let url = journalURL()
        var journal = Journal()
        journal.selected = .sand
        try journal.save(to: url)
        let saved = journal
        journal[.sand].values["invalid"] = .nan
        XCTAssertThrowsError(try journal.save(to: url))
        XCTAssertEqual(try Journal.load(from: url), saved)

        try Data("{".utf8).write(to: url)
        XCTAssertThrowsError(try Journal.load(from: url))
    }
}
