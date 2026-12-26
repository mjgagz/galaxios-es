import AppIntents

/// What Siri, Shortcuts and controls can ask for. The app fills these in when it starts: iOS
/// starts it in the background for these actions, so the widget itself never runs them.
@MainActor
enum WatchActions {
    /// False when the watch isn't near.
    static var findWatch: ((Bool) async -> Bool)?
    static var setDoNotDisturb: ((Bool) -> Void)?
    /// on, dnd, dimDisplay for Focus-synced Night Mode.
    static var setFocus: ((Bool, Bool, Bool) -> Void)?
    /// A measurement kind and, for breathing, minutes. False when the watch isn't connected.
    static var measure: ((String, Int) -> Bool)?
    /// Hour, minute, label. False when the watch isn't connected.
    static var setAlarm: ((Int, Int, String) -> Bool)?
}

struct WatchNotNear: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "Tu reloj no está conectado ahora." }
}

/// A LiveActivityIntent, since those always run in the app, where the Bluetooth link is.
struct FindWatchIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Buscar mi reloj"
    static let description = IntentDescription("Reproduce un sonido en tu Galaxy Watch.")

    @MainActor
    func perform() async throws -> some IntentResult {
        guard await WatchActions.findWatch?(true) == true else { throw WatchNotNear() }
        return .result()
    }
}
