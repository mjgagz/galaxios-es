import SwiftUI

struct RootView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @AppStorage(WelcomeView.seenKey) private var welcomeSeen = false
    @State private var showsWelcome = false

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Resumen", systemImage: "heart.text.square.fill") }
            WorkoutsView()
                .tabItem { Label("Entrenos", systemImage: "figure.run") }
            ControlsView()
                .tabItem { Label("Reloj", systemImage: "applewatch") }
        }
        .fullScreenCover(isPresented: $companion.showsCamera) {
            RemoteCameraView(camera: companion.camera) { companion.showsCamera = false }
        }
        .overlay(alignment: .top) { FindingBanner(finder: companion.finder) }
        .sheet(isPresented: $showsWelcome, onDismiss: { welcomeSeen = true }) {
            WelcomeView { showsWelcome = false }
        }
        .onAppear { showsWelcome = WelcomeView.isDue(seen: welcomeSeen, hasWatch: link.watch != nil) }
        .onChange(of: link.watch != nil, initial: true) { _, hasWatch in
            // Set up, so the note isn't needed again, not even if the watch is forgotten later
            if hasWatch { welcomeSeen = true }
        }
    }
}

/// On top of everything while the iPhone rings for the watch.
private struct FindingBanner: View {
    @ObservedObject var finder: PhoneFinder

    var body: some View {
        if finder.isRinging {
            HStack(spacing: 12) {
                Image(systemName: "iphone.radiowaves.left.and.right").font(.title2)
                Text("¿Encontraste tu iPhone?").font(.headline)
                Spacer()
                Button("Detener") { finder.stop() }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal)
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

/// What the iPhone does for the watch, and the other way round.
struct ControlsView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @State private var alertsAllowed = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        companion.findWatch(!companion.isWatchRinging)
                    } label: {
                        IconLabel(
                            companion.isWatchRinging ? "Detener sonido" : "Buscar mi reloj",
                            symbol: "applewatch.radiowaves.left.and.right", color: .green
                        )
                    }
                    Toggle(isOn: doNotDisturb) {
                        IconLabel("No molestar en el reloj", symbol: "moon.fill", color: .indigo)
                    }
                    .disabled(!companion.canSetDoNotDisturb)
                    Toggle(isOn: Binding(get: { companion.watchNightMode }, set: { companion.setNightMode($0) })) {
                        IconLabel("Modo noche en el reloj", symbol: "bed.double.fill", color: .indigo)
                    }
                    Button { companion.showsCamera = true } label: {
                        IconLabel("Cámara para el reloj", symbol: "camera.fill", color: .gray)
                    }
                    // Only with Galaxios Health on the watch, which isn't in the public release
                    if companion.hasHealthApp || !companion.readings.history.isEmpty {
                        NavigationLink { MeasureView(readings: companion.readings) } label: {
                            IconLabel("Medir en el reloj", symbol: "heart.text.square.fill", color: .pink)
                        }
                    }
                    NavigationLink { WatchDisplayView() } label: {
                        IconLabel("Pantalla y sonido", symbol: "sun.max.fill", color: .blue)
                    }
                    NavigationLink { WatchAlarmsView() } label: {
                        IconLabel("Alarmas en el reloj", symbol: "alarm.fill", color: .orange)
                    }
                    NavigationLink { WatchAppsView(apps: companion.watchApps) } label: {
                        IconLabel("Apps en el reloj", symbol: "square.grid.2x2.fill", color: .gray)
                    }
                    NavigationLink { MusicToWatchView(music: companion.music) } label: {
                        IconLabel("Música al reloj", symbol: "music.note", color: .red)
                    }
                } footer: { Text(controlsNote) }
                .disabled(!link.canTalk)

                Section {
                    NavigationLink { WatchPlaceView(place: link.place) } label: {
                        LabeledContent {
                            if link.place.isLeftBehind { Text("Olvidado").foregroundStyle(.orange) }
                        } label: {
                            IconLabel("Dónde lo dejaste", symbol: "mappin.and.ellipse", color: .orange)
                        }
                    }
                }

                Section {
                    WeatherRow(weather: companion.weather)
                    AgendaRow(agenda: companion.agenda)
                } header: {
                    Text("Mostrar en el reloj")
                } footer: {
                    Text("Clima envía tu ubicación aproximada a Open-Meteo.com. Calendario y Recordatorios solo van a tu reloj.")
                }

