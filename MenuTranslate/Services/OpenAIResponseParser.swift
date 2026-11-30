import Foundation

enum TranslationResponseParserError: Error, Equatable {
    case malformed
    case empty
    case truncated
    case contentFiltered
}

enum OpenAIResponseParser {
    static func parse(_ data: Data) throws -> String {
        let response: ChatCompletionResponse
        do {
            response = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        } catch {
            throw TranslationResponseParserError.malformed
        }

        guard let choice = response.choices?.first,
              let content = choice.message?.content else {
            throw TranslationResponseParserError.malformed
        }

        switch choice.finishReason {
        case "length", "max_tokens":
            throw TranslationResponseParserError.truncated
        case "content_filter":
            throw TranslationResponseParserError.contentFiltered
        default:
            break
        }

        let result = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else {
            throw TranslationResponseParserError.empty
        }
        return result
    }
}

