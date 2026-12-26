import SwiftUI

/// One kind of health data as the app shows it, named and colored as in Apple Health.
enum Metric: String, CaseIterable, Identifiable {
    case steps, heartRate, distance, sleep, energy, floors

    var id: Self { self }

    var type: HealthType {
        switch self {
        case .steps: .steps
        case .heartRate: .heartRate
        case .distance: .distance
        case .sleep: .sleep
        case .energy: .calories
        case .floors: .floors
        }
    }

    var title: String {
        switch self {
        case .steps: "Pasos"
        case .heartRate: "Ritmo cardíaco"
        case .distance: "Distancia"
        case .sleep: "Sueño"
        case .energy: "Energía total"
        case .floors: "Pisos subidos"
        }
    }

    var symbol: String {
        switch self {
        case .steps: "figure.walk"
        case .heartRate: "heart.fill"
        case .distance: "point.topleft.down.to.point.bottomright.curvepath"
        case .sleep: "bed.double.fill"
        case .energy: "flame.fill"
        case .floors: "figure.stairs"
        }
    }

    var color: Color {
        switch self {
        case .steps: .move
        case .energy, .floors, .distance: .orange
        case .heartRate: .pink
        case .sleep: .teal
        }
    }

    /// Seconds for sleep, metres for distance.
    func raw(_ record: HealthRecord) -> Double {
        self == .sleep ? Double(record.duration) : Double(record.value)
    }

    /// From that to the unit shown: hours, and kilometres or miles.
    var scale: Double {
        switch self {
        case .sleep: 1 / 3600
        case .distance: 1 / DistanceUnits.current.metres
        default: 1
        }
    }

    func converted(_ record: HealthRecord) -> Double { raw(record) * scale }

    var unit: String {
        switch self {
        case .steps: "pasos"
        case .heartRate: "BPM"
        case .distance: DistanceUnits.current.name
        case .sleep: "h"
        case .energy: "kcal"
        case .floors: "pisos"
        }
    }

    func text(_ value: Double) -> String {
        switch self {
        case .distance: value.formatted(.number.precision(.fractionLength(2)))
        case .sleep: value.formatted(.number.precision(.fractionLength(1)))
        default: value.formatted(.number.precision(.fractionLength(0)))
        }
    }
}

/// A bar in a chart. Heart rate has a range, the others only a total.
struct ChartValue: Identifiable, Equatable {
    var date: Date
    var low: Double
    var high: Double
    var id: Date { date }
}

/// A clustered sleep session with its assigned day, start/end timestamps, and total asleep seconds.
struct SleepSession: Identifiable, Equatable {
    let day: Date
    let start: Date
    let end: Date
    let asleepSeconds: Int
    let segments: Int

    var id: TimeInterval { start.timeIntervalSince1970 }
    var hours: Double { Double(asleepSeconds) / 3600 }
    var startTimeText: String { start.formatted(date: .omitted, time: .shortened) }
    var endTimeText: String { end.formatted(date: .omitted, time: .shortened) }
    var timeRange: String { "\(startTimeText) – \(endTimeText)" }
    var durationText: String {
        let h = asleepSeconds / 3600
        let m = (asleepSeconds % 3600) / 60
        if h > 0 && m > 0 { return "\(h) h \(m) min" }
        if h > 0 { return "\(h) h" }
        return "\(m) min"
    }
}

/// Seven-day sleep schedule consistency computed with a 24-hour circular mean.
struct SleepRegularity: Equatable {
    let averageStartMinutes: Int
    let averageEndMinutes: Int
    let daysSampled: Int
    let goalMetDays: Int

    var startTimeText: String { Self.format(minutesOfDay: averageStartMinutes) }
    var endTimeText: String { Self.format(minutesOfDay: averageEndMinutes) }

