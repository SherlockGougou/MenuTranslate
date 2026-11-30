import XCTest
@testable import MenuTranslate

@MainActor
final class AppSettingsStoreTests: XCTestCase {
    func testDefaultsAndPersistence() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.targetLanguage, .simplifiedChinese)
        XCTAssertEqual(
            store.preference(for: .simplifiedChinese),
            .default
        )
        XCTAssertFalse(store.hasCompletedFirstLaunch)
        XCTAssertFalse(store.hasUsableConfiguration)

        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1",
            format: .openAIResponses
        )
        store.saveConfiguration(
            ServiceConfiguration(
                address: resolved.normalizedAddress,
                model: "model-a",
                originKey: resolved.originKey,
                format: .openAIResponses
            )
        )
        store.targetLanguage = TargetLanguage.all.first { $0.id == "en" }!
        store.markFirstLaunchCompleted()

        let restored = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(restored.configuration.model, "model-a")
        XCTAssertEqual(restored.configuration.address, "https://api.example.com/v1")
        XCTAssertEqual(restored.configuration.format, .openAIResponses)
        XCTAssertEqual(restored.targetLanguage.id, "en")
        XCTAssertTrue(restored.hasCompletedFirstLaunch)
        XCTAssertTrue(restored.hasUsableConfiguration)
    }

    func testPreferencesAreStoredPerTargetLanguage() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AppSettingsStore(defaults: defaults)
        let english = TargetLanguage.all.first { $0.id == "en" }!
        let japanese = TargetLanguage.all.first { $0.id == "ja" }!
        let englishPreference = TranslationPreference(style: .formal)
        let japanesePreference = TranslationPreference(
            style: .concise,
            customInstructions: "Use short UI labels."
        )

        store.setPreference(englishPreference, for: english)
        store.setPreference(japanesePreference, for: japanese)

        let restored = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(restored.preference(for: english), englishPreference)
        XCTAssertEqual(
            restored.preference(for: japanese),
            japanesePreference
        )
        XCTAssertEqual(
            restored.preference(for: .simplifiedChinese),
            .default
        )
    }

    func testCustomInstructionsAreLimitedAndSurviveRestart() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AppSettingsStore(defaults: defaults)
        let longInstructions = String(
            repeating: "a",
            count: TranslationPreference.maximumCustomInstructionsLength + 20
        )
        store.setPreference(
            TranslationPreference(
                style: .technical,
                customInstructions: longInstructions
            ),
            for: .simplifiedChinese
        )

        let restored = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(
            restored.preference(for: .simplifiedChinese)
                .customInstructions.count,
            TranslationPreference.maximumCustomInstructionsLength
        )
    }

    func testCorruptPreferencesFallBackToDefaults() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(
            Data("not-json".utf8),
            forKey: "general.translationPreferences"
        )

        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(
            store.preference(for: .simplifiedChinese),
            .default
        )
    }

    func testUnknownTargetFallsBackToSimplifiedChinese() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("unknown", forKey: "general.targetLanguage")

        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.targetLanguage, .simplifiedChinese)
    }

    func testUnknownResponseFormatFallsBackToOpenAIChat() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("future-format", forKey: "service.apiFormat")

        let store = AppSettingsStore(defaults: defaults)

        XCTAssertEqual(store.configuration.format, .openAIChat)
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "MenuTranslateTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }
}

