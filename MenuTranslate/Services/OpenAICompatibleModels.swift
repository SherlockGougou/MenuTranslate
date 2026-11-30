import Foundation

struct ChatMessage: Codable, Equatable {
    let role: String
    let content: String
}

struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let stream: Bool
}

struct OpenAIResponsesRequest: Encodable {
    let model: String
    let instructions: String
    let input: String
    let store: Bool
}

struct AnthropicMessageRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [ChatMessage]

    enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case system
        case messages
    }
}

struct GeminiGenerateContentRequest: Encodable {
    let systemInstruction: GeminiContent
    let contents: [GeminiContent]

    struct GeminiContent: Encodable {
        let role: String?
        let parts: [GeminiPart]
    }

    struct GeminiPart: Encodable {
        let text: String
    }

    enum CodingKeys: String, CodingKey {
        case systemInstruction
        case contents
    }
}

struct ModelListResponse: Decodable {
    let data: [Model]

    struct Model: Decodable {
        let id: String
    }
}

struct GeminiModelListResponse: Decodable {
    let models: [Model]?

    struct Model: Decodable {
        let name: String
    }
}

struct ChatCompletionResponse: Decodable {
    let choices: [Choice]?

    struct Choice: Decodable {
        let message: ResponseMessage?
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case message
            case finishReason = "finish_reason"
        }
    }

    struct ResponseMessage: Decodable {
        let content: FlexibleContent?
    }

    enum FlexibleContent: Decodable {
        case text(String)
        case parts([ContentPart])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .text("")
            } else if let value = try? container.decode(String.self) {
                self = .text(value)
            } else if let value = try? container.decode([ContentPart].self) {
                self = .parts(value)
            } else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Unsupported message content"
                )
            }
        }

        var text: String {
            switch self {
            case .text(let value):
                return value
            case .parts(let parts):
                return parts.compactMap(\.text).joined()
            }
        }
    }

    struct ContentPart: Decodable {
        let type: String?
        let text: String?
    }
}

