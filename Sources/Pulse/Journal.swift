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

    init(time: Int, counts: [String: Int] = [:]) {
        self.time = time
        self.counts = counts
    }

    mutating func add(_ action: Action) {
        counts[action.rawValue, default: 0] += 1
    }
}

public struct Journal {
    public private(set) var minutes: [Minute] = []
    private var lastScroll: Date?
    private var pending = Set<Int>()
    private let file: URL
    private var database: Database?
    private var dirtyHours = Set<Int>()
    public private(set) var heat: [Int: [String: Int]] = [:]

    public init(database url: URL, legacy: URL) throws {
        file = url
        let db = try Database(url)
        try db.migrate(legacy)
        (minutes, heat) = try db.load()
        database = db
    }

    public mutating func press(_ code: UInt64, shortcut: Bool, at date: Date = Date()) {
        record(.key(Int(truncatingIfNeeded: code), shortcut: shortcut), at: date)
        guard let key = KeyCodeMapper.keyID(for: code) ?? KeyCodeMapper.specialKeyMap[code] else { return }
        let hour = Int(floor(date.timeIntervalSince1970 / 3600)) * 3600
        heat[hour, default: [:]][key, default: 0] += 1
        dirtyHours.insert(hour)
    }

    public init(file: URL) throws {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let data = try Data(contentsOf: file)
        for row in try JSONDecoder().decode([Minute].self, from: data).sorted(by: { $0.time < $1.time }) {
            guard minutes.last?.time != row.time, row.time % 60 == 0,
                  row.counts.allSatisfy({ Action(rawValue: $0.key) != nil && $0.value > 0 })
            else { throw CocoaError(.fileReadCorruptFile) }
            minutes.append(row)
        }
    }

    // Most events update the last minute. Handle clock corrections in sorted order.
    private func position(_ time: Int) -> Int {
        if let last = minutes.last, time >= last.time {
            return minutes.count - (time == last.time ? 1 : 0)
        }
        var low = 0, high = minutes.count
        while low < high {
            let mid = (low + high) / 2
            if minutes[mid].time < time { low = mid + 1 } else { high = mid }
        }
        return low
    }

    public mutating func record(_ action: Action, at now: Date = Date()) {
        if action == .scroll {
            defer { lastScroll = now }
            if let lastScroll, (0..<0.45).contains(now.timeIntervalSince(lastScroll)) { return }
        }
        let time = Int(floor(now.timeIntervalSince1970 / 60)) * 60
        let index = position(time)
        if index == minutes.count || minutes[index].time != time {
            minutes.insert(Minute(time: time), at: index)
        }
        minutes[index].add(action)
        pending.insert(time)
    }

    @discardableResult
    public mutating func save() throws -> [Minute] {
        guard !pending.isEmpty else { return [] }
        let delta = pending.sorted().map { minutes[position($0)] }
        if let database {
            try database.save(delta, heat: Dictionary(uniqueKeysWithValues: dirtyHours.map { ($0, heat[$0]!) }))
        } else {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(minutes).write(to: file, options: .atomic)
        }
        pending.removeAll()
        dirtyHours.removeAll()
        return delta
    }

    public mutating func clear() throws {
        if let database { try database.erase() }
        else if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        heat.removeAll()
        dirtyHours.removeAll()
        minutes.removeAll()
        lastScroll = nil
        pending.removeAll()
    }
}
