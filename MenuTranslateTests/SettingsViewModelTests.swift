import XCTest
@testable import MenuTranslate

@MainActor
final class SettingsViewModelTests: XCTestCase {
    func testSaveNormalizesConfigurationAndStoresNewKey() throws {
        let environment = try makeEnvironment()

        environment.viewModel.endpointDraft =
            "https://api.example.com/v1/"
        environment.viewModel.modelDraft = " model-a "
        environment.viewModel.apiKeyDraft = "unit" + "-token"

        XCTAssertTrue(environment.viewModel.hasUnsavedChanges)
        environment.viewModel.save()

        XCTAssertNil(environment.viewModel.errorMessage)
        XCTAssertEqual(
            environment.settings.configuration.address,
            "https://api.example.com/v1"
        )
        XCTAssertEqual(environment.settings.configuration.model, "model-a")
        XCTAssertEqual(environment.secretStore.value, "unit" + "-token")
        XCTAssertTrue(environment.viewModel.hasStoredKey)
        XCTAssertFalse(environment.viewModel.hasUnsavedChanges)
        XCTAssertTrue(environment.viewModel.apiKeyDraft.isEmpty)
    }

    func testOriginChangeWithoutKeyDecisionKeepsOldConfiguration() throws {
        let environment = try makeEnvironment(
            existingKey: "old" + "-token",
            savedAddress: "https://api.example.com/v1"
        )
        let oldConfiguration = environment.settings.configuration

        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"
        environment.viewModel.save()

        XCTAssertNotNil(environment.viewModel.errorMessage)
        XCTAssertEqual(environment.settings.configuration, oldConfiguration)
        XCTAssertEqual(environment.secretStore.value, "old" + "-token")
    }

    func testExplicitDeleteRemovesKeyOnSave() throws {
        let environment = try makeEnvironment(
            existingKey: "old" + "-token",
            savedAddress: "https://api.example.com/v1"
        )

        environment.viewModel.deleteKeyRequested = true
        environment.viewModel.save()

        XCTAssertNil(environment.viewModel.errorMessage)
        XCTAssertNil(environment.secretStore.value)
        XCTAssertFalse(environment.viewModel.hasStoredKey)
    }

    func testConnectionTestUsesSavedConfigAndReportsSuccess() async throws {
        let environment = try makeEnvironment(
            savedAddress: "https://api.example.com/v1"
        )

        environment.viewModel.testConnection()
        await waitUntil {
            environment.viewModel.connectionTestState == .success
        }

        XCTAssertEqual(
            environment.translationService.testedConfiguration,
            environment.settings.configuration
        )
        XCTAssertNil(environment.activity.activeKind)
    }

    func testUnsavedChangesDisableConnectionTest() throws {
        let environment = try makeEnvironment(
            savedAddress: "https://api.example.com/v1"
        )
        environment.viewModel.modelDraft = "changed-model"

        XCTAssertTrue(environment.viewModel.hasUnsavedChanges)
        XCTAssertFalse(environment.viewModel.canTestConnection)
    }

    func testGLMPresetOnlyReplacesEndpoint() throws {
        let environment = try makeEnvironment()
        environment.viewModel.modelDraft = "custom-model"

        environment.viewModel.applyEndpointPreset(.glm)

        XCTAssertEqual(
            environment.viewModel.endpointDraft,
            "https://open.bigmodel.cn/api/paas/v4"
        )
        XCTAssertEqual(
            try EndpointResolver.resolve(environment.viewModel.endpointDraft)
                .translationURL(model: "model").absoluteString,
            "https://open.bigmodel.cn/api/paas/v4/chat/completions"
        )
        XCTAssertEqual(environment.viewModel.modelDraft, "custom-model")
        XCTAssertEqual(environment.viewModel.formatDraft, .openAIChat)
        XCTAssertTrue(environment.viewModel.isUsingEndpointPreset(.glm))
        XCTAssertTrue(environment.viewModel.hasUnsavedChanges)
    }

