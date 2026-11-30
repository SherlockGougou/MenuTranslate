import Foundation

enum ServiceEndpointPreset: String, CaseIterable, Identifiable {
    case deepSeek
    case glm
    case openAI
    case anthropic
    case gemini

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .openAI:
            return "OpenAI"
        case .glm:
            return "GLM"
        case .deepSeek:
            return "DeepSeek"
        case .anthropic:
            return "Anthropic"
        case .gemini:
            return "Gemini"
        }
    }

    var address: String {
        switch self {
        case .openAI:
            return "https://api.openai.com/v1"
        case .glm:
            return "https://open.bigmodel.cn/api/paas/v4"
        case .deepSeek:
            return "https://api.deepseek.com"
        case .anthropic:
            return "https://api.anthropic.com/v1"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta"
        }
    }

    var format: ServiceAPIFormat {
        switch self {
        case .openAI, .glm, .deepSeek:
            return .openAIChat
        case .anthropic:
            return .anthropicMessages
        case .gemini:
            return .gemini
        }
    }
}
