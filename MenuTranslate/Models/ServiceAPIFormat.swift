import Foundation

enum ServiceAPIFormat: String, CaseIterable, Identifiable, Codable {
    case openAIChat = "openai-chat"
    case openAIResponses = "openai-responses"
    case anthropicMessages = "anthropic-messages"
    case gemini = "gemini-generate-content"

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .openAIChat:
            return "OpenAI"
        case .openAIResponses:
            return "Responses"
        case .anthropicMessages:
            return "Anthropic"
        case .gemini:
            return "Gemini"
        }
    }

    var helpText: String {
        switch self {
        case .openAIChat:
            return "OpenAI Chat Completions，兼容大多数自定义网关"
        case .openAIResponses:
            return "OpenAI Responses API，请求路径以 /responses 结尾"
        case .anthropicMessages:
            return "Anthropic Messages API，请求路径以 /messages 结尾"
        case .gemini:
            return "Google Gemini generateContent，模型名称会写入请求路径"
        }
    }
}
