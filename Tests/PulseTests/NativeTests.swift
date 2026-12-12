import XCTest
@testable import Pulse

final class NativeTests: XCTestCase {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var old: URL { root.appendingPathComponent("minutes.json") }
    var db: URL { root.appendingPathComponent("activity.sqlite") }
    var utc: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    func testKeyboardGeometryAndCodes() {
        XCTAssertEqual(Set(KeyboardLayoutSpec.keys.map(\.id)).count, 78)
        for (code, id) in KeyCodeMapper.map {
            XCTAssertNotNil(KeyboardLayoutSpec.key(withID: id), "\(code) \(id)")
        }
        XCTAssertEqual(HeatScale.level(0, max: 99), 0)
        XCTAssertEqual(HeatScale.level(99, max: 99), 5)
        XCTAssertEqual(KeyCodeMapper.specialKeyMap[117], "Delete")
    }

    func testMigrationDoesNotResurrectDeletedData() throws {
        var legacy = try Journal(file: old)
        legacy.record(.click)
        try legacy.save()
        var journal = try Journal(database: db, legacy: old)
        XCTAssertEqual(journal.minutes, legacy.minutes)
        XCTAssertTrue(journal.heat.isEmpty)
        try journal.clear()
        XCTAssertTrue(try Journal(database: db, legacy: old).minutes.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.path))
    }

    func testHourlyCountsAndIncrementalWrite() throws {
        var j = try Journal(database: db, legacy: old)
        j.press(49, shortcut: false, at: Date(timeIntervalSince1970: 30))
        try j.save()
        j.press(49, shortcut: true, at: Date(timeIntervalSince1970: 70))
        j.press(49, shortcut: false, at: Date(timeIntervalSince1970: 3600))
        XCTAssertEqual(try j.save().count, 2)
        var copy = try Journal(database: db, legacy: old)
        XCTAssertEqual(copy.heat, [0:["Space":2],3600:["Space":1]])
        XCTAssertEqual(copy.minutes, j.minutes)
        try copy.clear()
        XCTAssertTrue(try Journal(database: db, legacy: old).heat.isEmpty)
    }

    func testDayBoundaryAndFilters() throws {
        var j = try Journal(database: db, legacy: old)
        let day = Date(timeIntervalSince1970: 86400)
        for offset in [-60, 0, 60, 180, 21600] {
            j.press(49, shortcut: false, at: day.addingTimeInterval(Double(offset)))
        }
        j.record(.click, at: day)
        let all = Review(journal: j, date: day, calendar: utc)
        XCTAssertEqual(all.current.active, 4)
        XCTAssertEqual(all.current.longest, 2)
        XCTAssertEqual(all.current.bins[0], 4)
        XCTAssertEqual(all.trend.total, 5)
        XCTAssertEqual(all.trend.best, 2)
        let pointer = Review(journal: j, date: day, filter: .pointer, calendar: utc)
        XCTAssertEqual(pointer.current.active, 1)
        XCTAssertTrue(pointer.current.keys.isEmpty)
        let morning = Review(journal: j, date: day, filter: .keys, period: 1, calendar: utc)
        XCTAssertEqual(morning.current.keys, ["Space":1])
        XCTAssertEqual(morning.current.keyboard, 1)
    }
}