    func testAnthropicPresetSelectsMessagesFormat() throws {
        let environment = try makeEnvironment()

        environment.viewModel.applyEndpointPreset(.anthropic)

        XCTAssertEqual(
            environment.viewModel.endpointDraft,
            "https://api.anthropic.com/v1"
        )
        XCTAssertEqual(
            environment.viewModel.formatDraft,
            .anthropicMessages
        )
        XCTAssertTrue(
            environment.viewModel.isUsingEndpointPreset(.anthropic)
        )
    }

    func testPresetOrderMatchesSupplierOrder() {
        XCTAssertEqual(
            ServiceEndpointPreset.allCases.map(\.displayName),
            ["DeepSeek", "GLM", "OpenAI", "Anthropic", "Gemini"]
        )
    }

    func testSelectingCustomEndpointClearsPreset() throws {
        let environment = try makeEnvironment()
        environment.viewModel.applyEndpointPreset(.deepSeek)

        XCTAssertFalse(environment.viewModel.isUsingCustomEndpoint)
        environment.viewModel.selectCustomEndpoint()

        XCTAssertTrue(environment.viewModel.endpointDraft.isEmpty)
        XCTAssertFalse(environment.viewModel.isUsingCustomEndpoint)
    }

    func testSelectingCustomEndpointKeepsTypedAddress() throws {
        let environment = try makeEnvironment()
        environment.viewModel.endpointDraft =
            "https://gateway.example.com/v1"

        XCTAssertTrue(environment.viewModel.isUsingCustomEndpoint)
        environment.viewModel.selectCustomEndpoint()

        XCTAssertEqual(
            environment.viewModel.endpointDraft,
            "https://gateway.example.com/v1"
        )
        XCTAssertTrue(environment.viewModel.isUsingCustomEndpoint)
    }

    func testSavePersistsResponseFormat() throws {
        let environment = try makeEnvironment()
        environment.viewModel.endpointDraft =
            "https://api.anthropic.com/v1"
        environment.viewModel.formatDraft = .anthropicMessages
        environment.viewModel.modelDraft = "claude-sonnet-4-5"

        environment.viewModel.save()

        XCTAssertNil(environment.viewModel.errorMessage)
        XCTAssertEqual(
            environment.settings.configuration.format,
            .anthropicMessages
        )
        XCTAssertEqual(
            environment.settings.configuration.address,
            "https://api.anthropic.com/v1"
        )
        XCTAssertFalse(environment.viewModel.hasUnsavedChanges)
    }

    func testFormatChangeMarksUnsavedAndClearsModels() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["model-a"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        environment.viewModel.formatDraft = .openAIResponses

        XCTAssertTrue(environment.viewModel.hasUnsavedChanges)
        XCTAssertEqual(environment.viewModel.modelListState, .idle)
        XCTAssertTrue(environment.viewModel.availableModels.isEmpty)
    }

