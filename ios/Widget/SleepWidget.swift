import SwiftUI
import WidgetKit

struct SleepEntry: TimelineEntry {
    let date: Date
    let snapshot: SleepSnapshot?

    var current: SleepSnapshot? { snapshot?.current(on: date) }
    var goalMinutes: Int { max(snapshot?.goalMinutes ?? 480, 1) }
}

/// The app reloads it when sleep arrives or the goal changes; at midnight it resets until the next night.
struct SleepProvider: TimelineProvider {
    func placeholder(in context: Context) -> SleepEntry { SleepEntry(date: .now, snapshot: .example) }

    func getSnapshot(in context: Context, completion: @escaping (SleepEntry) -> Void) {
        completion(SleepEntry(date: .now, snapshot: SleepSnapshot.load() ?? (context.isPreview ? .example : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SleepEntry>) -> Void) {
        let snapshot = SleepSnapshot.load()
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))!
        completion(Timeline(
            entries: [SleepEntry(date: .now, snapshot: snapshot), SleepEntry(date: midnight, snapshot: snapshot)],
            policy: .atEnd
        ))
    }
}

struct SleepWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SleepEntry

    private var current: SleepSnapshot? { entry.current }
    private var progress: Double { min(current?.progress ?? 0, 1) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "bed.double.fill")
            } currentValueLabel: {
                Text(current.map { "\($0.asleepSeconds / 3600)h" } ?? "--")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(current?.durationShort ?? "Sin sueño", systemImage: "bed.double.fill")
                    .font(.headline)
                    .lineLimit(1)
                Gauge(value: progress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                Text(current?.timeRange ?? "Usa el reloj al dormir").font(.caption).lineLimit(1)
            }
            .widgetAccentable()
        case .accessoryInline:
            Label(current?.durationShort ?? "Sin sueño", systemImage: "bed.double.fill")
        default:
            SmallSleepView(sleep: current, goalMinutes: entry.goalMinutes)
        }
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SleepSnapshot.widgetKind, provider: SleepProvider()) { entry in
            SleepWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Sueño")
        .description("Tu última noche de sueño, horarios y avance hacia tu meta.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
