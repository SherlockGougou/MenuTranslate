import Foundation

@MainActor
final class SettingsViewModel: ObservableObject {
    private static let changedEndpointAPIKeyMessage =
        "API 地址已变化，请重新输入新地址的 API Key"

    enum ConnectionTestState: Equatable {
        case idle
        case testing
        case success
        case failure(String)
    }

    enum ModelListState: Equatable {
        case idle
        case loading
        case loaded
        case failure(String)
    }

    @Published var endpointDraft: String {
        didSet {
            guard !isApplyingDrafts, endpointDraft != oldValue else {
                return
            }
            invalidateDraftAPIKeyIfOriginChanged()
            modelListInputDidChange()
            formDidChange()
        }
    }
    @Published var formatDraft: ServiceAPIFormat {
        didSet {
            guard !isApplyingDrafts, formatDraft != oldValue else {
                return
            }
            modelListInputDidChange()
            formDidChange()
        }
    }
    @Published var modelDraft: String {
        didSet {
            guard !isApplyingDrafts, modelDraft != oldValue else {
                return
            }
            formDidChange()
        }
    }
    @Published var apiKeyDraft: String = "" {
        didSet {
            guard !isApplyingDrafts, apiKeyDraft != oldValue else {
                return
            }
            apiKeyDraftOriginKey = apiKeyOriginKey()
            apiKeyDraftInvalidationMessage = nil
            if !apiKeyDraft.isEmpty, deleteKeyRequested {
                deleteKeyRequested = false
            }
            modelListInputDidChange()
            formDidChange()
        }
    }
    @Published var deleteKeyRequested = false {
        didSet {
            guard !isApplyingDrafts, deleteKeyRequested != oldValue else {
                return
            }
            formDidChange()
        }
    }
    @Published var isAPIKeyVisible = false
    @Published private(set) var hasStoredKey = false
    @Published private(set) var keychainError: String?
    @Published private(set) var apiKeyDraftInvalidationMessage: String?
    @Published private(set) var connectionTestState: ConnectionTestState = .idle
    @Published private(set) var modelListState: ModelListState = .idle
    @Published private(set) var availableModels: [String] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var savedMessage: String?
    @Published private(set) var launchAtLoginState: LaunchAtLoginState
    @Published private(set) var isChangingLaunchAtLogin = false
    @Published private(set) var launchAtLoginError: String?

    let settings: AppSettingsStore
    let activity: ActivityCoordinator

    private let secretStore: SecretStoring
    private let service: TranslationServicing
    private let launchAtLogin: LaunchAtLoginManaging
    private var currentTask: Task<Void, Never>?
    private var activeToken: ActivityCoordinator.Token?
    private var isApplyingDrafts = false
    private var apiKeyDraftOriginKey: String?

    init(
        settings: AppSettingsStore,
        secretStore: SecretStoring,
        service: TranslationServicing,
        activity: ActivityCoordinator,
        launchAtLogin: LaunchAtLoginManaging
    ) {
        self.settings = settings
        self.secretStore = secretStore
        self.service = service
        self.activity = activity
        self.launchAtLogin = launchAtLogin
        self.endpointDraft = settings.configuration.address
        self.formatDraft = settings.configuration.format
        self.modelDraft = settings.configuration.model
        self.launchAtLoginState = launchAtLogin.state
        refreshStoredKeyState()
    }

    var hasUnsavedChanges: Bool {
        endpointDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            != settings.configuration.address
            || formatDraft != settings.configuration.format
            || modelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                != settings.configuration.model
            || !apiKeyDraft.isEmpty
            || deleteKeyRequested
    }

    var canSave: Bool {
        hasUnsavedChanges
    }

    var canTestConnection: Bool {
        !hasUnsavedChanges
            && settings.hasUsableConfiguration
            && activity.activeKind == nil
            && keychainError == nil
    }

    var canFetchModels: Bool {
        !endpointDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && activity.activeKind == nil
    }

    var isFetchingModels: Bool {
        modelListState == .loading
    }

