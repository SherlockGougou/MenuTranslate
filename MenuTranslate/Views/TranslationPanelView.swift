import AppKit
import SwiftUI

struct TranslationPanelView: View {
    @ObservedObject var viewModel: TranslationViewModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var history: TranslationHistoryStore
    @ObservedObject var activity: ActivityCoordinator

    let onOpenSettings: () -> Void
    let onClose: () -> Void
    let onPreferredHeightChange: (CGFloat) -> Void

    @State private var isEditorFocused = false
    @State private var reportedHeight: CGFloat = 0
    @State private var showsHistory = false
    @State private var isConfirmingClearHistory = false
    @State private var historyContentHeight: CGFloat = 120

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if showsHistory {
                historyContent
            } else {
                VStack(spacing: 0) {
                    if viewModel.needsConfiguration {
                        configurationEmptyState
                    } else {
                        translationContent
                    }

                    if showsRecentHistory {
                        Divider()
                        recentHistorySection
                    }
                }
            }
        }
        .frame(width: 420)
        .frame(minHeight: 240)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: TranslationPanelHeightKey.self,
                    value: proxy.size.height
                )
            }
        }
        .onPreferenceChange(TranslationPanelHeightKey.self) { height in
            guard height > 0 else {
                return
            }
            let clampedHeight = min(max(ceil(height), 220), 560)
            guard abs(clampedHeight - reportedHeight) > 0.5 else {
                return
            }
            reportedHeight = clampedHeight
            onPreferredHeightChange(clampedHeight)
        }
        .onExitCommand(perform: closePanel)
        .onChange(of: viewModel.wasCopied) { copied in
            if copied {
                announce("译文已复制到剪贴板")
            }
        }
        .onChange(of: viewModel.copyFailed) { failed in
            if failed {
                announce("翻译完成，但复制失败", priority: .high)
            }
        }
        .onChange(of: viewModel.panelPresentationRequest) { _ in
            showsHistory = false
            isConfirmingClearHistory = false
        }
        .onChange(of: history.entries.isEmpty) { isEmpty in
            if isEmpty {
                isConfirmingClearHistory = false
            }
        }
        .onChange(of: viewModel.errorMessage) { message in
            guard let message, !message.isEmpty else {
                return
            }
            announce("翻译失败：\(message)", priority: .high)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("翻译为")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize()

            targetLanguageMenu

            Divider()
                .frame(height: 16)

            preferenceMenu

            Spacer()

            historyButton

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("设置")
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel("打开设置")
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
    }

    private var historyButton: some View {
        Button(action: toggleHistory) {
            Label(
                showsHistory ? "返回" : "历史",
                systemImage: showsHistory
                    ? "chevron.left"
                    : "clock.arrow.circlepath"
            )
                .font(.callout)
                .padding(.horizontal, 6)
                .frame(height: 26)
                .background {
                    if showsHistory {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(showsHistory ? Color.accentColor : Color.secondary)
        .disabled(viewModel.isTranslating || activity.activeKind != nil)
        .help(historyButtonHelp)
        .accessibilityLabel(showsHistory ? "返回翻译" : "查看翻译历史")
    }

    private var historyButtonHelp: String {
        if viewModel.isTranslating || activity.activeKind != nil {
            return "当前请求完成前无法切换历史记录"
        }
        return showsHistory ? "返回翻译" : "查看翻译历史"
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TargetLanguage.all) { language in
                Button {
                    settings.targetLanguage = language
                } label: {
                    if language == settings.targetLanguage {
                        Label(language.displayName, systemImage: "checkmark")
                    } else {
                        Text(language.displayName)
                    }
                }
            }
        } label: {
            Text(settings.targetLanguage.displayName)
                .font(.callout.weight(.semibold))
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(viewModel.isTranslating || activity.activeKind != nil)
        .help("选择目标语言")
        .accessibilityLabel("目标语言：\(settings.targetLanguage.displayName)")
    }

    private var preferenceMenu: some View {
        Menu {
            ForEach(TranslationStyle.allCases) { style in
                Button {
                    var updated = currentPreference
                    updated.style = style
                    settings.setPreference(
                        updated,
                        for: settings.targetLanguage
                    )
                } label: {
                    if style == currentPreference.style {
                        Label(style.displayName, systemImage: "checkmark")
                    } else {
                        Text(style.displayName)
                    }
                }
            }
        } label: {
            Text(currentPreference.displayName)
                .font(.callout)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(
            viewModel.isTranslating
                || activity.activeKind != nil
                || currentPreference.isCustomized
        )
        .help(preferenceHelp)
        .accessibilityLabel("翻译偏好：\(currentPreference.displayName)")
    }

    private var currentPreference: TranslationPreference {
        settings.preference(for: settings.targetLanguage)
    }

    private var preferenceHelp: String {
        if currentPreference.isCustomized {
            return "当前目标语言已启用自定义要求，请在设置中清空后切换预设"
        }
        if viewModel.isTranslating || activity.activeKind != nil {
            return "当前请求完成前无法修改翻译偏好"
        }
        return "切换当前目标语言的翻译偏好"
    }

    private var configurationEmptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: 54, height: 54)
                Image(systemName: "key.horizontal.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)

            Text("尚未配置翻译服务")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("配置 OpenAI 兼容端点与模型后即可开始翻译。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("打开设置", action: onOpenSettings)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            Spacer()
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
    }

    private var historyContent: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("翻译历史")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text("成功翻译后保存在本机，最多 \(TranslationHistoryStore.maximumEntries) 条")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                if !history.entries.isEmpty {
                    Button {
                        isConfirmingClearHistory = true
                        announce("请确认是否清空全部翻译历史")
                    } label: {
                        Label("清空", systemImage: "trash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .disabled(isConfirmingClearHistory)
                    .help("清空全部翻译历史")
                    .accessibilityLabel("清空翻译历史")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            if isConfirmingClearHistory {
                clearHistoryConfirmation
            }

            if history.entries.isEmpty {
                emptyHistoryState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(history.entries) { entry in
                                historyRow(entry)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: HistoryListContentHeightKey.self,
                                    value: proxy.size.height
                                )
                            }
                        }
                    }
                    .frame(
                        height: min(max(historyContentHeight, 1), 336)
                    )
                    .onPreferenceChange(
                        HistoryListContentHeightKey.self
                    ) { height in
                        guard height > 0,
                              abs(height - historyContentHeight) > 0.5 else {
                            return
                        }
                        historyContentHeight = height
                    }
                    .onAppear {
                        scrollHistoryToTop(proxy)
                    }
                    .onChange(of: history.entries.first?.id) { _ in
                        scrollHistoryToTop(proxy)
                    }
                }
            }
        }
    }

    private var clearHistoryConfirmation: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)

            VStack(alignment: .leading, spacing: 2) {
                Text("清空全部历史？")
                    .font(.callout.weight(.medium))
                Text("此操作不可撤销。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button("取消") {
                isConfirmingClearHistory = false
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("确认清空", role: .destructive) {
                viewModel.clearHistory()
                isConfirmingClearHistory = false
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.small)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.red.opacity(0.06))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.18), lineWidth: 1)
                }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var emptyHistoryState: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 24)
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("暂无翻译历史")
                .font(.callout.weight(.medium))
            Text("成功翻译后，原文和译文会保存在这里，方便再次复制。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 30)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }

    private var showsRecentHistory: Bool {
        !history.entries.isEmpty
            && !viewModel.isTranslating
            && viewModel.inputText.isEmpty
            && viewModel.resultText == nil
            && viewModel.errorMessage == nil
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近翻译")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("全部历史") {
                    isConfirmingClearHistory = false
                    showsHistory = true
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .disabled(isHistoryNavigationDisabled)
            }

            VStack(spacing: 6) {
                ForEach(history.entries.prefix(2)) { entry in
                    recentHistoryRow(entry)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func recentHistoryRow(
        _ entry: TranslationHistoryEntry
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.sourceText)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)

                Text(entry.translatedText)
                    .font(.caption)
                    .lineLimit(1)
                    .multilineTextAlignment(
                        entry.targetLanguage.isRightToLeft ? .trailing : .leading
                    )
                    .frame(
                        maxWidth: .infinity,
                        alignment: entry.targetLanguage.isRightToLeft
                            ? .trailing
                            : .leading
                    )
            }

            Text(entry.targetLanguage.displayName)
                .font(.caption2)
                .foregroundStyle(.tertiary)

            recentHistoryCopyButton(entry)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.03))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            Color(nsColor: .separatorColor).opacity(0.45),
                            lineWidth: 1
                        )
                }
        }
    }

    private func recentHistoryCopyButton(
        _ entry: TranslationHistoryEntry
    ) -> some View {
        Button {
            copyHistoryEntry(entry)
        } label: {
            Group {
                if viewModel.copiedHistoryEntryID == entry.id {
                    Image(systemName: "checkmark")
                } else if viewModel.historyCopyFailedEntryID == entry.id {
                    Image(systemName: "exclamationmark.triangle")
                } else {
                    Image(systemName: "doc.on.doc")
                }
            }
            .font(.system(size: 12, weight: .medium))
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(
            viewModel.historyCopyFailedEntryID == entry.id
                ? Color.red
                : Color.secondary
        )
        .help("复制这条历史译文")
        .accessibilityLabel(
            viewModel.copiedHistoryEntryID == entry.id
                ? "历史译文已复制"
                : "复制历史译文"
        )
    }

    private func historyRow(_ entry: TranslationHistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(entry.sourceText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Text(entry.translatedText)
                .font(.callout)
                .lineLimit(2)
                .textSelection(.enabled)
                .multilineTextAlignment(
                    entry.targetLanguage.isRightToLeft ? .trailing : .leading
                )
                .frame(
                    maxWidth: .infinity,
                    alignment: entry.targetLanguage.isRightToLeft
                        ? .trailing
                        : .leading
                )

            HStack(spacing: 5) {
                Text(entry.targetLanguage.displayName)
                Text("·")
                Text(entry.createdAt, style: .relative)
                    .environment(\.locale, Locale(identifier: "zh-Hans"))

                Spacer(minLength: 8)

                historyCopyButton(entry)
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            Color(nsColor: .separatorColor).opacity(0.55),
                            lineWidth: 1
                        )
                }
        }
        .accessibilityElement(children: .contain)
    }

    private func historyCopyButton(
        _ entry: TranslationHistoryEntry
    ) -> some View {
        Button {
            copyHistoryEntry(entry)
        } label: {
            if viewModel.copiedHistoryEntryID == entry.id {
                Label("已复制", systemImage: "checkmark")
            } else if viewModel.historyCopyFailedEntryID == entry.id {
                Label("复制失败", systemImage: "exclamationmark.triangle")
            } else {
                Label("复制", systemImage: "doc.on.doc")
            }
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .foregroundStyle(
            viewModel.historyCopyFailedEntryID == entry.id
                ? Color.red
                : Color.secondary
        )
        .help("复制这条历史译文")
        .accessibilityLabel(
            viewModel.copiedHistoryEntryID == entry.id
                ? "历史译文已复制"
                : "复制历史译文"
        )
    }

    private func copyHistoryEntry(_ entry: TranslationHistoryEntry) {
        let copied = viewModel.copyHistoryEntry(entry)
        if copied {
            announce("历史译文已复制到剪贴板")
        } else {
            announce("历史译文复制失败", priority: .high)
        }
    }

    private var isHistoryNavigationDisabled: Bool {
        viewModel.isTranslating || activity.activeKind != nil
    }

    private func toggleHistory() {
        if showsHistory {
            isConfirmingClearHistory = false
        }
        showsHistory.toggle()
        if !showsHistory {
            viewModel.requestInputFocus()
        }
    }

    private func scrollHistoryToTop(_ proxy: ScrollViewProxy) {
        guard let firstEntryID = history.entries.first?.id else {
            return
        }
        DispatchQueue.main.async {
            proxy.scrollTo(firstEntryID, anchor: .top)
        }
    }

    private var translationContent: some View {
        VStack(spacing: 0) {
            inputSection

            if let resultText = viewModel.resultText {
                Divider()
                resultSection(resultText)
            } else if let errorMessage = viewModel.errorMessage {
                Divider()
                errorSection(errorMessage)
            }
        }
    }

    private var inputSection: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isEditorFocused
                                    ? Color.accentColor.opacity(0.75)
                                    : Color(nsColor: .separatorColor),
                                lineWidth: isEditorFocused ? 1.5 : 1
                            )
                    }

                if viewModel.inputText.isEmpty {
                    Text("输入要翻译的文本…")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .allowsHitTesting(false)
                }

                TranslationTextView(
                    text: $viewModel.inputText,
                    isEditable: !viewModel.isTranslating,
                    focusRequest: viewModel.focusRequest,
                    onSubmit: viewModel.submit,
                    onCancel: closePanel,
                    onFocusChange: { isEditorFocused = $0 }
                )
                .padding(8)
                .accessibilityLabel("待翻译文本")
            }
            .frame(height: 124)
            .animation(.easeOut(duration: 0.12), value: isEditorFocused)

            HStack(spacing: 10) {
                if viewModel.characterCount > 4_000 {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(
                            systemName: viewModel.isOverLimit
                                ? "exclamationmark.triangle.fill"
                                : "character.cursor.ibeam"
                        )
                        .foregroundStyle(
                            viewModel.isOverLimit ? Color.red : Color.secondary
                        )
                        Text("\(viewModel.characterCount)/5,000")
                            .foregroundStyle(
                                viewModel.isOverLimit ? Color.primary : Color.secondary
                            )
                    }
                    .font(.caption.monospacedDigit())
                }

                Spacer(minLength: 8)

                if let serviceActivityDescription = viewModel.serviceActivityDescription {
                    ProgressView()
                        .controlSize(.small)
                    Text(serviceActivityDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if viewModel.isTranslating {
                    keyboardHint("Esc")
                    ProgressView()
                        .controlSize(.small)
                    Button("取消", action: viewModel.cancelCurrentTranslation)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                } else {
                    keyboardHint("Return")
                    Button("翻译", action: viewModel.submit)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                        .disabled(!viewModel.canSubmit)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private func resultSection(_ resultText: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("译文")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                if viewModel.wasCopied {
                    Label("已复制", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("译文已复制到剪贴板")
                }
            }

            ScrollView {
                Text(resultText)
                    .font(.body)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .environment(
                        \.layoutDirection,
                        settings.targetLanguage.isRightToLeft ? .rightToLeft : .leftToRight
                    )
            }
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                Color(nsColor: .separatorColor).opacity(0.55),
                                lineWidth: 1
                            )
                    }
            }
            .frame(height: 96)

            if viewModel.copyFailed {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text("翻译完成，但复制失败")
                        .foregroundStyle(.primary)
                }
                .font(.caption)
            }

            HStack {
                Button("清空", action: viewModel.clear)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("重新复制", action: viewModel.copyResult)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(16)
    }

    private func errorSection(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)

                VStack(alignment: .leading, spacing: 4) {
                    Text("翻译失败")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer()
                Button("重试", action: viewModel.retry)
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canSubmit)
            }
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.red.opacity(0.07))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.18), lineWidth: 1)
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func keyboardHint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 5)
            .frame(height: 18)
            .background {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(
                        Color(nsColor: .separatorColor).opacity(0.8),
                        lineWidth: 1
                    )
            }
            .accessibilityHidden(true)
    }

    private func closePanel() {
        if viewModel.isTranslating {
            viewModel.cancelCurrentTranslation()
        }
        onClose()
    }

    private func announce(
        _ message: String,
        priority: NSAccessibilityPriorityLevel = .medium
    ) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: priority.rawValue,
            ]
        )
    }
}

private struct TranslationPanelHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct HistoryListContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
