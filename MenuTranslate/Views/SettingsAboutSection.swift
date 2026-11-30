import AppKit
import SwiftUI

struct SettingsAboutSection: View {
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
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    Label("隐私", systemImage: "hand.raised.fill")
                        .font(.body.weight(.medium))

                    Text("成功翻译的原文和译文会保存在本机的翻译历史中，最多 \(TranslationHistoryStore.maximumEntries) 条，可随时复制或清空。译文也会写入系统剪贴板，可能被系统同步或第三方剪贴板工具读取。文本会发送至你配置的 API 地址。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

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
