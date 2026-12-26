import AppIntents

struct SetWatchDoNotDisturbIntent: AppIntent {
    static let title: LocalizedStringResource = "No molestar en el reloj"
    static let description = IntentDescription("Activa o desactiva No molestar en tu Galaxy Watch.")
    static var parameterSummary: some ParameterSummary { Summary("Activar No molestar en el reloj: \(\.$isOn)") }

    @Parameter(title: "Activado", default: true) var isOn: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchActions.setDoNotDisturb?(isOn)
        return .result()
    }
}

/// Settings > Focus > a Focus > Add Filter: the watch goes quiet or enters night mode with the iPhone.
struct WatchFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Galaxy Watch"
    static let description = IntentDescription("Activa No molestar o Modo noche en tu reloj durante este modo de concentración.")

    /// Off by default: iOS runs the filter with the defaults when the Focus ends.
    @Parameter(title: "No molestar en el reloj", default: false) var isQuiet: Bool
    @Parameter(title: "Modo noche (apagar pantalla siempre activa y bajar brillo)", default: false) var nightDisplay: Bool

    var displayRepresentation: DisplayRepresentation {
        let subtitle: LocalizedStringResource = switch (isQuiet, nightDisplay) {
        case (true, true): "No molestar + Modo noche"
        case (true, false): "No molestar activado"
        case (false, true): "Modo noche activado"
        case (false, false): "Desactivado"
        }
        return DisplayRepresentation(title: "Galaxy Watch", subtitle: subtitle)
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchActions.setFocus?(isQuiet || nightDisplay, isQuiet, nightDisplay)
        return .result()
    }
}

struct SetWatchNightModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Modo noche en el reloj"
    static let description = IntentDescription("Activa o desactiva No molestar y atenuación de pantalla en tu Galaxy Watch.")
    static var parameterSummary: some ParameterSummary { Summary("Activar Modo noche en el reloj: \(\.$isOn)") }

    @Parameter(title: "Activado", default: true) var isOn: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchActions.setFocus?(isOn, isOn, isOn)
        return .result()
    }
}

struct WatchBatteryIntent: AppIntent {
    static let title: LocalizedStringResource = "Consultar batería del reloj"
    static let description = IntentDescription("Cuánta carga le queda a tu Galaxy Watch, en porcentaje.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard let battery = WatchLink.shared.watch?.battery else { throw WatchNotNear() }
        return .result(value: battery, dialog: "A tu reloj le queda \(battery) por ciento.")
    }
}

struct StepsIntent: AppIntent {
    static let title: LocalizedStringResource = "Consultar pasos de hoy"
    static let description = IntentDescription("Los pasos que contó tu Galaxy Watch hoy.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let steps = Int(WatchLink.shared.archive.today(.steps) ?? 0)
        return .result(value: steps, dialog: "Llevas \(steps) pasos hoy.")
    }
}

struct SleepIntent: AppIntent {
    static let title: LocalizedStringResource = "Consultar sueño de anoche"
    static let description = IntentDescription("Cuánto dormiste anoche y tus horarios de inicio y fin según tu Galaxy Watch.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let session = WatchLink.shared.archive.lastNightSleep() else {
            return .result(value: "", dialog: "Todavía no hay registro de sueño de anoche.")
        }
        let summary = "\(session.durationText), de \(session.startTimeText) a \(session.endTimeText)"
        return .result(value: summary, dialog: "Dormiste \(summary).")
    }
}

enum WatchMeasurement: String, AppEnum {
    case heart, oxygen, skin, hrv, body, ecg

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Medición"
    static let caseDisplayRepresentations: [WatchMeasurement: DisplayRepresentation] = [
        .heart: "Frecuencia cardíaca", .oxygen: "Oxígeno en sangre", .skin: "Temperatura de la piel",
        .hrv: "Estrés y VFC", .body: "Composición corporal", .ecg: "ECG"
    ]
}

struct MeasureOnWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Medir en el reloj"
    static let description = IntentDescription("Inicia una medición en tu Galaxy Watch con Galaxios Salud. El resultado se guarda en Galaxios y en Salud.")
    static var parameterSummary: some ParameterSummary { Summary("Medir \(\.$kind) en el reloj") }

    @Parameter(title: "Medición", default: .heart) var kind: WatchMeasurement

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WatchActions.measure?(kind.rawValue, 0) == true else { throw WatchNotNear() }
        return .result(dialog: "Mira tu reloj.")
    }
}

