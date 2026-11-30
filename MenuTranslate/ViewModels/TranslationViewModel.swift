import Combine
import Foundation

@MainActor
final class TranslationViewModel: ObservableObject {
    static let maximumCharacters = 5_000

    @Published var inputText: String = "" {
        didSet {
            guard inputText != oldValue else {
                return
            }
            if resultText != nil || errorMessage != nil || wasCopied || copyFailed {
                clearOutput()
            }
        }
    }
    @Published private(set) var resultText: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var wasCopied = false
    @Published private(set) var copyFailed = false
    @Published private(set) var isTranslating = false
    @Published private(set) var focusRequest = 0
    @Published private(set) var panelPresentationRequest = 0
    @Published private(set) var copiedHistoryEntryID: UUID?
    @Published private(set) var historyCopyFailedEntryID: UUID?

    let settings: AppSettingsStore
    let activity: ActivityCoordinator
    let history: TranslationHistoryStore

    private let secretStore: SecretStoring
    private let service: TranslationServicing
    private let pasteboard: PasteboardWriting
    private var currentTask: Task<Void, Never>?
    private var activeToken: ActivityCoordinator.Token?
    private var cancellables = Set<AnyCancellable>()
    private var copyFeedbackTask: Task<Void, Never>?
    private var historyCopyFeedbackTask: Task<Void, Never>?
    private var lastCopySucceeded = false
    private var lastKnownPreference: TranslationPreference

    init(
        settings: AppSettingsStore,
        secretStore: SecretStoring,
        service: TranslationServicing,
        pasteboard: PasteboardWriting,
        history: TranslationHistoryStore,
        activity: ActivityCoordinator
    ) {
        self.settings = settings
        self.secretStore = secretStore
        self.service = service
        self.pasteboard = pasteboard
        self.history = history
        self.activity = activity
        lastKnownPreference = settings.preference(for: settings.targetLanguage)

        settings.$targetLanguage
            .dropFirst()
            .sink { [weak self] target in
                self?.targetDidChange(to: target)
            }
            .store(in: &cancellables)

        settings.$translationPreferences
            .dropFirst()
            .sink { [weak self] preferences in
                guard let self else {
                    return
                }
                let preference = preferences[
                    self.settings.targetLanguage.id
                ] ?? .default
                self.preferenceDidChange(to: preference)
            }
            .store(in: &cancellables)
    }

    var characterCount: Int {
        inputText.count
    }

    var isOverLimit: Bool {
        characterCount > Self.maximumCharacters
    }

