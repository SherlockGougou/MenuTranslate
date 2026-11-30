import Foundation

enum ServiceEndpointPreset: String, CaseIterable, Identifiable {
    case openAI
    case glm
    case deepSeek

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
        }
    }
}