    static func format(minutesOfDay: Int, calendar: Calendar = .current) -> String {
        let normalized = ((minutesOfDay % 1440) + 1440) % 1440
        let start = calendar.startOfDay(for: .now)
        let date = calendar.date(byAdding: .minute, value: normalized, to: start) ?? start
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Circular mean in minutes since midnight so 23:30 and 00:30 average to 00:00 instead of 12:00.
    static func circularMeanMinutes(_ values: [Int]) -> Int {
        guard !values.isEmpty else { return 0 }
        let twoPi = 2.0 * Double.pi
        var sumSin = 0.0
        var sumCos = 0.0
        for value in values {
            let angle = twoPi * (Double(((value % 1440) + 1440) % 1440) / 1440.0)
            sumSin += sin(angle)
            sumCos += cos(angle)
        }
        var meanAngle = atan2(sumSin, sumCos)
        if meanAngle < 0 { meanAngle += twoPi }
        return Int((meanAngle / twoPi * 1440.0).rounded()) % 1440
    }
}

extension HealthArchive {
    /// Gaps up to 2 hours merge brief wakeups into the same sleep session; longer gaps stay separate.
    static let sleepMergeGapSeconds = 2 * 3600

    static func clusterSleep(_ records: [HealthRecord], day: Date) -> [SleepSession] {
        let sorted = records
            .filter { $0.type == .sleep && $0.duration > 0 }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        guard let first = sorted.first else { return [] }

        var sessions: [SleepSession] = []
        var sessionStart = Int(first.start)
        var sessionEnd = first.end
        var asleep = Int(first.duration)
        var segments = 1

        for record in sorted.dropFirst() {
            let recordStart = Int(record.start)
            let recordEnd = record.end
            if recordStart - sessionEnd <= sleepMergeGapSeconds {
                let effectiveStart = max(recordStart, sessionEnd)
                if recordEnd > effectiveStart {
                    asleep += recordEnd - effectiveStart
                }
                sessionEnd = max(sessionEnd, recordEnd)
                segments += 1
            } else {
                sessions.append(
                    SleepSession(
                        day: day,
                        start: Date(timeIntervalSince1970: TimeInterval(sessionStart)),
                        end: Date(timeIntervalSince1970: TimeInterval(sessionEnd)),
                        asleepSeconds: asleep,
                        segments: segments
                    )
                )
                sessionStart = recordStart
                sessionEnd = recordEnd
                asleep = Int(record.duration)
                segments = 1
            }
        }
        sessions.append(
            SleepSession(
                day: day,
                start: Date(timeIntervalSince1970: TimeInterval(sessionStart)),
                end: Date(timeIntervalSince1970: TimeInterval(sessionEnd)),
                asleepSeconds: asleep,
                segments: segments
            )
        )
        return sessions
    }

    static func primarySleep(in sessions: [SleepSession]) -> SleepSession? {
        sessions.max {
            if $0.asleepSeconds != $1.asleepSeconds { return $0.asleepSeconds < $1.asleepSeconds }
            return $0.end < $1.end
        }
    }

    func sleepSessions(
        days: Int, ago: Int = 0, now: Date = .now, calendar: Calendar = .current
    ) -> [SleepSession] {
        byDay(.sleep, days: days, ago: ago, now: now, calendar: calendar)
            .flatMap { day, records in Self.clusterSleep(records, day: day) }
            .sorted { $0.end > $1.end }
    }

    func sleepSession(on day: Date, calendar: Calendar = .current) -> SleepSession? {
        let startOfDay = calendar.startOfDay(for: day)
        let records = byDay(.sleep, days: 1, now: startOfDay, calendar: calendar)[startOfDay] ?? []
        return Self.primarySleep(in: Self.clusterSleep(records, day: startOfDay))
    }

    func lastNightSleep(now: Date = .now, calendar: Calendar = .current) -> SleepSession? {
        sleepSession(on: now, calendar: calendar)
    }

    func sleepRegularity(
        days: Int = 7, goalMinutes: Int, now: Date = .now, calendar: Calendar = .current
    ) -> SleepRegularity? {
        let grouped = byDay(.sleep, days: days, now: now, calendar: calendar)
        let primaries = grouped.compactMap { day, records in
            Self.primarySleep(in: Self.clusterSleep(records, day: day))
        }
        guard primaries.count >= 2 else { return nil }
        func minutesOfDay(_ date: Date) -> Int {
            let comps = calendar.dateComponents([.hour, .minute], from: date)
            return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        }
        let avgStart = SleepRegularity.circularMeanMinutes(primaries.map { minutesOfDay($0.start) })
        let avgEnd = SleepRegularity.circularMeanMinutes(primaries.map { minutesOfDay($0.end) })
        let goalSeconds = max(goalMinutes, 1) * 60
        let goalMet = primaries.filter { $0.asleepSeconds >= goalSeconds }.count
        return SleepRegularity(
            averageStartMinutes: avgStart,
            averageEndMinutes: avgEnd,
            daysSampled: primaries.count,
            goalMetDays: goalMet
        )
    }

