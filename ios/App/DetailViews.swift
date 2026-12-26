import Charts
import SwiftUI

/// One kind of data over a day, a week or a month.
struct MetricView: View {
    enum Period: String, CaseIterable, Identifiable {
        case day = "D", week = "S", month = "M"
        var id: Self { self }
    }

    @EnvironmentObject private var link: WatchLink
    @EnvironmentObject private var companion: Companion
    @State private var period: Period
    /// Where the finger is on the chart.
    @State private var touched: Date?
    let metric: Metric

    init(metric: Metric) {
        self.metric = metric
        _period = State(initialValue: metric == .sleep ? .week : .day)
    }

    var body: some View {
        let values = values
        let shown = touched.flatMap { touched in values.last { $0.date <= touched && touched < end(of: $0) } }
        let shownSleep = metric == .sleep ? shown.flatMap { link.archive.sleepSession(on: $0.date) } : nil
        let sleepList = metric == .sleep ? link.archive.sleepSessions(days: period == .week ? 7 : 30) : []
        List {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Periodo", selection: $period) {
                        // A night is one block: hours of one day say nothing about it
                        ForEach(Period.allCases.filter { metric != .sleep || $0 != .day }) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(shown.map(title) ?? summaryTitle).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(shown.map { summary([$0], isOne: true) } ?? summary(values))
                                .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            Text(metric.unit).font(.headline).foregroundStyle(.secondary)
                        }
                        if let shownSleep {
                            Text("Inicio \(shownSleep.startTimeText) · Fin \(shownSleep.endTimeText)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    chart(values).frame(height: 240)
                }
                .padding(.vertical, 8)
            } footer: {
                if metric == .energy {
                    Text("Todo lo que quemaste, incluido en reposo. No se guarda en Salud de Apple, que separa energía activa y en reposo.")
                } else if metric == .sleep && sleepList.isEmpty {
                    Text("Usa tu reloj al dormir con «Registrar salud» activo para ver tus horarios de inicio y fin.")
                }
            }
            if metric == .sleep {
                sleepSections(sleepList)
            }
            trends
        }
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func sleepSections(_ sessions: [SleepSession]) -> some View {
        if let latest = sessions.first {
            let header = Calendar.current.isDateInToday(latest.day)
                ? "Anoche"
                : "Último registro · \(latest.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))"
            Section(header) {
                LabeledContent("Inicio", value: latest.startTimeText)
                LabeledContent("Fin", value: latest.endTimeText)
                LabeledContent("Duración", value: latest.durationText)
            }
            Section {
                ForEach(sessions) { session in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                .font(.subheadline.weight(.medium))
                            Text("Inicio \(session.startTimeText) · Fin \(session.endTimeText)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(session.durationText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Metric.sleep.color)
                            .monospacedDigit()
                    }
                }
            } header: {
                Text("Horarios de sueño")
            } footer: {
                Text("Horarios detectados automáticamente por el reloj cuando «Registrar salud» está activo.")
            }
        }
        if let regularity = link.archive.sleepRegularity(days: 7, goalMinutes: companion.sleepGoalMinutes) {
            Section("Regularidad (7 días)") {
                LabeledContent("Acostarse promedio", value: regularity.startTimeText)
                LabeledContent("Despertar promedio", value: regularity.endTimeText)
                LabeledContent("Meta cumplida", value: "\(regularity.goalMetDays) de \(regularity.daysSampled) noches")
            }
        }
    }

    /// This week next to the one before. Today isn't over yet, so it doesn't count.
    @ViewBuilder private var trends: some View {
        let recent = link.archive.weeklyAverage(metric, ago: 1), before = link.archive.weeklyAverage(metric, ago: 8)
        if let recent {
            Section {
                LabeledContent(metric == .heartRate ? "Reposo, últimos 7 días" : "Últimos 7 días", value: text(recent))
                if let before {
                    LabeledContent("7 días anteriores", value: text(before))
                    if before > 0 {
                        let change = (recent - before) / before
                        LabeledContent("Cambio") {
                            let symbol = abs(change) < 0.005 ? "equal" : change > 0 ? "arrow.up" : "arrow.down"
                            Text("\(Image(systemName: symbol)) \(abs(change).formatted(.percent.precision(.fractionLength(0))))")
                        }
                    }
                }
                if metric == .steps {
                    let days = link.archive.daily(.steps, days: 7, ago: 1)
                    LabeledContent("Meta cumplida", value: "\(days.filter { $0.high >= Double(companion.stepGoal) }.count) de 7 días")
                } else if metric == .sleep {
                    let days = link.archive.daily(.sleep, days: 7, ago: 1)
                    let targetHours = Double(companion.sleepGoalMinutes) / 60.0
                    LabeledContent("Meta cumplida", value: "\(days.filter { $0.high >= targetHours }.count) de 7 días")
                }
            } header: {
                Text("Tendencias")
            } footer: {
                Text(metric == .heartRate
                    ? "Una estimación a partir de las lecturas más bajas de cada día. No es consejo médico."
                    : "Promedios diarios, sin contar hoy.")
            }
        }
    }

    private func text(_ value: Double) -> String { "\(metric.text(value)) \(metric.unit)" }

