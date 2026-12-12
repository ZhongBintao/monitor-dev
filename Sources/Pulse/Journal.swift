import Foundation

public enum Action: String, Codable, CaseIterable {
    case left, right, space, edit, other, shortcut, click, scroll

    // Classify physical ANSI positions immediately. Never retain the key code.
    public static func key(_ code: Int, shortcut: Bool) -> Action {
        if shortcut { return .shortcut }
        switch code {
        case 49: return .space
        case 36, 51, 117, 76: return .edit
        case 0...9, 12...15, 17, 18...21, 23, 50: return .left
        case 11, 16, 22, 24...35, 37...47: return .right
        default: return .other
        }
    }
}

public struct Minute: Codable, Equatable {
    public let time: Int
    public private(set) var counts: [String: Int] = [:]

    mutating func add(_ action: Action) {
        counts[action.rawValue, default: 0] += 1
    }
}

public struct Journal {
    private var rows: [Int: Minute] = [:]
    private var lastScroll: Date?
    private var dirty = false
    private let file: URL
    public var minutes: [Minute] { rows.values.sorted { $0.time < $1.time } }

    public init(file: URL) throws {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let data = try Data(contentsOf: file)
        for row in try JSONDecoder().decode([Minute].self, from: data) {
            guard rows[row.time] == nil, row.time % 60 == 0,
                  row.counts.allSatisfy({ Action(rawValue: $0.key) != nil && $0.value > 0 })
            else { throw CocoaError(.fileReadCorruptFile) }
            rows[row.time] = row
        }
    }

    public mutating func record(_ action: Action, at now: Date = Date()) {
        if action == .scroll {
            defer { lastScroll = now }
            if let lastScroll, (0..<0.45).contains(now.timeIntervalSince(lastScroll)) { return }
        }
        let time = Int(floor(now.timeIntervalSince1970 / 60)) * 60
        rows[time, default: Minute(time: time)].add(action)
        dirty = true
    }

    public mutating func save() throws {
        guard dirty else { return }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(minutes).write(to: file, options: .atomic)
        dirty = false
    }

    public mutating func clear() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        rows.removeAll()
        lastScroll = nil
        dirty = false
    }
}