    var keyStatusText: String {
        if let apiKeyDraftInvalidationMessage {
            return apiKeyDraftInvalidationMessage
        }
        if let keychainError {
            return keychainError
        }
        if hasStoredKey {
            if let currentOriginKey = apiKeyOriginKey(),
               currentOriginKey != settings.configuration.originKey {
                return "已保存密钥仅用于原地址"
            }
            return "已保存密钥"
        }
        return "未设置密钥"
    }

    var formatHelpText: String {
        "\(formatDraft.helpText)。System One 为结构化决策协议，不返回译文，因此未列入翻译协议。"
    }

    var modelHelpText: String {
        if formatDraft == .gemini {
            return "可手动填写，或获取模型列表后选择；Gemini 模型会写入请求路径"
        }
        return "可手动填写，或先获取服务端支持的模型列表后选择"
    }

    var requestURLPreview: String? {
        guard let resolved = try? EndpointResolver.resolve(
            endpointDraft,
            format: formatDraft
        ) else {
            return nil
        }
        let trimmedModel = modelDraft.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let model = trimmedModel.isEmpty ? "model" : trimmedModel
        return try? resolved.translationURL(model: model).absoluteString
    }

    var launchAtLoginIsOn: Bool {
        launchAtLoginState.isOn
    }

    var canChangeLaunchAtLogin: Bool {
        guard !isChangingLaunchAtLogin else {
            return false
        }
        if case .unavailable = launchAtLoginState {
            return false
        }
        return true
    }

    func refresh() {
        refreshStoredKeyState()
        refreshLaunchAtLoginState()
    }

    func hideAPIKey() {
        isAPIKeyVisible = false
    }

    func applyEndpointPreset(_ preset: ServiceEndpointPreset) {
        formatDraft = preset.format
        endpointDraft = preset.address
    }

    var isUsingCustomEndpoint: Bool {
        let trimmedAddress = endpointDraft.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmedAddress.isEmpty else {
            return false
        }
        return ServiceEndpointPreset.allCases.allSatisfy {
            !isUsingEndpointPreset($0)
        }
    }

    func selectCustomEndpoint() {
        guard !isUsingCustomEndpoint else {
            return
        }
        endpointDraft = ""
    }

    func isUsingEndpointPreset(_ preset: ServiceEndpointPreset) -> Bool {
        guard let resolved = try? EndpointResolver.resolve(
            endpointDraft,
            format: formatDraft
        ) else {
            return false
        }
        return resolved.normalizedAddress == preset.address
            && formatDraft == preset.format
    }

    func fetchModels() {
        guard canFetchModels else {
            return
        }

        let resolved: ResolvedEndpoint
        do {
            resolved = try EndpointResolver.resolve(
                endpointDraft,
                format: formatDraft
            )
        } catch {
            modelListState = .failure(
                ModelListError.invalidConfiguration(
                    error.localizedDescription
                ).localizedDescription
            )
            return
        }

        let apiKey: String?
        do {
            apiKey = try modelListAPIKey(for: resolved)
        } catch {
            modelListState = .failure(error.localizedDescription)
            return
        }

        errorMessage = nil
        savedMessage = nil
        availableModels = []
        modelListState = .loading
        let address = endpointDraft
        let format = formatDraft

        var token: ActivityCoordinator.Token?
        token = activity.start(kind: .modelList) { [weak self] in
            self?.currentTask?.cancel()
            self?.resetModelListState()
        }
        guard let token else {
            modelListState = .idle
            return
        }
        activeToken = token

        let task = Task { [weak self] in
            guard let self else {
                return
            }
            do {
                let models = try await self.service.listModels(
                    address: address,
                    format: format,
                    apiKey: apiKey
                )
                guard self.activity.isActive(token) else {
                    return
                }
                self.availableModels = models
                self.modelListState = .loaded
                self.complete(token)
            } catch {
                guard self.activity.isActive(token) else {
                    return
                }
                if let modelError = error as? ModelListError,
                   modelError == .cancelled {
                    self.modelListState = .idle
                } else if error is CancellationError {
                    self.modelListState = .idle
                } else if error is ModelListError {
                    self.modelListState = .failure(
                        error.localizedDescription
                    )
                } else {
                    self.modelListState = .failure(
                        "获取模型列表失败，请稍后重试或手动填写模型名称"
                    )
                }
                self.complete(token)
            }
        }
        currentTask = task
    }

