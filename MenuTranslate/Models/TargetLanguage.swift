import Foundation

struct TargetLanguage: Identifiable, Hashable {
    let id: String
    let displayName: String

    var isRightToLeft: Bool {
        id == "ar"
    }

    static let simplifiedChinese = TargetLanguage(id: "zh-Hans", displayName: "简体中文")

    static let all: [TargetLanguage] = [
        simplifiedChinese,
        TargetLanguage(id: "zh-Hant", displayName: "繁體中文"),
        TargetLanguage(id: "en", displayName: "English"),
        TargetLanguage(id: "ja", displayName: "日本語"),
        TargetLanguage(id: "ko", displayName: "한국어"),
        TargetLanguage(id: "fr", displayName: "Français"),
        TargetLanguage(id: "de", displayName: "Deutsch"),
        TargetLanguage(id: "es", displayName: "Español"),
        TargetLanguage(id: "pt", displayName: "Português"),
        TargetLanguage(id: "it", displayName: "Italiano"),
        TargetLanguage(id: "ru", displayName: "Русский"),
        TargetLanguage(id: "ar", displayName: "العربية"),
        TargetLanguage(id: "nl", displayName: "Nederlands"),
        TargetLanguage(id: "pl", displayName: "Polski"),
        TargetLanguage(id: "tr", displayName: "Türkçe"),
        TargetLanguage(id: "vi", displayName: "Tiếng Việt"),
        TargetLanguage(id: "th", displayName: "ไทย"),
        TargetLanguage(id: "id", displayName: "Bahasa Indonesia"),
    ]

    static func resolve(id: String?) -> TargetLanguage {
        all.first(where: { $0.id == id }) ?? simplifiedChinese
    }
}

