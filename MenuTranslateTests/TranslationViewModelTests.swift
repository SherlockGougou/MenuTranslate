import XCTest
@testable import MenuTranslate

@MainActor
final class TranslationViewModelTests: XCTestCase {
    func testSuccessfulTranslationIsCopiedAutomatically() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        XCTAssertEqual(environment.viewModel.resultText, "你好")
        XCTAssertEqual(environment.pasteboard.copiedTexts, ["你好"])
        XCTAssertTrue(environment.viewModel.wasCopied)
        XCTAssertFalse(environment.viewModel.copyFailed)
        XCTAssertNil(environment.viewModel.errorMessage)
    }

    func testSuccessfulTranslationIsRecordedInHistory() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        XCTAssertEqual(environment.history.entries.count, 1)
        XCTAssertEqual(environment.history.entries.first?.sourceText, "hello")
        XCTAssertEqual(environment.history.entries.first?.translatedText, "你好")
        XCTAssertEqual(
            environment.history.entries.first?.targetLanguageID,
            TargetLanguage.simplifiedChinese.id
        )
    }

    func testSuccessfulTranslationIsRecordedWhenCopyFails() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好")),
            pasteboardResult: false
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        XCTAssertTrue(environment.viewModel.copyFailed)
        XCTAssertEqual(environment.history.entries.first?.translatedText, "你好")
    }

    func testRequestFailureDoesNotTouchClipboard() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .failure(TranslationError.offline))
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.errorMessage != nil }

        XCTAssertEqual(
            environment.viewModel.errorMessage,
            TranslationError.offline.localizedDescription
        )
        XCTAssertNil(environment.viewModel.resultText)
        XCTAssertTrue(environment.pasteboard.copiedTexts.isEmpty)
    }

    func testRequestFailureDoesNotRecordHistory() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .failure(TranslationError.offline))
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.errorMessage != nil }

        XCTAssertTrue(environment.history.entries.isEmpty)
    }

    func testCopyFailureKeepsResultAndShowsFailure() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好")),
            pasteboardResult: false
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        XCTAssertEqual(environment.viewModel.resultText, "你好")
        XCTAssertFalse(environment.viewModel.wasCopied)
        XCTAssertTrue(environment.viewModel.copyFailed)
    }

    func testEditingAfterSuccessClearsOutput() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        environment.viewModel.inputText = "hello again"

        XCTAssertNil(environment.viewModel.resultText)
        XCTAssertFalse(environment.viewModel.wasCopied)
        XCTAssertFalse(environment.viewModel.copyFailed)
    }

    func testChangingTargetClearsOutputButKeepsInput() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        environment.settings.targetLanguage =
            TargetLanguage.all.first { $0.id == "en" }!
        await waitUntil { environment.viewModel.resultText == nil }

        XCTAssertEqual(environment.viewModel.inputText, "hello")
    }

    func testRequestUsesCurrentPreference() async throws {
        let service = MockTranslationService(result: .success("你好"))
        let environment = try makeEnvironment(service: service)
        let preference = TranslationPreference(style: .formal)
        environment.settings.setPreference(
            preference,
            for: environment.settings.targetLanguage
        )

        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        XCTAssertEqual(service.requestedTarget, .simplifiedChinese)
        XCTAssertEqual(service.requestedPreference, preference)
    }

    func testChangingPreferenceClearsOutputButKeepsInput() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        environment.settings.setPreference(
            TranslationPreference(style: .concise),
            for: environment.settings.targetLanguage
        )
        await waitUntil { environment.viewModel.resultText == nil }

        XCTAssertEqual(environment.viewModel.inputText, "hello")
        XCTAssertFalse(environment.viewModel.wasCopied)
    }

    func testChangingAnotherTargetPreferenceKeepsCurrentOutput() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.resultText != nil }

        let english = TargetLanguage.all.first { $0.id == "en" }!
        environment.settings.setPreference(
            TranslationPreference(style: .formal),
            for: english
        )
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(environment.viewModel.resultText, "你好")
        XCTAssertEqual(environment.viewModel.inputText, "hello")
    }

    func testInFlightRequestKeepsSubmittedPreferenceSnapshot() async throws {
        let service = DelayedTranslationService()
        let environment = try makeEnvironment(service: service)
        let initialPreference = TranslationPreference(style: .formal)
        environment.settings.setPreference(
            initialPreference,
            for: environment.settings.targetLanguage
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()

        await waitUntil {
            environment.activity.activeKind == .translation
        }
        environment.settings.setPreference(
            TranslationPreference(style: .concise),
            for: environment.settings.targetLanguage
        )
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(service.requestedPreference, initialPreference)
        environment.viewModel.cancelCurrentTranslation()
    }

    func testPanelCloseClearsSuccessfulCopiedState() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.wasCopied }

        environment.viewModel.panelWillClose()

        XCTAssertTrue(environment.viewModel.inputText.isEmpty)
        XCTAssertNil(environment.viewModel.resultText)
        XCTAssertFalse(environment.viewModel.wasCopied)
        XCTAssertEqual(environment.history.entries.count, 1)
    }

    func testHistoryEntryCanBeCopiedFromPanel() throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.history.record(
            sourceText: "hello",
            translatedText: "你好",
            target: .simplifiedChinese
        )
        let entry = try XCTUnwrap(environment.history.entries.first)

        environment.viewModel.copyHistoryEntry(entry)

        XCTAssertEqual(environment.pasteboard.copiedTexts, ["你好"])
        XCTAssertEqual(
            environment.viewModel.copiedHistoryEntryID,
            entry.id
        )
        XCTAssertNil(environment.viewModel.historyCopyFailedEntryID)
    }

    func testCopyingHistoryDoesNotChangeCurrentTranslation() async throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()
        await waitUntil { environment.viewModel.wasCopied }
        let entry = try XCTUnwrap(environment.history.entries.first)

        let copied = environment.viewModel.copyHistoryEntry(entry)

        XCTAssertTrue(copied)
        XCTAssertEqual(environment.viewModel.inputText, "hello")
        XCTAssertEqual(environment.viewModel.resultText, "你好")
        XCTAssertTrue(environment.viewModel.wasCopied)
        XCTAssertEqual(environment.viewModel.copiedHistoryEntryID, entry.id)
    }

    func testHistoryCopyFailureShowsFailureState() throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好")),
            pasteboardResult: false
        )
        environment.history.record(
            sourceText: "hello",
            translatedText: "你好",
            target: .simplifiedChinese
        )
        let entry = try XCTUnwrap(environment.history.entries.first)

        environment.viewModel.copyHistoryEntry(entry)

        XCTAssertNil(environment.viewModel.copiedHistoryEntryID)
        XCTAssertEqual(
            environment.viewModel.historyCopyFailedEntryID,
            entry.id
        )
    }

    func testClearingHistoryRemovesEntries() throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好"))
        )
        environment.history.record(
            sourceText: "hello",
            translatedText: "你好",
            target: .simplifiedChinese
        )

        environment.viewModel.clearHistory()

        XCTAssertTrue(environment.history.entries.isEmpty)
        XCTAssertNil(environment.viewModel.copiedHistoryEntryID)
        XCTAssertNil(environment.viewModel.historyCopyFailedEntryID)
    }

    func testMissingConfigurationBlocksRequest() throws {
        let environment = try makeEnvironment(
            service: MockTranslationService(result: .success("你好")),
            configure: false
        )
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()

        XCTAssertEqual(
            environment.viewModel.errorMessage,
            TranslationError.missingConfiguration.localizedDescription
        )
        XCTAssertTrue(environment.pasteboard.copiedTexts.isEmpty)
    }

    func testCancellationDoesNotCopyLateResponse() async throws {
        let service = DelayedTranslationService()
        let environment = try makeEnvironment(service: service)
        environment.viewModel.inputText = "hello"
        environment.viewModel.submit()

        await waitUntil {
            environment.activity.activeKind == .translation
        }
        environment.viewModel.cancelCurrentTranslation()
        await waitUntil {
            !environment.viewModel.isTranslating
        }
        try await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertNil(environment.viewModel.resultText)
        XCTAssertTrue(environment.pasteboard.copiedTexts.isEmpty)
        XCTAssertNil(environment.viewModel.errorMessage)
        XCTAssertTrue(environment.history.entries.isEmpty)
    }

    private func makeEnvironment(
        service: TranslationServicing,
        pasteboardResult: Bool = true,
        configure: Bool = true
    ) throws -> Environment {
        let suite = "MenuTranslateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
        }

        let settings = AppSettingsStore(defaults: defaults)
        if configure {
            let resolved = try EndpointResolver.resolve(
                "https://api.example.com/v1"
            )
            settings.saveConfiguration(
                ServiceConfiguration(
                    address: resolved.normalizedAddress,
                    model: "test-model",
                    originKey: resolved.originKey
                )
            )
        }

        let activity = ActivityCoordinator()
        let pasteboard = MockPasteboardWriter(result: pasteboardResult)
        let history = TranslationHistoryStore(defaults: defaults)
        let viewModel = TranslationViewModel(
            settings: settings,
            secretStore: MockSecretStore(secret: nil),
            service: service,
            pasteboard: pasteboard,
            history: history,
            activity: activity
        )
        return Environment(
            settings: settings,
            activity: activity,
            pasteboard: pasteboard,
            history: history,
            viewModel: viewModel
        )
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "Timed out waiting for asynchronous state")
    }

    struct Environment {
        let settings: AppSettingsStore
        let activity: ActivityCoordinator
        let pasteboard: MockPasteboardWriter
        let history: TranslationHistoryStore
        let viewModel: TranslationViewModel
    }
}

