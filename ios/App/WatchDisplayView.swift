import SwiftUI

/// The watch's display and sound settings, as the watch last sent them. A missing value is one
/// Galaxios may not change on this watch.
struct WatchDisplay: Equatable {
    var values: [String: Any] = [:]

    init(_ values: [String: Any] = [:]) { self.values = values }

    var isEmpty: Bool { values.isEmpty }
    func bool(_ key: String) -> Bool? { values[key] as? Bool }
    func int(_ key: String) -> Int? { (values[key] as? NSNumber)?.intValue }
    func string(_ key: String) -> String? { values[key] as? String }

    static func == (a: WatchDisplay, b: WatchDisplay) -> Bool {
        NSDictionary(dictionary: a.values).isEqual(to: b.values)
    }
}

/// Display and Sound on the watch, as Galaxy Wearable has them.
struct WatchDisplayView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @State private var brightness: Double?

    private var display: WatchDisplay { companion.watchDisplay }
    private static let timeouts = [15, 30, 60, 120, 300, 600]

    var body: some View {
        List {
            if display.int("bright") != nil {
                Section {
                    if let auto = display.bool("auto") {
                        Toggle("Brillo automático", isOn: bool("auto", auto))
                    }
                    if let level = display.int("bright") {
                        HStack {
                            Image(systemName: "sun.min").foregroundStyle(.secondary)
                            Slider(value: Binding(get: { brightness ?? Double(level) }, set: { brightness = $0 }),
                                   in: 1...255) { editing in
                                if !editing, let brightness {
                                    companion.setWatch("bright", Int(brightness))
                                    self.brightness = nil
                                }
                            }
                            Image(systemName: "sun.max").foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Brillo")
                    }
                } header: {
                    Text("Brillo")
                } footer: {
                    if display.bool("auto") == true { Text("Mover el deslizador apaga el brillo automático.") }
                }
            }

            Section {
                if let aod = display.bool("aod") {
                    Toggle("Pantalla siempre activa", isOn: bool("aod", aod))
                }
                if let raise = display.bool("raise") {
                    Toggle("Levantar muñeca para activar", isOn: bool("raise", raise))
                }
                if let tap = display.bool("tap") {
                    Toggle("Tocar pantalla para activar", isOn: bool("tap", tap))
                }
                if let timeout = display.int("timeout") {
                    Picker("Tiempo de espera", selection: Binding(
                        get: { Self.timeouts.contains(timeout) ? timeout : Self.timeouts.min { abs($0 - timeout) < abs($1 - timeout) }! },
                        set: { companion.setWatch("timeout", $0) }
                    )) {
                        ForEach(Self.timeouts, id: \.self) { Text(Self.label($0)).tag($0) }
                    }
                }
                if let touch = display.bool("touch") {
                    Toggle("Sensibilidad táctil", isOn: bool("touch", touch))
                }
                if let noIcon = display.bool("noIcon") {
                    Toggle("Ocultar ícono \u{201C}Sin teléfono\u{201D}", isOn: bool("noIcon", noIcon))
                }
            } header: {
                Text("Pantalla")
            } footer: {
                if display.bool("aod") == nil, display.int("bright") != nil || display.string("ring") != nil {
                    Text("Para cambiar Pantalla siempre activa y activación desde aquí, se requiere permiso WRITE_SECURE_SETTINGS en el reloj.")
                } else {
                    Text("Sensibilidad táctil permite usar la pantalla con guantes. El ícono \u{201C}Sin teléfono\u{201D} es de Samsung cuando no hay Android conectado.")
                }
            }

            if let ring = display.string("ring") {
                Section("Sonido") {
                    Picker("Modo de sonido", selection: Binding(get: { ring }, set: { companion.setWatch("ring", $0) })) {
                        Text("Sonido").tag("sound")
                        Text("Vibrar").tag("vibrate")
                        Text("Silencio").tag("mute")
                    }
                    .pickerStyle(.segmented)
                }
            }

            if display.isEmpty {
                ContentUnavailableView(
                    "Reloj desconectado", systemImage: "applewatch.slash",
                    description: Text("Los ajustes del reloj aparecerán aquí cuando se conecte.")
                )
            }
        }
        .disabled(!link.canTalk)
        .navigationTitle("Pantalla y sonido")
    }

    private func bool(_ key: String, _ value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { companion.setWatch(key, $0) })
    }

    private static func label(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds) segundos" : seconds == 60 ? "1 minuto" : "\(seconds / 60) minutos"
    }
}
