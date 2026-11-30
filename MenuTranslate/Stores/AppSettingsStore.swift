import Foundation

@MainActor
final class AppSettingsStore: ObservableObject {
    private enum Keys {
        static let address = "service.address"
        static let model = "service.model"
        static let origin = "service.origin"
        static let apiFormat = "service.apiFormat"
        static let targetLanguage = "general.targetLanguage"
        static let translationPreferences = "general.translationPreferences"
        static let firstLaunchCompleted = "general.firstLaunchCompleted"
    }

    @Published private(set) var configuration: ServiceConfiguration
    @Published var targetLanguage: TargetLanguage {
        didSet {
            guard targetLanguage.id != oldValue.id else {
                return
            }
            defaults.set(targetLanguage.id, forKey: Keys.targetLanguage)
        }
    }
    @Published private(set) var translationPreferences: [String: TranslationPreference]
    @Published private(set) var hasCompletedFirstLaunch: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        configuration = ServiceConfiguration(
            address: defaults.string(forKey: Keys.address) ?? "",
            model: defaults.string(forKey: Keys.model) ?? "",
            originKey: defaults.string(forKey: Keys.origin) ?? "",
            format: ServiceAPIFormat(
                rawValue: defaults.string(forKey: Keys.apiFormat) ?? ""
            ) ?? .openAIChat
        )
        targetLanguage = TargetLanguage.resolve(
            id: defaults.string(forKey: Keys.targetLanguage)
        )
        translationPreferences = Self.loadPreferences(from: defaults)
        hasCompletedFirstLaunch = defaults.bool(forKey: Keys.firstLaunchCompleted)
    }

    var hasUsableConfiguration: Bool {
        configuration.isUsable
    }

    func saveConfiguration(_ configuration: ServiceConfiguration) {
        self.configuration = configuration
        defaults.set(configuration.address, forKey: Keys.address)
        defaults.set(configuration.model, forKey: Keys.model)
        defaults.set(configuration.originKey, forKey: Keys.origin)
        defaults.set(configuration.format.rawValue, forKey: Keys.apiFormat)
    }

    func preference(for target: TargetLanguage) -> TranslationPreference {
        translationPreferences[target.id] ?? .default
    }

    func setPreference(
        _ preference: TranslationPreference,
        for target: TargetLanguage
    ) {
        let value = preference.normalized
        if value == .default {
            guard translationPreferences.removeValue(forKey: target.id) != nil else {
                return
            }
        } else {
            guard translationPreferences[target.id] != value else {
                return
            }
            translationPreferences[target.id] = value
        }
        persistPreferences()
    }

    func markFirstLaunchCompleted() {
        guard !hasCompletedFirstLaunch else {
            return
        }
        hasCompletedFirstLaunch = true
        defaults.set(true, forKey: Keys.firstLaunchCompleted)
    }

    private func persistPreferences() {
        guard !translationPreferences.isEmpty else {
            defaults.removeObject(forKey: Keys.translationPreferences)
            return
        }
        guard let data = try? JSONEncoder().encode(translationPreferences) else {
            return
        }
        defaults.set(data, forKey: Keys.translationPreferences)
    }

    private static func loadPreferences(
        from defaults: UserDefaults
    ) -> [String: TranslationPreference] {
        guard let data = defaults.data(forKey: Keys.translationPreferences),
              let decoded = try? JSONDecoder().decode(
                [String: TranslationPreference].self,
                from: data
              ) else {
            return [:]
        }

        let validIdentifiers = Set(TargetLanguage.all.map(\.id))
        var result: [String: TranslationPreference] = [:]
        for (identifier, preference) in decoded {
            guard validIdentifiers.contains(identifier) else {
                continue
            }
            let normalized = preference.normalized
            if normalized != .default {
                result[identifier] = normalized
            }
        }
        return result
    }
}