    /// The moment that decides which day a record counts for, in seconds since 1970. A night
    /// belongs to the day it ends on, so evenings count ahead.
    private static func moment(_ record: HealthRecord, _ metric: Metric) -> Int {
        metric == .sleep ? record.end + 6 * 3600 : Int(record.start)
    }

    /// Records by the day they count for: `days` days, the last one `ago` days before today.
    private func byDay(
        _ metric: Metric, days: Int, ago: Int = 0, now: Date, calendar: Calendar
    ) -> [Date: [HealthRecord]] {
        let today = calendar.startOfDay(for: now)
        let starts = (0...days).map { calendar.date(byAdding: .day, value: $0 + 1 - days - ago, to: today)! }
        let seconds = starts.map { Int($0.timeIntervalSince1970) }
        var result: [Date: [HealthRecord]] = [:]
        for record in byType[metric.type] ?? [] {
            let moment = Self.moment(record, metric)
            guard moment >= seconds[0], let next = seconds.firstIndex(where: { $0 > moment }) else { continue }
            result[starts[next - 1], default: []].append(record)
        }
        return result
    }

    func latest(_ metric: Metric) -> HealthRecord? { byType[metric.type]?.last }

    /// The number on the card: the latest heart rate, or today's total. Nil without data.
    func today(_ metric: Metric, now: Date = .now, calendar: Calendar = .current) -> Double? {
        if metric == .heartRate { return latest(metric).map(metric.converted) }
        return daily(metric, days: 1, now: now, calendar: calendar).first?.high
    }

    func hourly(_ metric: Metric, on date: Date, calendar: Calendar = .current) -> [ChartValue] {
        let day = byDay(metric, days: 1, now: date, calendar: calendar).values.first ?? []
        return chart(Dictionary(grouping: day) { calendar.dateInterval(of: .hour, for: $0.startDate)!.start }, metric)
    }

    func daily(
        _ metric: Metric, days: Int, ago: Int = 0, now: Date = .now, calendar: Calendar = .current
    ) -> [ChartValue] {
        chart(byDay(metric, days: days, ago: ago, now: now, calendar: calendar), metric)
    }

    private func chart(_ groups: [Date: [HealthRecord]], _ metric: Metric) -> [ChartValue] {
        let scale = metric.scale
        return groups.map { date, group in
            let values = group.map(metric.raw)
            return metric == .heartRate
                ? ChartValue(date: date, low: values.min()!, high: values.max()!)
                : ChartValue(date: date, low: 0, high: values.reduce(0, +) * scale)
        }
        .sorted { $0.date < $1.date }
    }

    /// The daily average of a week that ended `ago` days before today. Nil with too little to compare.
    func weeklyAverage(
        _ metric: Metric, ago: Int, now: Date = .now, calendar: Calendar = .current
    ) -> Double? {
        if metric == .heartRate { return restingHeartRate(days: 7, ago: ago, now: now, calendar: calendar) }
        let days = daily(metric, days: 7, ago: ago, now: now, calendar: calendar)
        return days.count < 3 ? nil : days.reduce(0) { $0 + $1.high } / Double(days.count)
    }

    /// An estimate: the average of each day's lowest tenth. A day with few readings says too little.
    func restingHeartRate(
        days: Int, ago: Int = 0, now: Date = .now, calendar: Calendar = .current
    ) -> Double? {
        let rates = byDay(.heartRate, days: days, ago: ago, now: now, calendar: calendar).values
            .filter { $0.count >= 20 }
            .map { day -> Double in
                let lowest = day.map { Double($0.value) }.sorted().prefix(day.count / 10)
                return lowest.reduce(0, +) / Double(lowest.count)
            }
        return rates.isEmpty ? nil : rates.reduce(0, +) / Double(rates.count)
    }
}
