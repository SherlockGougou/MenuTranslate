import Foundation

enum TranslationStyle: String, CaseIterable, Codable, Identifiable {
    case natural
    case formal
    case concise
    case technical

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .natural:
            return "自然"
        case .formal:
            return "正式"
        case .concise:
            return "简洁"
        case .technical:
            return "技术"
        }
    }

    var promptInstruction: String {
        switch self {
        case .natural:
            return """
            Style preference: Use fluent, idiomatic, natural wording. \
            Preserve meaning and tone without adding or omitting information.
            """
        case .formal:
            return """
            Style preference: Use a formal, professional register with \
            complete, polished sentence structure.
            """
        case .concise:
            return """
            Style preference: Use the most concise clear wording. Remove \
            redundancy without omitting facts.
            """
        case .technical:
            return """
            Style preference: Use precise technical terminology. Retain \
            source-language technical terms when translating them would be \
            ambiguous.
            """
        }
    }
}

struct TranslationPreference: Codable, Equatable {
    static let maximumCustomInstructionsLength = 1_000
    static let `default` = TranslationPreference()

    var style: TranslationStyle
    var customInstructions: String

    init(
        style: TranslationStyle = .natural,
        customInstructions: String = ""
    ) {
        self.style = style
        self.customInstructions = String(
            customInstructions.prefix(Self.maximumCustomInstructionsLength)
        )
    }

    var effectiveCustomInstructions: String? {
        let value = customInstructions.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return value.isEmpty ? nil : value
    }

    var isCustomized: Bool {
        effectiveCustomInstructions != nil
    }

    var displayName: String {
        isCustomized ? "自定义" : style.displayName
    }

    var normalized: TranslationPreference {
        TranslationPreference(
            style: style,
            customInstructions: customInstructions
        )
    }
}
