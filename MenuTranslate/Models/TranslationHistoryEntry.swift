import Foundation

struct TranslationHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let sourceText: String
    let translatedText: String
    let targetLanguageID: String
    let createdAt: Date

    var targetLanguage: TargetLanguage {
        TargetLanguage.resolve(id: targetLanguageID)
    }
}
