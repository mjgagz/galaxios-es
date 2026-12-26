import Foundation

/// Quick reply phrases shown on watch notification replies, synced from the iPhone.
@MainActor
final class QuickReplies: ObservableObject {
    static let defaults = ["OK", "En camino", "No puedo hablar", "Te llamo luego", "¡Gracias!", "👍"]
    static let maxCount = 12
    static let maxLength = 80

    private let store: UserDefaults
    private let key: String

    @Published var items: [String] {
        didSet {
            store.set(items, forKey: key)
            onChange?()
        }
    }
    var onChange: (() -> Void)?

    init(store: UserDefaults = .standard, key: String = "watchQuickReplies") {
        self.store = store
        self.key = key
        let saved = store.stringArray(forKey: key)
        items = saved?.isEmpty == false ? saved! : Self.defaults
    }

    var message: Data { Message.json("replies", ["items": items]) }

    func add(_ text: String) {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLength))
        guard !clean.isEmpty, items.count < Self.maxCount, !items.contains(clean) else { return }
        items.append(clean)
    }

    func reset() {
        items = Self.defaults
    }
}