    func testFetchModelsUsesDraftFormat() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["gemini-2.5-flash"]
        )
        environment.viewModel.endpointDraft =
            "https://generativelanguage.googleapis.com/v1beta"
        environment.viewModel.formatDraft = .gemini

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertEqual(
            environment.translationService.listedModelsFormat,
            .gemini
        )
    }

    func testDeepSeekPresetUsesOfficialEndpoint() throws {
        let environment = try makeEnvironment()

        environment.viewModel.applyEndpointPreset(.deepSeek)

        XCTAssertEqual(
            environment.viewModel.endpointDraft,
            "https://api.deepseek.com"
        )
        XCTAssertEqual(
            try EndpointResolver.resolve(environment.viewModel.endpointDraft)
                .translationURL(model: "model").absoluteString,
            "https://api.deepseek.com/chat/completions"
        )
        XCTAssertTrue(environment.viewModel.isUsingEndpointPreset(.deepSeek))
    }

    func testFetchModelsUsesDraftKeyWithoutSavingConfiguration() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["model-a", "model-b"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "draft" + "-token"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertEqual(
            environment.viewModel.availableModels,
            ["model-a", "model-b"]
        )
        XCTAssertEqual(
            environment.translationService.listedModelsAddress,
            "https://api.example.com/v1"
        )
        XCTAssertEqual(
            environment.translationService.listedModelsAPIKey,
            "draft" + "-token"
        )
        XCTAssertFalse(environment.settings.hasUsableConfiguration)
        XCTAssertNil(environment.secretStore.value)
    }

    func testFetchModelsUsesSavedKeyForUnchangedOrigin() async throws {
        let environment = try makeEnvironment(
            existingKey: "saved" + "-token",
            savedAddress: "https://api.example.com/v1"
        )
        environment.translationService.modelListResult = .success(
            ["model-a"]
        )

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertEqual(
            environment.translationService.listedModelsAPIKey,
            "saved" + "-token"
        )
    }

    func testFetchModelsDoesNotReuseStoredKeyAfterOriginChange() async throws {
        let environment = try makeEnvironment(
            existingKey: "saved" + "-token",
            savedAddress: "https://api.example.com/v1"
        )
        environment.translationService.modelListResult = .success(
            ["local-model"]
        )
        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertEqual(
            environment.translationService.listedModelsAddress,
            "https://other.example.com/v1"
        )
        XCTAssertNil(environment.translationService.listedModelsAPIKey)
    }

    func testChangingOriginClearsDraftAPIKeyAndRequiresReentry() throws {
        let environment = try makeEnvironment()
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "draft" + "-token"

        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        XCTAssertTrue(environment.viewModel.apiKeyDraft.isEmpty)
        XCTAssertEqual(
            environment.viewModel.keyStatusText,
            "API 地址已变化，请重新输入新地址的 API Key"
        )
    }

    func testReturningToSavedOriginClearsDraftKeyInvalidation() throws {
        let environment = try makeEnvironment(
            existingKey: "saved" + "-token",
            savedAddress: "https://api.example.com/v1"
        )
        environment.viewModel.apiKeyDraft = "draft" + "-token"
        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        XCTAssertEqual(
            environment.viewModel.keyStatusText,
            "API 地址已变化，请重新输入新地址的 API Key"
        )

        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"

        XCTAssertNil(
            environment.viewModel.apiKeyDraftInvalidationMessage
        )
        XCTAssertEqual(environment.viewModel.keyStatusText, "已保存密钥")
    }

    func testStoredKeyStatusExplainsOriginChange() throws {
        let environment = try makeEnvironment(
            existingKey: "saved" + "-token",
            savedAddress: "https://api.example.com/v1"
        )

        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        XCTAssertEqual(
            environment.viewModel.keyStatusText,
            "已保存密钥仅用于原地址"
        )
    }

    func testChangingPathWithinSameOriginKeepsDraftAPIKey() throws {
        let environment = try makeEnvironment()
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "draft" + "-token"

        environment.viewModel.endpointDraft =
            "https://api.example.com/v2"

        XCTAssertEqual(
            environment.viewModel.apiKeyDraft,
            "draft" + "-token"
        )
        XCTAssertNil(
            environment.viewModel.apiKeyDraftInvalidationMessage
        )
    }

    func testFetchModelsDoesNotSendDraftKeyToChangedOrigin() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["model-a"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "draft" + "-token"
        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertNil(environment.translationService.listedModelsAPIKey)
    }

    func testReenteredKeyAfterOriginChangeCanFetchAndSave() async throws {
        let environment = try makeEnvironment()
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "old" + "-token"
        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"
        environment.translationService.modelListResult = .success(
            ["model-b"]
        )
        environment.viewModel.apiKeyDraft = "new" + "-token"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }
        environment.viewModel.selectModel("model-b")
        environment.viewModel.save()

        XCTAssertEqual(
            environment.translationService.listedModelsAPIKey,
            "new" + "-token"
        )
        XCTAssertEqual(
            environment.settings.configuration.address,
            "https://other.example.com/v1"
        )
        XCTAssertEqual(environment.settings.configuration.model, "model-b")
        XCTAssertEqual(environment.secretStore.value, "new" + "-token")
    }

    func testDraftKeyClearsPreviousKeychainError() async throws {
        let environment = try makeEnvironment()
        environment.secretStore.loadError = SecretStoreError.read(-1)
        environment.viewModel.refresh()
        XCTAssertNotNil(environment.viewModel.keychainError)
        environment.translationService.modelListResult = .success(
            ["model-a"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"
        environment.viewModel.apiKeyDraft = "draft" + "-token"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }

        XCTAssertNil(environment.viewModel.keychainError)
    }

    func testCancellingModelListFetchIgnoresLateResponse() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListDelayNanoseconds =
            100_000_000
        environment.translationService.modelListResult = .success(
            ["late-model"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.activity.activeKind == .modelList
        }
        environment.viewModel.cancelModelListFetch()

        XCTAssertEqual(environment.viewModel.modelListState, .idle)
        XCTAssertNil(environment.activity.activeKind)
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(environment.viewModel.modelListState, .idle)
        XCTAssertTrue(environment.viewModel.availableModels.isEmpty)
    }

    func testSelectingFetchedModelUpdatesDraftAndRetainsList() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["model-a", "model-b"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }
        environment.viewModel.selectModel("model-b")

        XCTAssertEqual(environment.viewModel.modelDraft, "model-b")
        XCTAssertEqual(
            environment.viewModel.availableModels,
            ["model-a", "model-b"]
        )
    }

    func testChangingEndpointClearsFetchedModels() async throws {
        let environment = try makeEnvironment()
        environment.translationService.modelListResult = .success(
            ["model-a"]
        )
        environment.viewModel.endpointDraft =
            "https://api.example.com/v1"

        environment.viewModel.fetchModels()
        await waitUntil {
            environment.viewModel.modelListState == .loaded
        }
        environment.viewModel.endpointDraft =
            "https://other.example.com/v1"

        XCTAssertEqual(environment.viewModel.modelListState, .idle)
        XCTAssertTrue(environment.viewModel.availableModels.isEmpty)
    }

    private func makeEnvironment(
        existingKey: String? = nil,
        savedAddress: String? = nil
    ) throws -> Environment {
        let suite = "MenuTranslateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
        }

        let settings = AppSettingsStore(defaults: defaults)
        if let savedAddress {
            let resolved = try EndpointResolver.resolve(savedAddress)
            settings.saveConfiguration(
                ServiceConfiguration(
                    address: resolved.normalizedAddress,
                    model: "model-a",
                    originKey: resolved.originKey
                )
            )
        }

        let secretStore = MockSettingsSecretStore(value: existingKey)
        let translationService = MockSettingsTranslationService()
        let activity = ActivityCoordinator()
        let launchAtLogin = MockLaunchAtLoginService()
        let viewModel = SettingsViewModel(
            settings: settings,
            secretStore: secretStore,
            service: translationService,
            activity: activity,
            launchAtLogin: launchAtLogin
        )

        return Environment(
            settings: settings,
            secretStore: secretStore,
            translationService: translationService,
            activity: activity,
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
        let secretStore: MockSettingsSecretStore
        let translationService: MockSettingsTranslationService
        let activity: ActivityCoordinator
        let viewModel: SettingsViewModel
    }
}

