import SwiftUI

struct SettingsGeneralSection: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("开机启动")
                            .font(.body.weight(.medium))
                        Text("登录 macOS 后自动在菜单栏运行 MenuTranslate。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 12)

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { viewModel.launchAtLoginIsOn },
                            set: viewModel.setLaunchAtLogin
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!viewModel.canChangeLaunchAtLogin)
                    .accessibilityLabel("开机启动")
                }

                Divider()

                HStack(spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: launchStatusSymbol)
                            .foregroundStyle(launchStatusColor)
                        Text(viewModel.launchAtLoginState.statusText)
                            .foregroundStyle(.primary)
                    }
                    .font(.caption)
                    .accessibilityElement(children: .combine)

                    Spacer()

                    if viewModel.launchAtLoginState == .requiresApproval
                        || isUnavailable(viewModel.launchAtLoginState)
                    {
                        Button("打开登录项设置") {
                            viewModel.openSystemSettingsLoginItems()
                        }
                        .buttonStyle(.link)
                    }
                }

                if let launchAtLoginError = viewModel.launchAtLoginError {
                    SettingsStatusLabel(
                        text: launchAtLoginError,
                        systemImage: "exclamationmark.triangle.fill",
                        color: .red
                    )
                    .font(.caption)
                }
            }
        }
    }

    private var launchStatusColor: Color {
        switch viewModel.launchAtLoginState {
        case .enabled:
            return .green
        case .requiresApproval:
            return .orange
        case .unavailable:
            return .red
        case .notRegistered:
            return Color(nsColor: .secondaryLabelColor)
        }
    }

    private var launchStatusSymbol: String {
        switch viewModel.launchAtLoginState {
        case .enabled:
            return "checkmark.circle.fill"
        case .requiresApproval:
            return "clock.badge.exclamationmark"
        case .unavailable:
            return "exclamationmark.triangle.fill"
        case .notRegistered:
            return "minus.circle"
        }
    }

    private func isUnavailable(_ state: LaunchAtLoginState) -> Bool {
        if case .unavailable = state {
            return true
        }
        return false
    }
}