                Section {
                    NavigationLink { ShortcutsEditor(shortcuts: companion.shortcuts) } label: {
                        IconLabel("Atajos en el reloj", symbol: "bolt.fill", color: .purple)
                    }
                    NavigationLink { QuickRepliesEditor(replies: companion.quickReplies) } label: {
                        IconLabel("Respuestas rápidas", symbol: "text.bubble.fill", color: .green)
                    }
                } footer: {
                    Text("Ejecuta tus atajos y edita las respuestas rápidas de mensajes desde el reloj.")
                }

                FaithSection(faith: companion.faith)

                Section {
                    Stepper(value: $companion.stepGoal, in: 1000...50_000, step: 500) {
                        LabeledContent("Pasos diarios", value: companion.stepGoal.formatted())
                    }
                    Stepper(value: $companion.sleepGoalMinutes, in: 300...720, step: 30) {
                        let h = companion.sleepGoalMinutes / 60
                        let m = companion.sleepGoalMinutes % 60
                        LabeledContent("Sueño diario", value: m == 0 ? "\(h) h" : "\(h) h \(m) min")
                    }
                } header: {
                    Text("Metas")
                }

                Section {
                    Toggle(isOn: $companion.batteryAlerts) {
                        IconLabel("Batería del reloj", symbol: "battery.25percent", color: .green)
                    }
                    if companion.batteryAlerts {
                        Picker("Batería baja", selection: $companion.lowBatteryLevel) {
                            ForEach([10, 15, 20, 25, 30], id: \.self) { Text("\($0)%").tag($0) }
                        }
                        Picker("Aviso de carga", selection: $companion.chargeAlertLevel) {
                            ForEach([80, 85, 90, 95, 100], id: \.self) { Text("\($0)%").tag($0) }
                        }
                    }
                    Toggle(isOn: $companion.goalAlerts) {
                        IconLabel("Meta de pasos", symbol: "figure.walk", color: .pink)
                    }
                    Toggle(isOn: $companion.moveReminder) {
                        IconLabel("Aviso de sedentarismo", symbol: "figure.stand", color: .orange)
                    }
                    if companion.moveReminder {
                        Picker("Intervalo", selection: $companion.moveReminderMinutes) {
                            ForEach([30, 45, 50, 60, 90], id: \.self) { Text("\($0) min").tag($0) }
                        }
                    }
                    if !alertsAllowed {
                        Button("Permitir notificaciones") {
                            Task {
                                if await !Alerts.ask(), let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    await UIApplication.shared.open(url)
                                }
                                alertsAllowed = await Alerts.areAllowed()
                            }
                        }
                    }
                } header: {
                    Text("Alertas")
                } footer: {
                    Text(alertsAllowed
                        ? "Avisos de batería baja o límite de carga, meta de pasos y sedentarismo (9:00–22:00)."
                        : "Las notificaciones de Galaxios están desactivadas. Buscar iPhone y la cámara también las necesitan.")
                }

                Section {
                    Stepper(value: $companion.maxHeartRate, in: 140...220) {
                        LabeledContent("Frecuencia máxima", value: "\(companion.maxHeartRate) BPM")
                    }
                } header: {
                    Text("Zonas cardíacas")
                } footer: {
                    Text("Una estimación común es 220 menos tu edad.")
                }

                Section {
                    NavigationLink { WatchDetailsView() } label: {
                        IconLabel("Acerca de \(link.watch?.name ?? "tu reloj")", symbol: "info", color: .blue)
                    }
                    ExportRow()
                } footer: {
                    Text("Entrenamientos en archivos GPX y los últimos 30 días de datos de salud en tabla.")
                }
            }
            .navigationTitle("Reloj")
            .task { alertsAllowed = await Alerts.areAllowed() }
        }
    }

    private var doNotDisturb: Binding<Bool> {
        Binding(get: { companion.watchDoNotDisturb ?? false }, set: { companion.setDoNotDisturb($0) })
    }

    private var controlsNote: String {
        if link.link != .connected { return "Tu reloj no está conectado en este momento." }
        if !link.canTalk { return "Actualiza Galaxios en tu reloj para usar esto." }
        if !companion.canSetDoNotDisturb {
            return "Para usar No molestar, permite el acceso de No molestar a Galaxios en el reloj."
        }
        return "Para silenciar o atenuar el reloj junto con tu iPhone, agrega el filtro Galaxy Watch a un Enfoque en Configuración (No molestar y/o Modo noche)."
    }
}

/// A row with a symbol on a colored square, as in Settings.
struct IconLabel: View {
    let title: String, symbol: String, color: Color