final class MockSettingsSecretStore: SecretStoring {
    var value: String?
    var loadError: Error?

    init(value: String?) {
        self.value = value
    }

    func load() throws -> String? {
        if let loadError {
            throw loadError
        }
        return value
    }

    func save(_ secret: String) throws {
        value = secret
    }

    func delete() throws {
        value = nil
    }
}

final class MockSettingsTranslationService: TranslationServicing {
    private(set) var testedConfiguration: ServiceConfiguration?
    var modelListResult: Result<[String], Error> = .success([])
    var modelListDelayNanoseconds: UInt64 = 0
    private(set) var listedModelsAddress: String?
    private(set) var listedModelsFormat: ServiceAPIFormat?
    private(set) var listedModelsAPIKey: String?

    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String {
        "unused"
    }

    func testConnection(
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws {
        testedConfiguration = configuration
    }

    func listModels(
        address: String,
        format: ServiceAPIFormat,
        apiKey: String?
    ) async throws -> [String] {
        listedModelsAddress = address
        listedModelsFormat = format
        listedModelsAPIKey = apiKey
        if modelListDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: modelListDelayNanoseconds)
        }
        return try modelListResult.get()
    }
}

private final class MockLaunchAtLoginService: LaunchAtLoginManaging {
    var state: LaunchAtLoginState = .notRegistered

    func setEnabled(_ enabled: Bool) throws {
        state = enabled ? .enabled : .notRegistered
    }

    func openSystemSettings() {}
}

