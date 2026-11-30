import AppKit
import SwiftUI

struct SettingsServiceSection: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var activity: ActivityCoordinator
    @FocusState private var endpointFocused: Bool

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 16) {
                field(
                    title: "响应类型",
                    help: viewModel.formatHelpText
                ) {
                    Picker(
                        "响应类型",
                        selection: $viewModel.formatDraft
                    ) {
                        ForEach(ServiceAPIFormat.allCases) { format in
                            Text(format.displayName)
                                .tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityLabel("响应类型")
                }

                field(
                    title: "API 地址",
                    help: "可选择常用服务，也可填写其他 Base URL 或与响应类型对应的完整请求地址"
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("快速选择")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 6) {
                            ForEach(ServiceEndpointPreset.allCases) { preset in
                                endpointPresetButton(preset)
                            }
                            customEndpointButton
                        }
                    }

                    TextField(
                        "https://api.openai.com/v1",
                        text: $viewModel.endpointDraft
                    )
                    .textFieldStyle(.roundedBorder)
                    .disableAutocorrection(true)
                    .focused($endpointFocused)
                    .accessibilityLabel("API 地址")

                    if let requestURLPreview = viewModel.requestURLPreview {
                        Text("请求：\(requestURLPreview)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }

                field(
                    title: "API Key",
                    help: viewModel.keyStatusText
                ) {
                    HStack(spacing: 8) {
                        Group {
                            if viewModel.isAPIKeyVisible {
                                TextField(
                                    "输入新密钥以替换",
                                    text: $viewModel.apiKeyDraft
                                )
                            } else {
                                SecureField(
                                    "输入新密钥以替换",
                                    text: $viewModel.apiKeyDraft
                                )
                            }
                        }
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                        .accessibilityLabel("API Key")
                        .onChange(of: viewModel.apiKeyDraft) { newValue in
                            if !newValue.isEmpty, viewModel.deleteKeyRequested {
                                viewModel.deleteKeyRequested = false
                            }
                        }

                        Button {
                            viewModel.isAPIKeyVisible.toggle()
                        } label: {
                            Image(
                                systemName: viewModel.isAPIKeyVisible
                                    ? "eye.slash"
                                    : "eye"
                            )
                        }
                        .buttonStyle(.borderless)
                        .help(
                            viewModel.isAPIKeyVisible
                                ? "隐藏密钥"
                                : "显示密钥"
                        )
                        .accessibilityLabel(
                            viewModel.isAPIKeyVisible
                                ? "隐藏 API 密钥"
                                : "显示 API 密钥"
                        )
                    }

                    if viewModel.hasStoredKey || viewModel.deleteKeyRequested {
                        HStack {
                            Button(
                                viewModel.deleteKeyRequested
                                    ? "取消删除密钥"
                                    : "删除已保存密钥",
                                role: .destructive
                            ) {
                                viewModel.deleteKeyRequested.toggle()
                            }
                            .buttonStyle(.link)
                            .disabled(!viewModel.apiKeyDraft.isEmpty)

                            if viewModel.deleteKeyRequested {
                                Text("保存配置后删除")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }

                field(
                    title: "模型",
                    help: viewModel.modelHelpText
                ) {
                    HStack(spacing: 8) {
                        TextField("例如 gpt-4.1-mini", text: $viewModel.modelDraft)
                            .textFieldStyle(.roundedBorder)
                            .disableAutocorrection(true)
                            .accessibilityLabel("模型")

                        Button {
                            viewModel.fetchModels()
                        } label: {
                            Label(
                                viewModel.isFetchingModels
                                    ? "获取中…"
                                    : (viewModel.availableModels.isEmpty
                                        ? "获取模型"
                                        : "重新获取"),
                                systemImage: "arrow.down.circle"
                            )
                        }
                        .disabled(!viewModel.canFetchModels)
                        .help("使用当前 API 地址和 API Key 获取模型列表")
                    }

                    modelListStatus
                }

                statusMessages

                Divider()

                HStack(spacing: 10) {
                    if viewModel.hasUnsavedChanges {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 7, height: 7)
                            Text("有未保存的更改")
                                .foregroundStyle(.primary)
                        }
                        .font(.caption)
                    } else if activity.activeKind != nil {
                        Label(activityDescription, systemImage: "hourglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("测试连接", action: viewModel.testConnection)
                        .disabled(!viewModel.canTestConnection)

                    Button("保存配置", action: viewModel.save)
                        .buttonStyle(.borderedProminent)
                        .disabled(!viewModel.canSave)
                }

                Text("测试连接会发送一次极短请求，可能产生少量调用费用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            guard viewModel.endpointDraft.isEmpty else {
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                endpointFocused = true
            }
        }
        .onDisappear {
            viewModel.hideAPIKey()
        }
        .onChange(of: viewModel.savedMessage) { message in
            guard let message else {
                return
            }
            announce(message)
        }
        .onChange(of: viewModel.errorMessage) { message in
            guard let message else {
                return
            }
            announce(message, priority: .high)
        }
        .onChange(of: viewModel.connectionTestState) { state in
            switch state {
            case .success:
                announce("连接成功")
            case .failure(let message):
                announce(message, priority: .high)
            case .idle, .testing:
                break
            }
        }
        .onChange(of: viewModel.modelListState) { state in
            switch state {
            case .loaded:
                announce("已获取 \(viewModel.availableModels.count) 个模型")
            case .failure(let message):
                announce(message, priority: .high)
            case .idle, .loading:
                break
            }
        }
    }

    @ViewBuilder
    private var modelListStatus: some View {
        switch viewModel.modelListState {
        case .idle:
            EmptyView()
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在获取模型列表…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .loaded:
            HStack(spacing: 8) {
                SettingsStatusLabel(
                    text: "已获取 \(viewModel.availableModels.count) 个模型",
                    systemImage: "checkmark.circle.fill",
                    color: .green
                )
                .font(.caption)

                Picker(
                    "选择模型",
                    selection: $viewModel.modelDraft
                ) {
                    if viewModel.modelDraft.isEmpty {
                        Text("选择模型").tag("")
                    } else if !viewModel.availableModels.contains(
                        viewModel.modelDraft
                    ) {
                        Text("当前：\(viewModel.modelDraft)")
                            .tag(viewModel.modelDraft)
                    }
                    ForEach(viewModel.availableModels, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 320)

                Spacer(minLength: 0)
            }
        case .failure(let message):
            SettingsStatusLabel(
                text: message,
                systemImage: "exclamationmark.triangle.fill",
                color: .red
            )
            .font(.caption)
        }
    }

    @ViewBuilder
    private var statusMessages: some View {
        if let errorMessage = viewModel.errorMessage {
            SettingsStatusLabel(
                text: errorMessage,
                systemImage: "exclamationmark.triangle.fill",
                color: .red
            )
            .font(.callout)
        } else if let savedMessage = viewModel.savedMessage {
            SettingsStatusLabel(
                text: savedMessage,
                systemImage: "checkmark.circle.fill",
                color: .green
            )
            .font(.callout)
        }

        switch viewModel.connectionTestState {
        case .idle:
            EmptyView()
        case .testing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在测试连接…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        case .success:
            SettingsStatusLabel(
                text: "连接成功",
                systemImage: "checkmark.circle.fill",
                color: .green
            )
            .font(.callout)
        case .failure(let message):
            SettingsStatusLabel(
                text: message,
                systemImage: "exclamationmark.triangle.fill",
                color: .red
            )
            .font(.callout)
        }
    }

    private var activityDescription: String {
        switch activity.activeKind {
        case .some(.translation):
            return "正在翻译"
        case .some(.connectionTest):
            return "正在测试连接"
        case .some(.modelList):
            return "正在获取模型列表"
        case .none:
            return ""
        }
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

    @ViewBuilder
    private func endpointPresetButton(
        _ preset: ServiceEndpointPreset
    ) -> some View {
        if viewModel.isUsingEndpointPreset(preset) {
            Button(preset.displayName) {
                viewModel.applyEndpointPreset(preset)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .help("当前使用 \(preset.displayName) 端点")
            .accessibilityAddTraits(.isSelected)
            .accessibilityValue("当前端点")
        } else {
            Button(preset.displayName) {
                viewModel.applyEndpointPreset(preset)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("填入 \(preset.displayName) 端点：\(preset.address)")
        }
    }

    @ViewBuilder
    private var customEndpointButton: some View {
        if viewModel.isUsingCustomEndpoint {
            Button("自定义") {
                viewModel.selectCustomEndpoint()
                DispatchQueue.main.async {
                    endpointFocused = true
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .help("当前使用自定义端点")
            .accessibilityLabel("自定义端点")
            .accessibilityAddTraits(.isSelected)
            .accessibilityValue("当前端点")
        } else {
            Button("自定义") {
                viewModel.selectCustomEndpoint()
                DispatchQueue.main.async {
                    endpointFocused = true
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("手动填写自定义 Base URL 或完整请求地址")
            .accessibilityLabel("自定义端点")
        }
    }

    private func field<Content: View>(
        title: String,
        help: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
            content()
            if let help {
                Text(help)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
