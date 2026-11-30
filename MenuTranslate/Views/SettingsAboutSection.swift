import AppKit
import SwiftUI

struct SettingsAboutSection: View {
    @ObservedObject var updateCheck: UpdateCheckController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 58, height: 58)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("MenuTranslate")
                            .font(.title3.weight(.semibold))
                        Text("菜单栏里的随手翻译器")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Text("版本 \(versionText)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    Button {
                        updateCheck.check()
                    } label: {
                        if updateCheck.isChecking {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("检查中…")
                            }
                        } else {
                            Text("检查更新")
                        }
                    }
                    .disabled(updateCheck.isChecking)
                    .accessibilityLabel("检查更新")
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(
                        "应用更新",
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                    .font(.body.weight(.medium))

                    updateStatus

                    if let lastCheckedAt = updateCheck.lastCheckedAt {
                        Text(
                            "上次检查：\(lastCheckedAt.formatted(Self.lastCheckedStyle))"
                        )
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    Label("开源", systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.body.weight(.medium))

                    Text("源码与发布版本托管在 GitHub，可查看实现、提交 Issue 或下载发布包。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Text(AppLinks.repositoryURL.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer(minLength: 8)

                        Button("打开 GitHub 仓库") {
                            NSWorkspace.shared.open(AppLinks.repositoryURL)
                        }
                        .accessibilityLabel("打开 GitHub 仓库")
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    Label("隐私", systemImage: "hand.raised.fill")
                        .font(.body.weight(.medium))

                    Text("成功翻译的原文和译文会保存在本机的翻译历史中，最多 \(TranslationHistoryStore.maximumEntries) 条，可随时复制或清空。译文也会写入系统剪贴板，可能被系统同步或第三方剪贴板工具读取。文本会发送至你配置的 API 地址；应用启动后最多每 24 小时访问 GitHub Releases 检查更新，不发送原文、译文、API Key 或历史。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updateCheck.status {
        case .idle:
            SettingsStatusLabel(
                text: "尚未检查更新",
                systemImage: "questionmark.circle",
                color: Color(nsColor: .secondaryLabelColor)
            )
            .font(.callout)
        case .checking:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在检查 GitHub Releases…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        case .upToDate(let release):
            SettingsStatusLabel(
                text: "已是最新版本 \(release.version)",
                systemImage: "checkmark.circle.fill",
                color: .green
            )
            .font(.callout)
        case .updateAvailable(let release):
            VStack(alignment: .leading, spacing: 8) {
                SettingsStatusLabel(
                    text: "发现新版本 \(release.version)",
                    systemImage: "arrow.down.circle.fill",
                    color: .blue
                )
                .font(.callout)

                HStack(spacing: 10) {
                    Button("打开发布页") {
                        NSWorkspace.shared.open(release.pageURL)
                    }

                    if let name = release.name, !name.isEmpty {
                        Text(name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        case .currentVersionNewer(let release):
            SettingsStatusLabel(
                text: "当前版本高于最新发布 \(release.version)",
                systemImage: "arrow.up.circle",
                color: Color(nsColor: .secondaryLabelColor)
            )
            .font(.callout)
        case .noRelease:
            SettingsStatusLabel(
                text: "GitHub 尚未发布可用版本",
                systemImage: "tray",
                color: Color(nsColor: .secondaryLabelColor)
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

    private static let lastCheckedStyle = Date.FormatStyle(
        date: .abbreviated,
        time: .shortened,
        locale: Locale(identifier: "zh_Hans_CN")
    )

    private var versionText: String {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.1.0"
        let build = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "1"
        return "\(version) (\(build))"
    }
}