    var canSubmit: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isOverLimit
            && settings.hasUsableConfiguration
            && activity.activeKind == nil
    }

    var needsConfiguration: Bool {
        !settings.hasUsableConfiguration
    }

    var serviceActivityDescription: String? {
        switch activity.activeKind {
        case .some(.connectionTest):
            return "正在测试连接"
        case .some(.modelList):
            return "正在获取模型列表"
        case .some(.translation), .none:
            return nil
        }
    }

    func submit() {
        guard !isTranslating,
              activity.activeKind == nil else {
            return
        }
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        guard !isOverLimit else {
            errorMessage = "最多翻译 5,000 个字符"
            return
        }
        guard settings.hasUsableConfiguration else {
            errorMessage = TranslationError.missingConfiguration.localizedDescription
            return
        }

        let sourceText = inputText
        let target = settings.targetLanguage
        let preference = settings.preference(for: target)
        let configuration = settings.configuration

        errorMessage = nil
        resultText = nil
        wasCopied = false
        copyFailed = false
        lastCopySucceeded = false
        copyFeedbackTask?.cancel()
        clearHistoryCopyFeedback()

        var token: ActivityCoordinator.Token?
        token = activity.start(kind: .translation) { [weak self] in
            self?.currentTask?.cancel()
            self?.resetInFlightState()
        }
        guard let token else {
            return
        }

        activeToken = token
        isTranslating = true

        let task = Task { [weak self] in
            guard let self else {
                return
            }
            do {
                let apiKey = try self.secretStore.load()
                try Task.checkCancellation()
                let translated = try await self.service.translate(
                    text: sourceText,
                    target: target,
                    preference: preference,
                    configuration: configuration,
                    apiKey: apiKey
                )
                try Task.checkCancellation()
                guard self.activity.isActive(token) else {
                    return
                }

                self.history.record(
                    sourceText: sourceText,
                    translatedText: translated,
                    target: target
                )
                let copied = self.pasteboard.copy(translated)
                guard self.activity.isActive(token) else {
                    return
                }
                self.resultText = translated
                self.applyCopyResult(success: copied)
                self.complete(token)
            } catch {
                guard self.activity.isActive(token) else {
                    return
                }
                if let secretError = error as? SecretStoreError {
                    self.errorMessage = secretError.localizedDescription
                } else if let translationError = error as? TranslationError {
                    if translationError != .cancelled {
                        self.errorMessage = translationError.localizedDescription
                    }
                } else if error is CancellationError {
                    return
                } else {
                    self.errorMessage = "翻译失败，请稍后重试"
                }
                self.complete(token)
            }
        }
        currentTask = task
    }

    func cancelCurrentTranslation() {
        activity.cancel(kind: .translation)
    }

    func retry() {
        submit()
    }

    func copyResult() {
        guard let resultText else {
            return
        }
        let copied = pasteboard.copy(resultText)
        applyCopyResult(success: copied)
    }

    @discardableResult
    func copyHistoryEntry(_ entry: TranslationHistoryEntry) -> Bool {
        let copied = pasteboard.copy(entry.translatedText)
        historyCopyFeedbackTask?.cancel()

        guard copied else {
            copiedHistoryEntryID = nil
            historyCopyFailedEntryID = entry.id
            return false
        }

        copiedHistoryEntryID = entry.id
        historyCopyFailedEntryID = nil
        historyCopyFeedbackTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled,
                  self?.copiedHistoryEntryID == entry.id else {
                return
            }
            self?.copiedHistoryEntryID = nil
        }
        return true
    }

    func clearHistory() {
        history.clear()
        clearHistoryCopyFeedback()
    }

    func requestInputFocus() {
        focusRequest += 1
    }

    func clear() {
        guard !isTranslating else {
            return
        }
        inputText = ""
        clearOutput()
        focusRequest += 1
    }

    func targetDidChange(to target: TargetLanguage) {
        lastKnownPreference = settings.translationPreferences[target.id]
            ?? .default
        guard !isTranslating else {
            return
        }
        if resultText != nil || errorMessage != nil || wasCopied || copyFailed {
            clearOutputPreservingInput()
        }
    }

    private func preferenceDidChange(to preference: TranslationPreference) {
        guard preference != lastKnownPreference else {
            return
        }
        lastKnownPreference = preference
        guard !isTranslating else {
            return
        }
        if resultText != nil || errorMessage != nil || wasCopied || copyFailed {
            clearOutputPreservingInput()
        }
    }

    func panelWillShow() {
        panelPresentationRequest += 1
        focusRequest += 1
    }

    func panelWillClose() {
        if isTranslating {
            cancelCurrentTranslation()
        }
        clearHistoryCopyFeedback()
        if resultText != nil, lastCopySucceeded, !copyFailed {
            inputText = ""
            clearOutput()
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
            isTranslating = false
        }
    }

    private func resetInFlightState() {
        isTranslating = false
        activeToken = nil
        currentTask = nil
    }

    private func clearOutputPreservingInput() {
        resultText = nil
        errorMessage = nil
        wasCopied = false
        copyFailed = false
        lastCopySucceeded = false
        copyFeedbackTask?.cancel()
    }

    private func clearHistoryCopyFeedback() {
        copiedHistoryEntryID = nil
        historyCopyFailedEntryID = nil
        historyCopyFeedbackTask?.cancel()
    }

    private func clearOutput() {
        resultText = nil
        errorMessage = nil
        wasCopied = false
        copyFailed = false
        lastCopySucceeded = false
        copyFeedbackTask?.cancel()
    }

    private func applyCopyResult(success: Bool) {
        wasCopied = success
        copyFailed = !success
        lastCopySucceeded = success
        copyFeedbackTask?.cancel()

        guard success else {
            return
        }
        copyFeedbackTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else {
                return
            }
            self?.wasCopied = false
        }
    }
}

