import XCTest
@testable import Pulse

final class JournalTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString).appendingPathComponent("minutes.json")

    override func tearDownWithError() throws {
        let dir = file.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
    }

    func testClassify() {
        XCTAssertEqual(Action.key(0, shortcut: false), .left)
        XCTAssertEqual(Action.key(45, shortcut: false), .right)
        XCTAssertEqual(Action.key(49, shortcut: false), .space)
        XCTAssertEqual(Action.key(51, shortcut: false), .edit)
        XCTAssertEqual(Action.key(51, shortcut: true), .shortcut)
        XCTAssertEqual(Action.key(123, shortcut: false), .other)
    }

    func testMinuteAndMidnight() throws {
        var journal = try Journal(file: file)
        for t in [86400, 86399, 86398] {
            journal.record(.click, at: Date(timeIntervalSince1970: Double(t)))
        }
        XCTAssertEqual(journal.minutes.map(\.time), [86340, 86400])
        XCTAssertEqual(journal.minutes.map { $0.counts["click"] }, [2, 1])
    }

    func testScrollBurstCrossesMinute() throws {
        var journal = try Journal(file: file)
        for t in [59.8, 60, 60.3, 60.6, 61.1] {
            journal.record(.scroll, at: Date(timeIntervalSince1970: t))
        }
        XCTAssertEqual(journal.minutes.map { $0.counts["scroll"] }, [1, 1])
    }

    func testSaveResumeAndErase() throws {
        var a = try Journal(file: file)
        a.record(.space)
        try a.save()
        var b = try Journal(file: file)
        XCTAssertEqual(a.minutes,b.minutes)
        try b.clear()
        try b.save()
        XCTAssertTrue(try Journal(file: file).minutes.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testCorruptFileIsPreserved() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let bytes = Data("broken".utf8)
        try bytes.write(to: file)
        XCTAssertThrowsError(try Journal(file: file))
        XCTAssertEqual(try Data(contentsOf: file),bytes)
    }
}