struct BreatheOnWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Respirar en el reloj"
    static let description = IntentDescription("Inicia una sesión de respiración en tu Galaxy Watch, guardada en Salud como minutos de atención plena.")
    static var parameterSummary: some ParameterSummary { Summary("Respirar \(\.$minutes) minutos en el reloj") }

    @Parameter(title: "Minutos", default: 1, inclusiveRange: (1, 10)) var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WatchActions.measure?("breathe", minutes) == true else { throw WatchNotNear() }
        return .result(dialog: "Mira tu reloj.")
    }
}

struct LatestReadingIntent: AppIntent {
    static let title: LocalizedStringResource = "Última medición del reloj"
    static let description = IntentDescription("La última medición de frecuencia cardíaca, oxígeno en sangre u otra de tu Galaxy Watch.")
    static var parameterSummary: some ParameterSummary { Summary("Última medición de \(\.$kind)") }

    @Parameter(title: "Medición", default: .heart) var kind: WatchMeasurement

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let item = ReadingsSnapshot.load()?.items.first(where: { $0.kind == kind.rawValue }) else {
            return .result(value: "", dialog: "Todavía no hay mediciones de ese tipo.")
        }
        let when = item.date.formatted(.relative(presentation: .named))
        return .result(value: item.headline, dialog: "\(item.headline), \(when).")
    }
}

struct SetWatchAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Poner alarma en el reloj"
    static let description = IntentDescription("Agrega una alarma a la app Reloj de tu Galaxy Watch.")
    static var parameterSummary: some ParameterSummary { Summary("Poner alarma en el reloj a las \(\.$time)") }

    @Parameter(title: "Hora") var time: Date
    @Parameter(title: "Etiqueta", default: "") var label: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        guard WatchActions.setAlarm?(parts.hour ?? 7, parts.minute ?? 0, label) == true else { throw WatchNotNear() }
        return .result(dialog: "Alarma puesta en tu reloj a las \(time.formatted(date: .omitted, time: .shortened)).")
    }
}

struct WatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MeasureOnWatchIntent(),
            phrases: ["Mide mi \(\.$kind) con \(.applicationName)", "Medir en mi reloj con \(.applicationName)"],
            shortTitle: "Medir en el reloj", systemImageName: "heart.text.square"
        )
        AppShortcut(
            intent: BreatheOnWatchIntent(),
            phrases: ["Respirar con \(.applicationName)", "Iniciar respiración en mi reloj con \(.applicationName)"],
            shortTitle: "Respirar", systemImageName: "wind"
        )
        AppShortcut(
            intent: LatestReadingIntent(),
            phrases: ["Mi última \(\.$kind) en \(.applicationName)", "Última medición del reloj en \(.applicationName)"],
            shortTitle: "Última medición", systemImageName: "waveform.path.ecg"
        )
        AppShortcut(
            intent: FindWatchIntent(),
            phrases: ["Buscar mi reloj con \(.applicationName)", "Hacer sonar mi reloj con \(.applicationName)"],
            shortTitle: "Buscar mi reloj", systemImageName: "applewatch.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: WatchBatteryIntent(),
            phrases: ["Batería del reloj en \(.applicationName)", "Cuánta batería tiene mi reloj en \(.applicationName)"],
            shortTitle: "Batería del reloj", systemImageName: "battery.75percent"
        )
        AppShortcut(
            intent: StepsIntent(),
            phrases: ["Mis pasos en \(.applicationName)", "Cuántos pasos llevo hoy en \(.applicationName)"],
            shortTitle: "Pasos de hoy", systemImageName: "figure.walk"
        )
        AppShortcut(
            intent: SleepIntent(),
            phrases: ["Cuánto dormí en \(.applicationName)", "Mi sueño de anoche en \(.applicationName)"],
            shortTitle: "Sueño de anoche", systemImageName: "bed.double.fill"
        )
    }
}

/// With Get Clipboard before it, this puts the iPhone's clipboard on the watch.
struct SendTextToWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Enviar texto al reloj"
    static let description = IntentDescription("Copia texto al portapapeles de tu Galaxy Watch, listo para pegar.")
    static var parameterSummary: some ParameterSummary { Summary("Enviar \(\.$text) al reloj") }

    @Parameter(title: "Texto") var text: String

    @MainActor
    func perform() async throws -> some IntentResult {
        await Sharing.waitForWatch()
        try Sharing.send(text: text)
        return .result()
    }
}

/// Photos land in the watch's Gallery; other files in its Downloads.
struct SendFileToWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "Enviar archivo al reloj"
    static let description = IntentDescription("Envía una foto o archivo a tu Galaxy Watch por Bluetooth. Las fotos se reducen primero.")
    static var parameterSummary: some ParameterSummary { Summary("Enviar \(\.$file) al reloj") }

    @Parameter(title: "Archivo") var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        await Sharing.waitForWatch()
        try Sharing.send(file: file.data, name: file.filename, type: file.type)
        return .result()
    }
}