    func selectModel(_ model: String) {
        modelDraft = model
    }

    func save() {
        guard hasUnsavedChanges else {
            return
        }

        errorMessage = nil
        savedMessage = nil
        connectionTestState = .idle

        if !apiKeyDraft.isEmpty,
           let currentOriginKey = apiKeyOriginKey(),
           apiKeyDraftOriginKey != currentOriginKey {
            errorMessage = Self.changedEndpointAPIKeyMessage
            return
        }

        let existingKey: String?
        do {
            existingKey = try secretStore.load()
            keychainError = nil
            hasStoredKey = existingKey != nil
        } catch {
            keychainError = error.localizedDescription
            errorMessage = error.localizedDescription
            return
        }

        let plan: ServiceConfigurationSavePlan
        do {
            plan = try ServiceConfigurationSavePlanner.makePlan(
                address: endpointDraft,
                model: modelDraft,
                format: formatDraft,
                currentConfiguration: settings.configuration,
                existingKeyExists: existingKey != nil,
                newAPIKey: apiKeyDraft,
                deleteKeyRequested: deleteKeyRequested
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        do {
            switch plan.keyChange {
            case .keep:
                break
            case .replace(let key):
                try secretStore.save(key)
            case .delete:
                try secretStore.delete()
            }
        } catch {
            keychainError = error.localizedDescription
            errorMessage = error.localizedDescription
            return
        }

        activity.cancelAll()
        settings.saveConfiguration(plan.configuration)
        applyDraft(
            endpoint: plan.configuration.address,
            model: plan.configuration.model,
            format: plan.configuration.format,
            apiKey: "",
            deleteKey: false
        )
        switch plan.keyChange {
        case .replace:
            hasStoredKey = true
        case .delete:
            hasStoredKey = false
        case .keep:
            hasStoredKey = existingKey != nil
        }
        keychainError = nil
        savedMessage = "配置已保存"
        connectionTestState = .idle
        errorMessage = nil
        hideAPIKey()
    }

    func testConnection() {
        guard canTestConnection else {
            return
        }

        let apiKey: String?
        do {
            apiKey = try secretStore.load()
            keychainError = nil
            hasStoredKey = apiKey != nil
        } catch {
            keychainError = error.localizedDescription
            connectionTestState = .failure(error.localizedDescription)
            return
        }

        errorMessage = nil
        savedMessage = nil
        connectionTestState = .testing
        let configuration = settings.configuration

        var token: ActivityCoordinator.Token?
        token = activity.start(kind: .connectionTest) { [weak self] in
            self?.currentTask?.cancel()
            self?.resetConnectionTestState()
        }
        guard let token else {
            connectionTestState = .idle
            return
        }
        activeToken = token

        let task = Task { [weak self] in
            guard let self else {
                return
            }
            do {
                try await self.service.testConnection(
                    configuration: configuration,
                    apiKey: apiKey
                )
                guard self.activity.isActive(token) else {
                    return
                }
                self.connectionTestState = .success
                self.complete(token)
            } catch {
                guard self.activity.isActive(token) else {
                    return
                }
                if let translationError = error as? TranslationError,
                   translationError == .cancelled {
                    self.connectionTestState = .idle
                } else {
                    self.connectionTestState = .failure(error.localizedDescription)
                }
                self.complete(token)
            }
        }
        currentTask = task
    }

    func cancelConnectionTest() {
        activity.cancel(kind: .connectionTest)
    }

    func cancelModelListFetch() {
        activity.cancel(kind: .modelList)
    }

    func cancelActiveOperations() {
        cancelConnectionTest()
        cancelModelListFetch()
    }

    func discardChanges() {
        cancelActiveOperations()
        applyDraft(
            endpoint: settings.configuration.address,
            model: settings.configuration.model,
            format: settings.configuration.format,
            apiKey: "",
            deleteKey: false
        )
        errorMessage = nil
        savedMessage = nil
        connectionTestState = .idle
        availableModels = []
        modelListState = .idle
        refreshStoredKeyState()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard !isChangingLaunchAtLogin else {
            return
        }
        isChangingLaunchAtLogin = true
        launchAtLoginError = nil

        Task { @MainActor in
            defer { isChangingLaunchAtLogin = false }
            do {
                try launchAtLogin.setEnabled(enabled)
            } catch {
                let currentState = launchAtLogin.state
                if currentState != .enabled, currentState != .requiresApproval {
                    launchAtLoginError = error.localizedDescription
                }
            }
            launchAtLoginState = launchAtLogin.state
        }
    }

    func openSystemSettingsLoginItems() {
        launchAtLogin.openSystemSettings()
    }

    func refreshLaunchAtLoginState() {
        launchAtLoginState = launchAtLogin.state
    }

    private func formDidChange() {
        guard !isApplyingDrafts else {
            return
        }
        errorMessage = nil
        savedMessage = nil
        connectionTestState = .idle
        if activity.activeKind == .connectionTest {
            cancelConnectionTest()
        }
    }

    private func modelListInputDidChange() {
        if activity.activeKind == .modelList {
            cancelModelListFetch()
        }
        availableModels = []
        modelListState = .idle
    }

    private func modelListAPIKey(
        for resolved: ResolvedEndpoint
    ) throws -> String? {
        if !apiKeyDraft.isEmpty {
            guard draftAPIKeyMatchesEndpoint() else {
                throw ModelListError.changedOriginRequiresKey
            }
            let draftKey = apiKeyDraft.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !draftKey.isEmpty else {
                throw ModelListError.blankAPIKey
            }
            keychainError = nil
            return draftKey
        }

        guard resolved.originKey == settings.configuration.originKey else {
            return nil
        }

        do {
            let storedKey = try secretStore.load()
            keychainError = nil
            hasStoredKey = storedKey != nil
            return storedKey
        } catch {
            keychainError = error.localizedDescription
            throw ModelListError.keychainRead
        }
    }

    private func applyDraft(
        endpoint: String,
        model: String,
        format: ServiceAPIFormat,
        apiKey: String,
        deleteKey: Bool
    ) {
        isApplyingDrafts = true
        endpointDraft = endpoint
        modelDraft = model
        formatDraft = format
        apiKeyDraft = apiKey
        deleteKeyRequested = deleteKey
        apiKeyDraftOriginKey = nil
        apiKeyDraftInvalidationMessage = nil
        isApplyingDrafts = false
    }

    private func invalidateDraftAPIKeyIfOriginChanged() {
        let currentOriginKey = apiKeyOriginKey()
        guard !apiKeyDraft.isEmpty else {
            if currentOriginKey == nil
                || currentOriginKey == settings.configuration.originKey {
                apiKeyDraftInvalidationMessage = nil
            }
            return
        }
        guard let currentOriginKey,
              apiKeyDraftOriginKey == currentOriginKey else {
            clearInvalidatedDraftAPIKey()
            return
        }
    }

    private func clearInvalidatedDraftAPIKey() {
        isApplyingDrafts = true
        apiKeyDraft = ""
        isApplyingDrafts = false
        apiKeyDraftOriginKey = nil
        apiKeyDraftInvalidationMessage = Self.changedEndpointAPIKeyMessage
    }

    private func draftAPIKeyMatchesEndpoint() -> Bool {
        guard let apiKeyDraftOriginKey,
              let currentOriginKey = apiKeyOriginKey() else {
            return false
        }
        return apiKeyDraftOriginKey == currentOriginKey
    }

    private func apiKeyOriginKey() -> String? {
        try? EndpointResolver.resolve(
            endpointDraft,
            format: formatDraft
        ).originKey
    }

    private func refreshStoredKeyState() {
        do {
            hasStoredKey = try secretStore.load() != nil
            keychainError = nil
        } catch {
            hasStoredKey = false
            keychainError = error.localizedDescription
        }
    }

    private func complete(_ token: ActivityCoordinator.Token) {
        guard activity.isActive(token) else {
            return
        }
        activity.finish(token)
        if activeToken == token {
            activeToken = nil
            currentTask = nil
        }
    }

    private func resetConnectionTestState() {
        connectionTestState = .idle
        activeToken = nil
        currentTask = nil
    }

    private func resetModelListState() {
        modelListState = .idle
        availableModels = []
        activeToken = nil
        currentTask = nil
    }
}