    init(_ title: String, symbol: String, color: Color) {
        (self.title, self.symbol, self.color) = (title, symbol, color)
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

private struct WeatherRow: View {
    @EnvironmentObject private var companion: Companion
    @ObservedObject var weather: WeatherService

    var body: some View {
        Toggle(isOn: Binding(get: { weather.isOn }, set: { companion.setWeather($0) })) {
            IconLabel("Clima", symbol: "cloud.sun.fill", color: .blue)
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private var note: String? {
        switch weather.problem {
        case .notAllowed: "Permite la ubicación para Galaxios en Configuración."
        case .noLocation: "Tu ubicación aún no se conoce."
        case .noConnection: "No se pudo cargar el pronóstico."
        case nil: nil
        }
    }
}

private struct AgendaRow: View {
    @EnvironmentObject private var companion: Companion
    @ObservedObject var agenda: AgendaService

    var body: some View {
        Toggle(isOn: Binding(get: { agenda.isOn }, set: { on in Task { await companion.setAgenda(on) } })) {
            IconLabel("Calendario y Recordatorios", symbol: "calendar", color: .red)
            if agenda.isDenied {
                Text("Permite calendarios para Galaxios en Configuración.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Off unless someone turns it on: not everyone wants it.
private struct FaithSection: View {
    @ObservedObject var faith: FaithService

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { faith.settings.verseOn }, set: { faith.setVerse($0) })) {
                IconLabel("Verso del día", symbol: "book.closed.fill", color: .teal)
            }
            Toggle(isOn: Binding(get: { faith.settings.prayersOn }, set: { faith.setPrayers($0) })) {
                IconLabel("Horarios de oración", symbol: "moon.stars.fill", color: .indigo)
                if faith.locationDenied {
                    Text("Permite la ubicación para Galaxios en Configuración.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if faith.settings.prayersOn {
                Picker("Método", selection: Binding(get: { faith.settings.method }, set: { faith.setMethod($0) })) {
                    ForEach(PrayerMethod.allCases) { Text($0.name).tag($0) }
                }
                Toggle("Asr tardío (Hanafi)", isOn: Binding(get: { faith.settings.laterAsr }, set: { faith.setLaterAsr($0) }))
                if let day = PrayerDay(on: .now, settings: faith.settings) {
                    ForEach(day.times, id: \.self) { time in
                        LabeledContent(time.name.title, value: time.date.formatted(date: .omitted, time: .shortened))
                    }
                } else {
                    Text("Buscando tu ubicación…").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Islámico")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        var text = "Desactivado a menos que lo enciendas. El verso (en árabe e inglés) aparece en el reloj y en el widget; proviene de AlQuran Cloud. "
        text += "Los horarios de oración se calculan en este iPhone para el widget"
        if !faith.settings.place.isEmpty { text += ", en \(faith.settings.place)" }
        return text + "."
    }
}

/// Which shortcuts the watch shows. iOS has no list of them for apps, so they're typed by name.
private struct ShortcutsEditor: View {
    @ObservedObject var shortcuts: ShortcutRunner
    @State private var name = ""

    var body: some View {
        List {
            Section {
                ForEach(shortcuts.names, id: \.self) { name in
                    Label(name, systemImage: "bolt.fill")
                }
                .onDelete { shortcuts.names.remove(atOffsets: $0) }
                .onMove { shortcuts.names.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Nombre del atajo", text: $name)
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button("Agregar", action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text("Escribe cada nombre exactamente como aparece en la app Atajos. Se ejecuta al instante si Galaxios está abierta; si no, el iPhone muestra una notificación para ejecutarlo.")
            }
        }
        .navigationTitle("Atajos en el reloj")
        .toolbar { EditButton() }
    }

    private func add() {
        shortcuts.add(name)
        name = ""
    }
}

private struct QuickRepliesEditor: View {
    @ObservedObject var replies: QuickReplies
    @State private var draft = ""

    var body: some View {
        List {
            Section {
                ForEach(Array(replies.items.enumerated()), id: \.offset) { _, phrase in
                    Text(phrase)
                }
                .onDelete { replies.items.remove(atOffsets: $0) }
                .onMove { replies.items.move(fromOffsets: $0, toOffset: $1) }
                if replies.items.count < QuickReplies.maxCount {
                    HStack {
                        TextField("Nueva respuesta", text: $draft)
                            .submitLabel(.done)
                            .onSubmit(add)
                        Button("Agregar", action: add)
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            } footer: {
                Text("Se sincronizan automáticamente con tu reloj para responder mensajes (máximo \(QuickReplies.maxCount)).")
            }
            Section {
                Button("Restablecer predeterminadas") { replies.reset() }
            }
        }
        .navigationTitle("Respuestas rápidas")
        .toolbar { EditButton() }
    }

    private func add() {
        replies.add(draft)
        draft = ""
    }
}
