import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var activity: ActivityCoordinator
    @ObservedObject var updateCheck: UpdateCheckController

    @State private var selection: SettingsPane? = .service

    var body: some View {
        ZStack {
            SettingsWindowBackdrop()

            HStack(alignment: .top, spacing: 12) {
                sidebar

                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .frame(minWidth: 700, minHeight: 520)
        .onAppear(perform: viewModel.refresh)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)

                Text("MenuTranslate")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("MenuTranslate")

            List(SettingsPane.allCases, selection: $selection) { pane in
                Label(pane.title, systemImage: pane.systemImage)
                    .font(.callout)
                    .tag(pane)
                    .accessibilityLabel(pane.title)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 34)
        }
        .padding(10)
        .frame(width: 184)
        .frame(maxHeight: .infinity, alignment: .top)
        .settingsGlassSidebar()
    }

    @ViewBuilder
    private var detail: some View {
        let pane = selection ?? .service
        SettingsPaneLayout(pane: pane) {
            switch pane {
            case .service:
                SettingsServiceSection(
                    viewModel: viewModel,
                    activity: activity
                )
            case .preferences:
                SettingsTranslationPreferencesSection(
                    settings: settings,
                    activity: activity
                )
            case .general:
                SettingsGeneralSection(viewModel: viewModel)
            case .about:
                SettingsAboutSection(updateCheck: updateCheck)
            }
        }
    }
}

private enum SettingsPane: String, CaseIterable, Identifiable {
    case service
    case preferences
    case general
    case about

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .service:
            return "翻译服务"
        case .preferences:
            return "翻译偏好"
        case .general:
            return "通用"
        case .about:
            return "关于"
        }
    }

    var systemImage: String {
        switch self {
        case .service:
            return "network"
        case .preferences:
            return "character.bubble"
        case .general:
            return "gearshape"
        case .about:
            return "info.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .service:
            return "配置自定义端点、响应格式、密钥与模型。"
        case .preferences:
            return "为目标语言设置默认语气与自定义要求。"
        case .general:
            return "控制应用在 macOS 登录时的启动行为。"
        case .about:
            return "版本信息与隐私说明。"
        }
    }

    var tint: Color {
        switch self {
        case .service:
            return .blue
        case .preferences:
            return .purple
        case .general:
            return .orange
        case .about:
            return .teal
        }
    }
}

private struct SettingsPaneLayout<Content: View>: View {
    let pane: SettingsPane
    private let content: Content

    init(
        pane: SettingsPane,
        @ViewBuilder content: () -> Content
    ) {
        self.pane = pane
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: pane.systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .accessibilityHidden(true)
                    .background {
                        RoundedRectangle(
                            cornerRadius: 10,
                            style: .continuous
                        )
                        .fill(
                            LinearGradient(
                                colors: [
                                    pane.tint.opacity(0.82),
                                    pane.tint
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay {
                            RoundedRectangle(
                                cornerRadius: 10,
                                style: .continuous
                            )
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                        }
                    }
                    .shadow(color: pane.tint.opacity(0.2), radius: 4, y: 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(pane.title)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(pane.subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func settingsGlassSidebar() -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background {
                shape
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            }
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
    }
}