    private func end(of value: ChartValue) -> Date {
        Calendar.current.date(byAdding: period == .day ? .hour : .day, value: 1, to: value.date)!
    }

    private func title(_ value: ChartValue) -> String {
        period == .day
            ? value.date.formatted(.dateTime.hour()).uppercased()
            : value.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased()
    }

    private var values: [ChartValue] {
        switch period {
        case .day: link.archive.hourly(metric, on: .now)
        case .week: link.archive.daily(metric, days: 7)
        case .month: link.archive.daily(metric, days: 30)
        }
    }

    private var summaryTitle: String {
        if metric == .heartRate { return "RANGO" }
        return period == .day ? "TOTAL" : "PROMEDIO DIARIO"
    }

    private func summary(_ values: [ChartValue], isOne: Bool = false) -> String {
        guard !values.isEmpty else { return "--" }
        if metric == .heartRate {
            let low = values.map(\.low).min()!, high = values.map(\.high).max()!
            return "\(metric.text(low))–\(metric.text(high))"
        }
        let total = values.reduce(0) { $0 + $1.high }
        return metric.text(period == .day || isOne ? total : total / Double(values.count))
    }

    /// The whole period, so empty hours and days show as gaps.
    private var domain: ClosedRange<Date> {
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        let days = period == .day ? 0 : period == .week ? 6 : 29
        return calendar.date(byAdding: .day, value: -days, to: today)!...end
    }

    private func chart(_ values: [ChartValue]) -> some View {
        Chart {
            ForEach(values) { value in
                BarMark(
                    x: .value("Hora", value.date, unit: period == .day ? .hour : .day),
                    // A single heart rate still needs some height to be seen
                    yStart: .value("Mín", metric == .heartRate ? value.low - 1 : 0),
                    yEnd: .value("Máx", metric == .heartRate ? value.high + 1 : value.high),
                    width: .ratio(metric == .heartRate ? 0.45 : 0.7)
                )
                .foregroundStyle(metric.color.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            if metric == .steps, period != .day {
                RuleMark(y: .value("Meta", companion.stepGoal))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            } else if metric == .sleep {
                RuleMark(y: .value("Meta", Double(companion.sleepGoalMinutes) / 60.0))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .chartXSelection(value: $touched)
        .chartXScale(domain: domain)
        .chartYScale(domain: .automatic(includesZero: metric != .heartRate))
        .chartXAxis {
            switch period {
            case .day:
                AxisMarks(values: .stride(by: .hour, count: 6)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour())
                }
            case .week:
                AxisMarks(values: .stride(by: .day)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            case .month:
                AxisMarks(values: .stride(by: .day, count: 7)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
        }
        .overlay {
            if values.isEmpty { Text("Sin datos").font(.headline).foregroundStyle(.secondary) }
        }
    }
}

/// Everything the watch says about itself.
struct WatchDetailsView: View {
    @EnvironmentObject private var link: WatchLink

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    BatteryRing(battery: link.watch?.battery, isCharging: link.watch?.isCharging ?? false, lineWidth: 11)
                        .frame(width: 130, height: 130)
                    Text(link.watch?.battery.map { "\($0)%" } ?? "--")
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    Text(link.link.text).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            Section("Estado") {
                row("Cargando", yesNo(link.watch?.isCharging))
                row("En muñeca", yesNo(link.watch?.isOnWrist))
                row("Ahorro de batería", onOff(link.watch?.isBatterySaverOn))
                row("Registrando salud", onOff(link.watch?.isRecording))
                row("Temp. de batería", link.details?.batteryC.map { "\(Int($0.rounded())) °C" })
                row("Última actualización", link.watch.map { $0.updatedAt.formatted(.relative(presentation: .named)) })
            }
            Section {
                row("Modelo", link.details?.model)
                row("Versión Android", link.details?.android)
                row("Versión Galaxios", link.details?.app)
                row("Espacio libre", storage)
                row("Último reinicio", link.details?.uptimeS.map {
                    Date.now.addingTimeInterval(-Double($0)).formatted(.relative(presentation: .named))
                })
            } header: {
                Text("Acerca de")
            } footer: {
                if Signing.groupContainer == nil {
                    Text("Esta instalación no puede compartir datos con su widget, por lo que quedará vacío. Firma la app con una herramienta que soporte App Groups (como BariStore o SideStore).")
                }
            }
        }
        .navigationTitle(link.watch?.name ?? "Galaxy Watch")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { link.refresh() }
    }

    private var storage: String? {
        guard let free = link.details?.freeMB, let total = link.details?.totalMB else { return nil }
        func size(_ megabytes: Int) -> String {
            (Int64(megabytes) * 1_048_576).formatted(.byteCount(style: .file))
        }
        return "\(size(free)) de \(size(total))"
    }

    private func yesNo(_ value: Bool?) -> String? { value.map { $0 ? "Sí" : "No" } }
    private func onOff(_ value: Bool?) -> String? { value.map { $0 ? "Sí" : "No" } }

    private func row(_ title: String, _ value: String?) -> some View {
        LabeledContent(title, value: value ?? "--")
    }
}
