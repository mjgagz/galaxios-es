import Foundation
import WidgetKit

/// A measurement from Galaxios Health, Samsung's sensors on the watch.
struct WatchReading: Identifiable, Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case heart, oxygen, skin, hrv, body, ecg, breathe, night, sweat
        var id: String { rawValue }

        /// Started on the watch or from here; the others come by themselves.
        var isMeasured: Bool { self != .night && self != .sweat }

        var title: String {
            switch self {
            case .heart: "Ritmo cardíaco"
            case .oxygen: "Oxígeno en sangre"
            case .skin: "Temp. de la piel"
            case .hrv: "Estrés y VFC"
            case .body: "Composición corporal"
            case .ecg: "ECG"
            case .breathe: "Respirar"
            case .night: "Nocturno"
            case .sweat: "Pérdida de sudor"
            }
        }

        var symbol: String {
            switch self {
            case .heart: "heart.fill"
            case .oxygen: "drop.fill"
            case .skin: "thermometer.medium"
            case .hrv: "waveform.path.ecg"
            case .body: "figure.arms.open"
            case .ecg: "bolt.heart.fill"
            case .breathe: "wind"
            case .night: "bed.double.fill"
            case .sweat: "drop.triangle.fill"
            }
        }

        /// What to do on the watch while it measures.
        var how: String {
            switch self {
            case .heart: "Mantente quieto hasta que detecte tu pulso, unos 20 segundos."
            case .oxygen: "Apoya el brazo en una mesa y mantente quieto 30 segundos."
            case .skin: "Ajusta bien el reloj unos segundos."
            case .hrv: "Siéntate quieto y respira normal. Mide durante un minuto al detectar el pulso."
            case .body: "Toca los dos botones con los dedos medio y anular, brazos lejos del cuerpo."
            case .ecg: "Apoya el brazo en una mesa y pon un dedo de la otra mano en el botón superior por 30 segundos."
            case .breathe: "Inhala mientras crece el círculo y exhala cuando se encoge."
            case .night: "Se mide mientras duermes."
            case .sweat: "Estimado durante carreras registradas en el reloj."
            }
        }
    }

    let id: String
    let kind: Kind
    let date: Date
    let values: [String: Double]
    /// Overnight: [time, SDNN, heart rate] every five minutes the body was still.
    var windows: [[Double]]?
    /// Overnight: [time, °C] every five minutes.
    var temps: [[Double]]?
    /// ECG: the PDF's name in Documents/ECG.
    var pdf: String?
    /// ECG: the trace as it came, microvolts as 16-bit numbers. Not kept: the PDF has it.
    var trace: Data?

    private enum CodingKeys: String, CodingKey { case id, kind, date, values, windows, temps, pdf }

    init?(_ json: [String: Any]) {
        guard let id = json["id"] as? String, let kind = (json["kind"] as? String).flatMap(Kind.init),
              let at = json["at"] as? Double else { return nil }
        self.id = id
        self.kind = kind
        date = Date(timeIntervalSince1970: at)
        var values: [String: Double] = [:]
        for (key, value) in json where !["t", "id", "kind", "at"].contains(key) {
            if let number = value as? NSNumber { values[key] = number.doubleValue }
        }
        self.values = values
        func rows(_ key: String) -> [[Double]]? {
            (json[key] as? [Any])?.compactMap { row in (row as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue } }
        }
        windows = rows("windows")
        temps = rows("temps")
        trace = (json["trace"] as? String).flatMap { Data(base64Encoded: $0) }
    }

    func value(_ key: String) -> Double? { values[key] }

    /// On-watch single-lead ECG rhythm screening category matching Galaxios Health's `EcgRhythm`.
    enum EcgRhythm: Int, Equatable {
        case inconclusive = 0
        case sinus = 1
        case lowHr = 2
        case highHr = 3
        case irregular = 4
        case borderline = 5

        var label: String {
            switch self {
            case .sinus: "Ritmo regular (tendencia sinusal)"
            case .lowHr: "Frecuencia cardíaca baja (<50 lpm)"
            case .highHr: "Frecuencia cardíaca alta (>100 lpm)"
            case .irregular: "Ritmo irregular (posible FA)"
            case .borderline: "Mayormente regular (variación menor)"
            case .inconclusive: "No concluyente (señal con ruido)"
            }
        }
    }

    var ecgRhythm: EcgRhythm? {
        guard kind == .ecg, let code = value("rhythm") else { return nil }
        return EcgRhythm(rawValue: Int(code.rounded()))
    }

    var ecgScreeningSummary: String? {
        guard let rhythm = ecgRhythm else { return nil }
        if let reg = value("regularity"), rhythm != .inconclusive {
            return "\(rhythm.label) · Regularidad \(Int(reg.rounded()))%"
        }
        return rhythm.label
    }

    /// Galaxios's own estimate, from how much the heartbeat varies at rest. Samsung's stress
    /// score stays inside Samsung Health.
    var stress: String? {
        guard let rmssd = value("rmssd") else { return nil }
        return rmssd >= 40 ? "Bajo" : rmssd >= 20 ? "Medio" : "Alto"
    }

    /// For charts: the number the headline shows.
    var number: Double? {
        switch kind {
        case .heart, .ecg: value("hr")
        case .oxygen: value("spo2")
        case .skin: value("temp")
        case .hrv, .night: value("sdnn") ?? value("temp")
        case .body: value("fat")
        case .breathe: value("minutes")
        case .sweat: value("ml")
        }
    }

    var unit: String {
        switch kind {
        case .heart, .ecg: "bpm"
        case .oxygen, .body: "%"
        case .skin: "°C"
        case .hrv, .night: value("sdnn") != nil ? "ms" : "°C"
        case .breathe: "min"
        case .sweat: "ml"
        }
    }

    var headline: String {
        switch kind {
        case .heart: "\(Int(value("hr") ?? 0)) bpm"
        case .oxygen: "\(Int(value("spo2") ?? 0))%"
        case .skin: Self.celsius(value("temp") ?? 0)
        case .hrv: "Estrés \(stress?.lowercased() ?? "–")"
        case .body: (value("fat") ?? 0).formatted(.number.precision(.fractionLength(1))) + "% grasa corp."
        case .ecg: value("hr").map { "\(Int($0)) bpm" } ?? "Registrado"
        case .breathe: "\(Int(value("minutes") ?? 1)) min"
        case .night: value("sdnn").map { "VFC \(Int($0)) ms" } ?? value("temp").map(Self.celsius) ?? "–"
        case .sweat: "\(Int(value("ml") ?? 0)) ml"
        }
    }

    var detail: String? {
        switch kind {
        case .oxygen: value("hr").map { "\(Int($0)) bpm" }
        case .hrv: value("sdnn").map { "VFC \(Int($0)) ms" + (value("hr").map { ", \(Int($0)) bpm" } ?? "") }
        case .body:
            [value("muscle").map { "músculo " + Self.kilos($0) }, value("water").map { "agua \(Int($0)) l" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .ecg: ecgScreeningSummary ?? "30 segundos, una derivación"
        case .breathe:
            [value("hr").map { "\(Int($0)) bpm" }, stress.map { "estrés \($0.lowercased()) después" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .night:
            [value("hr").map { "mín. \(Int($0)) bpm" }, value("sdnn") != nil ? value("temp").map { "muñeca " + Self.celsius($0) } : nil,
             value("hours").map { $0.formatted(.number.precision(.fractionLength(1))) + " h" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .sweat: "durante tu carrera"
        default: nil
        }
    }

    static func celsius(_ value: Double) -> String {
        Measurement(value: value, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .person, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    private static func kilos(_ value: Double) -> String {
        Measurement(value: value, unit: UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .personWeight, numberFormatStyle: .number.precision(.fractionLength(1))))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Overnight tracking on the watch, as Galaxios Health has it. Minutes since midnight.
struct NightSettings: Equatable {
    var on: Bool
    var start: Int
    var end: Int

    init?(_ json: [String: Any]?) {
        guard let json, let on = json["on"] as? Bool else { return nil }
        self.on = on
        start = json["start"] as? Int ?? 23 * 60
        end = json["end"] as? Int ?? 7 * 60
    }

    var json: [String: Any] { ["on": on, "start": start, "end": end] }
}

/// Every reading, newest first, kept on the iPhone.
@MainActor
final class WatchReadings: ObservableObject {
    @Published private(set) var history: [WatchReading] = []
    /// Asked for on the iPhone, until the watch takes it up.
    @Published var asked: WatchReading.Kind?
    /// Why the watch couldn't, when it couldn't.
    @Published var problem: String?

    private static let key = "watchReadings"
    private static let kept = 600

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([WatchReading].self, from: data) {
            history = saved.sorted { $0.date > $1.date }
        }
    }

    var latest: [WatchReading.Kind: WatchReading] {
        var latest: [WatchReading.Kind: WatchReading] = [:]
        for reading in history where latest[reading.kind] == nil { latest[reading.kind] = reading }
        return latest
    }

    func all(_ kind: WatchReading.Kind) -> [WatchReading] { history.filter { $0.kind == kind } }

    func add(_ reading: WatchReading) {
        var reading = reading
        reading.trace = nil
        history.removeAll { $0.id == reading.id }
        history.append(reading)
        history.sort { $0.date > $1.date }
        if history.count > Self.kept { history.removeLast(history.count - Self.kept) }
        if asked == reading.kind { asked = nil }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        ReadingsSnapshot(items: latest.values.sorted { $0.date > $1.date }.map {
            .init(kind: $0.kind.rawValue, title: $0.kind.title, headline: $0.headline, symbol: $0.kind.symbol, date: $0.date)
        }).save()
        WidgetCenter.shared.reloadTimelines(ofKind: ReadingsSnapshot.widgetKind)
    }

    func remove(_ reading: WatchReading) {
        history.removeAll { $0.id == reading.id }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        if let pdf = reading.pdf { try? FileManager.default.removeItem(at: EcgPDF.folder.appending(path: pdf)) }
    }
}
