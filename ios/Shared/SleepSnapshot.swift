import Foundation

/// Last night's sleep, for the widget. The app writes it, the widget reads it.
struct SleepSnapshot: Codable, Equatable {
    static let widgetKind = "Sleep"

    var day: Date
    var start: Date?
    var end: Date?
    var asleepSeconds: Int
    var goalMinutes: Int

    static var example: SleepSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let start = today.addingTimeInterval(-45 * 60)
        let end = today.addingTimeInterval(6 * 3600 + 45 * 60)
        return SleepSnapshot(day: today, start: start, end: end, asleepSeconds: 7 * 3600 + 30 * 60, goalMinutes: 480)
    }

    private static var file: URL? { Signing.groupContainer?.appending(path: "sleep.json") }

    static func load() -> SleepSnapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(SleepSnapshot.self, from: data)
    }

    func save() {
        guard let file = Self.file else { return }
        try? JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    /// Returns this snapshot only when it belongs to `date` and has sleep recorded.
    func current(on date: Date, calendar: Calendar = .current) -> SleepSnapshot? {
        guard asleepSeconds > 0, calendar.isDate(day, inSameDayAs: date) else { return nil }
        return self
    }

    var progress: Double {
        Double(asleepSeconds) / Double(max(goalMinutes, 1) * 60)
    }

    var durationShort: String {
        let h = asleepSeconds / 3600
        let m = (asleepSeconds % 3600) / 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h) h" }
        return "\(m) min"
    }

    var timeRange: String? {
        guard let start, let end else { return nil }
        return "\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }
}
