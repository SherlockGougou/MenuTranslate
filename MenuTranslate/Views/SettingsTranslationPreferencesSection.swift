import SwiftUI

struct SettingsTranslationPreferencesSection: View {
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var activity: ActivityCoordinator

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 18) {
                targetLanguageField
                Divider()
                styleField
                Divider()
                customInstructionsField
            }
        }
    }

    private var targetLanguageField: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text("目标语言")
                    .font(.body.weight(.medium))
                Text("每种语言独立保存偏好。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 148, alignment: .leading)

            Picker("目标语言", selection: $settings.targetLanguage) {
                ForEach(TargetLanguage.all) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 240, alignment: .leading)
            .disabled(activity.activeKind != nil)
        }
    }

    private var styleField: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text("预设风格")
                    .font(.body.weight(.medium))
                Text("自定义要求非空时暂不生效。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 148, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Picker("预设风格", selection: styleBinding) {
                    ForEach(TranslationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 240, alignment: .leading)
                .disabled(activity.activeKind != nil || preference.isCustomized)

                if preference.isCustomized {
                    Text("当前由自定义要求覆盖；清空后恢复此预设。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var customInstructionsField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("自定义要求")
                    .font(.subheadline.weight(.medium))

                Spacer()

                if preference.isCustomized {
                    Button("恢复预设") {
                        var updated = preference
                        updated.customInstructions = ""
                        settings.setPreference(
                            updated,
                            for: settings.targetLanguage
                        )
                    }
                    .buttonStyle(.link)
                    .disabled(activity.activeKind != nil)
                }
            }

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(
                                Color(nsColor: .separatorColor),
                                lineWidth: 1
                            )
                    }

                if preference.customInstructions.isEmpty {
                    Text("例如：保留技术术语，语气简洁，适合发送给同事…")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }

                TextEditor(text: customInstructionsBinding)
                    .font(.callout)
                    .scrollContentBackground(.hidden)
                    .padding(5)
                    .disabled(activity.activeKind != nil)
                    .accessibilityLabel("自定义翻译要求")
            }
            .frame(height: 96)

            HStack(alignment: .firstTextBaseline) {
                Text("非空时覆盖预设；格式保留与只输出译文等约束仍然有效。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Text(
                    "\(preference.customInstructions.count)/"
                        + "\(TranslationPreference.maximumCustomInstructionsLength)"
                )
                .font(.caption.monospacedDigit())
                .foregroundStyle(
                    preference.customInstructions.count
                        >= TranslationPreference.maximumCustomInstructionsLength
                        ? Color.orange
                        : Color.secondary
                )

                if preference.customInstructions.count
                    >= TranslationPreference.maximumCustomInstructionsLength
                {
                    Text("已达上限")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var preference: TranslationPreference {
        settings.preference(for: settings.targetLanguage)
    }

    private var styleBinding: Binding<TranslationStyle> {
        Binding(
            get: {
                settings.preference(for: settings.targetLanguage).style
            },
            set: { style in
                var updated = settings.preference(
                    for: settings.targetLanguage
                )
                updated.style = style
                settings.setPreference(
                    updated,
                    for: settings.targetLanguage
                )
            }
        )
    }

    private var customInstructionsBinding: Binding<String> {
        Binding(
            get: {
                settings.preference(
                    for: settings.targetLanguage
                ).customInstructions
            },
            set: { value in
                var updated = settings.preference(
                    for: settings.targetLanguage
                )
                updated.customInstructions = String(
                    value.prefix(
                        TranslationPreference.maximumCustomInstructionsLength
                    )
                )
                settings.setPreference(
                    updated,
                    for: settings.targetLanguage
                )
            }
        )
    }
}
