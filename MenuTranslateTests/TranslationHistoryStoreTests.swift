import XCTest
@testable import MenuTranslate

@MainActor
final class TranslationHistoryStoreTests: XCTestCase {
    func testHistoryPersistsNewestFirstAcrossLaunches() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TranslationHistoryStore(defaults: defaults)
        store.record(
            sourceText: "first",
            translatedText: "第一",
            target: .simplifiedChinese,
            createdAt: Date(timeIntervalSince1970: 10)
        )
        store.record(
            sourceText: "second",
            translatedText: "第二",
            target: .simplifiedChinese,
            createdAt: Date(timeIntervalSince1970: 20)
        )

        let restored = TranslationHistoryStore(defaults: defaults)

        XCTAssertEqual(restored.entries.map(\.sourceText), ["second", "first"])
        XCTAssertEqual(restored.entries.map(\.translatedText), ["第二", "第一"])
        XCTAssertEqual(
            restored.entries.first?.targetLanguageID,
            TargetLanguage.simplifiedChinese.id
        )
    }

    func testHistoryKeepsOnlyTheMostRecentEntries() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TranslationHistoryStore(defaults: defaults)
        for index in 0...TranslationHistoryStore.maximumEntries {
            store.record(
                sourceText: "source-\(index)",
                translatedText: "译文-\(index)",
                target: .simplifiedChinese,
                createdAt: Date(timeIntervalSince1970: TimeInterval(index))
            )
        }

        XCTAssertEqual(
            store.entries.count,
            TranslationHistoryStore.maximumEntries
        )
        XCTAssertEqual(
            store.entries.first?.sourceText,
            "source-\(TranslationHistoryStore.maximumEntries)"
        )
        XCTAssertEqual(store.entries.last?.sourceText, "source-1")
    }

    func testClearRemovesPersistedHistory() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TranslationHistoryStore(defaults: defaults)
        store.record(
            sourceText: "hello",
            translatedText: "你好",
            target: .simplifiedChinese
        )

        store.clear()

        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertTrue(
            TranslationHistoryStore(defaults: defaults).entries.isEmpty
        )
    }

    func testCorruptHistoryFallsBackToEmptyHistory() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not-json".utf8), forKey: "translation.history")

        let store = TranslationHistoryStore(defaults: defaults)

        XCTAssertTrue(store.entries.isEmpty)
    }

    func testInvalidEntryDoesNotDiscardValidHistory() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let validEntry = TranslationHistoryEntry(
            id: UUID(),
            sourceText: "hello",
            translatedText: "你好",
            targetLanguageID: TargetLanguage.simplifiedChinese.id,
            createdAt: Date()
        )
        let validObject = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(validEntry)
        )
        let data = try JSONSerialization.data(
            withJSONObject: [validObject, ["invalid": true]]
        )
        defaults.set(data, forKey: "translation.history")

        let store = TranslationHistoryStore(defaults: defaults)

        XCTAssertEqual(store.entries, [validEntry])
    }

    func testBlankAndOversizedEntriesAreNotStored() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TranslationHistoryStore(defaults: defaults)
        store.record(
            sourceText: "   ",
            translatedText: "译文",
            target: .simplifiedChinese
        )
        store.record(
            sourceText: String(
                repeating: "a",
                count: TranslationHistoryStore.maximumEntryTextLength + 1
            ),
            translatedText: "译文",
            target: .simplifiedChinese
        )
        store.record(
            sourceText: "hello",
            translatedText: "\n",
            target: .simplifiedChinese
        )

        XCTAssertTrue(store.entries.isEmpty)
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "MenuTranslateTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }
}
