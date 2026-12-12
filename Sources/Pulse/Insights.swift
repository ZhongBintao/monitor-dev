import Foundation

public enum InputFilter: String, CaseIterable {
    case all = "全部输入", keys = "键盘", pointer = "点击与滚动"
    func includes(_ name: String) -> Bool {
        let pointer = name == "click" || name == "scroll"
        return self == .all || (self == .pointer) == pointer
    }
}

public struct DayStats {
    public var active = 0
    public var longest = 0
    public var end: Date?
    public var totals: [String: Int] = [:]
    public var bins = Array(repeating: 0, count: 96)
    public var hours = Array(repeating: 0, count: 24)
    public var keys: [String: Int] = [:]
    public init() {}
    public var inputs: Int { totals.values.reduce(0,+) }
    public var keyboard: Int { inputs - totals["click", default: 0] - totals["scroll", default: 0] }
}

public struct Review {
    public var dates: [Date]
    public private(set) var days: [Date: DayStats] = [:]
    public var current: DayStats { days[dates.last!] ?? DayStats() }

    public init(journal: Journal, date: Date, filter: InputFilter = .all,
                period: Int = -1, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: date)
        dates = (-27...0).map { calendar.date(byAdding: .day, value: $0, to: today)! }
        let start = Int(dates[0].timeIntervalSince1970)
        let stop = Int(calendar.date(byAdding: .day, value: 1, to: today)!.timeIntervalSince1970)
        var last: Int?
        var streak = 0
        for row in journal.minutes.reversed() {
            if row.time < start { break }
            guard row.time < stop else { continue }
            let instant = Date(timeIntervalSince1970: Double(row.time))
            let hour = calendar.component(.hour, from: instant)
            guard period < 0 || period == hour / 6 else { continue }
            let counts = row.counts.filter { filter.includes($0.key) }
            guard !counts.isEmpty else { continue }
            let day = calendar.startOfDay(for: instant)
            let slot = hour * 4 + calendar.component(.minute, from: instant) / 15
            streak = last == row.time + 60 && days[day] != nil ? streak + 1 : 1
            last = row.time
            days[day, default: DayStats()].active += 1
            days[day]!.hours[hour] += 1
            days[day]!.bins[slot] += counts.values.reduce(0,+)
            days[day]!.totals.merge(counts, uniquingKeysWith: +)
            if streak >= days[day]!.longest {
                days[day]!.longest = streak
                days[day]!.end = instant.addingTimeInterval(Double(streak * 60))
            }
        }
        if filter != .pointer {
            for (time, keys) in journal.heat where time >= Int(today.timeIntervalSince1970) && time < stop {
                let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: Double(time)))
                if period < 0 || period == hour / 6 {
                    days[today, default: DayStats()].keys.merge(keys, uniquingKeysWith: +)
                }
            }
        }
    }
}

public struct Trend {
    public var active = 0, best = 0, total = 0, peak = 0
    public var weekdays = 0, weekends = 0, week = 0, previous = 0
    public var hours = Array(repeating: 0, count: 24)
}

extension Review {
    public var trend: Trend {
        var t = Trend()
        var streak = 0
        for (index, date) in dates.enumerated() {
            let day = days[date] ?? DayStats()
            let n = day.active
            if n > 0 { t.active += 1; streak += 1 } else { streak = 0 }
            t.best = max(t.best, streak)
            t.peak = max(t.peak, n)
            t.total += n
            if index >= 21 { t.week += n } else if index >= 14 { t.previous += n }
            if [1,7].contains(Calendar.current.component(.weekday, from: date)) { t.weekends += n }
            else { t.weekdays += n }
            for i in t.hours.indices { t.hours[i] += day.hours[i] }
        }
        return t
    }
}
