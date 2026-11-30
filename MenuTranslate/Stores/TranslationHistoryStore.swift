import Foundation

@MainActor
final class TranslationHistoryStore: ObservableObject {
    static let maximumEntries = 50
    static let maximumEntryTextLength = 20_000

    @Published private(set) var entries: [TranslationHistoryEntry]

    private static let storageKey = "translation.history"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = Self.loadEntries(from: defaults)
    }

    func record(
        sourceText: String,
        translatedText: String,
        target: TargetLanguage,
        createdAt: Date = Date()
    ) {
        guard Self.isStorable(sourceText),
              Self.isStorable(translatedText) else {
            return
        }

        let entry = TranslationHistoryEntry(
            id: UUID(),
            sourceText: sourceText,
            translatedText: translatedText,
            targetLanguageID: target.id,
            createdAt: createdAt
        )
        entries.insert(entry, at: 0)

        if entries.count > Self.maximumEntries {
            entries.removeLast(entries.count - Self.maximumEntries)
        }
        persist()
    }

    func clear() {
        guard !entries.isEmpty else {
            return
        }
        entries.removeAll()
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else {
            return
        }
        defaults.set(data, forKey: Self.storageKey)
    }

    private static func loadEntries(
        from defaults: UserDefaults
    ) -> [TranslationHistoryEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(
                [LossyHistoryEntry].self,
                from: data
              ) else {
            return []
        }

        let validLanguageIDs = Set(TargetLanguage.all.map(\.id))
        var seenIdentifiers = Set<UUID>()
        return decoded
            .compactMap(\.entry)
            .filter { entry in
                guard validLanguageIDs.contains(entry.targetLanguageID),
                      isStorable(entry.sourceText),
                      isStorable(entry.translatedText),
                      seenIdentifiers.insert(entry.id).inserted else {
                    return false
                }
                return true
            }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(maximumEntries)
            .map(\.self)
    }

    private static func isStorable(_ text: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return text.count <= maximumEntryTextLength
    }

    private struct LossyHistoryEntry: Decodable {
        let entry: TranslationHistoryEntry?

        init(from decoder: Decoder) throws {
            entry = try? TranslationHistoryEntry(from: decoder)
        }
    }
}