private struct MockSecretStore: SecretStoring {
    var secret: String?

    func load() throws -> String? {
        secret
    }

    func save(_ secret: String) throws {}

    func delete() throws {}
}

private final class MockTranslationService: TranslationServicing {
    var result: Result<String, Error>
    private(set) var requestedTarget: TargetLanguage?
    private(set) var requestedPreference: TranslationPreference?

    init(result: Result<String, Error>) {
        self.result = result
    }

    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String {
        requestedTarget = target
        requestedPreference = preference
        return try result.get()
    }

    func testConnection(
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws {}

    func listModels(
        address: String,
        format: ServiceAPIFormat,
        apiKey: String?
    ) async throws -> [String] {
        []
    }
}

private final class DelayedTranslationService: TranslationServicing {
    private(set) var requestedTarget: TargetLanguage?
    private(set) var requestedPreference: TranslationPreference?

    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String {
        requestedTarget = target
        requestedPreference = preference
        try await Task.sleep(nanoseconds: 2_000_000_000)
        return "late response"
    }

    func testConnection(
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws {}

    func listModels(
        address: String,
        format: ServiceAPIFormat,
        apiKey: String?
    ) async throws -> [String] {
        []
    }
}

@MainActor
final class MockPasteboardWriter: PasteboardWriting {
    let result: Bool
    private(set) var copiedTexts: [String] = []

    init(result: Bool) {
        self.result = result
    }

    func copy(_ text: String) -> Bool {
        copiedTexts.append(text)
        return result
    }
}

