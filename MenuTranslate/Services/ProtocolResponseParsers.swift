import Foundation

enum TranslationResponseParser {
    static func parse(
        _ data: Data,
        format: ServiceAPIFormat
    ) throws -> String {
        switch format {
        case .openAIChat:
            return try OpenAIResponseParser.parse(data)
        case .openAIResponses:
            return try OpenAIResponsesResponseParser.parse(data)
        case .anthropicMessages:
            return try AnthropicResponseParser.parse(data)
        case .gemini:
            return try GeminiResponseParser.parse(data)
        }
    }
}

enum OpenAIResponsesResponseParser {
    static func parse(_ data: Data) throws -> String {
        let response: ResponsesResponse
        do {
            response = try JSONDecoder().decode(
                ResponsesResponse.self,
                from: data
            )
        } catch {
            throw TranslationResponseParserError.malformed
        }

        if let reason = response.incompleteDetails?.reason {
            switch reason {
            case "max_output_tokens":
                throw TranslationResponseParserError.truncated
            case "content_filter":
                throw TranslationResponseParserError.contentFiltered
            default:
                throw TranslationResponseParserError.truncated
            }
        }
        if response.status == "incomplete" {
            throw TranslationResponseParserError.truncated
        }
        if response.status == "failed" || response.status == "cancelled" {
            throw TranslationResponseParserError.malformed
        }

        var parts: [String] = []
        for item in response.output ?? [] {
            guard item.type == nil || item.type == "message" else {
                continue
            }
            for content in item.content ?? [] {
                if content.type == "refusal",
                   !(content.refusal ?? content.text ?? "").isEmpty {
                    throw TranslationResponseParserError.contentFiltered
                }
                guard content.type == nil
                    || content.type == "output_text"
                    || content.type == "text" else {
                    continue
                }
                if let text = content.text {
                    parts.append(text)
                }
            }
        }

        if parts.isEmpty, let outputText = response.outputText {
            parts.append(outputText)
        }

        let result = parts.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else {
            throw TranslationResponseParserError.empty
        }
        return result
    }

    private struct ResponsesResponse: Decodable {
        let status: String?
        let outputText: String?
        let output: [OutputItem]?
        let incompleteDetails: IncompleteDetails?

        enum CodingKeys: String, CodingKey {
            case status
            case outputText = "output_text"
            case output
            case incompleteDetails = "incomplete_details"
        }

        struct OutputItem: Decodable {
            let type: String?
            let content: [ContentPart]?
        }

        struct ContentPart: Decodable {
            let type: String?
            let text: String?
            let refusal: String?
        }

        struct IncompleteDetails: Decodable {
            let reason: String?
        }
    }
}

enum AnthropicResponseParser {
    static func parse(_ data: Data) throws -> String {
        let response: AnthropicResponse
        do {
            response = try JSONDecoder().decode(
                AnthropicResponse.self,
                from: data
            )
        } catch {
            throw TranslationResponseParserError.malformed
        }

        switch response.stopReason {
        case "max_tokens":
            throw TranslationResponseParserError.truncated
        case "refusal":
            throw TranslationResponseParserError.contentFiltered
        default:
            break
        }

        guard let blocks = response.content else {
            throw TranslationResponseParserError.malformed
        }

        var parts: [String] = []
        for block in blocks {
            switch block.type {
            case "refusal":
                throw TranslationResponseParserError.contentFiltered
            case "text", .none:
                if let text = block.text {
                    parts.append(text)
                }
            default:
                continue
            }
        }

        let result = parts.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else {
            throw TranslationResponseParserError.empty
        }
        return result
    }

    private struct AnthropicResponse: Decodable {
        let content: [Block]?
        let stopReason: String?

        enum CodingKeys: String, CodingKey {
            case content
            case stopReason = "stop_reason"
        }

        struct Block: Decodable {
            let type: String?
            let text: String?
        }
    }
}

enum GeminiResponseParser {
    static func parse(_ data: Data) throws -> String {
        let response: GeminiResponse
        do {
            response = try JSONDecoder().decode(
                GeminiResponse.self,
                from: data
            )
        } catch {
            throw TranslationResponseParserError.malformed
        }

        if let blockReason = response.promptFeedback?.blockReason,
           !blockReason.isEmpty {
            throw TranslationResponseParserError.contentFiltered
        }

        guard let candidate = response.candidates?.first else {
            throw TranslationResponseParserError.malformed
        }

        switch candidate.finishReason {
        case "MAX_TOKENS":
            throw TranslationResponseParserError.truncated
        case "SAFETY",
             "RECITATION",
             "BLOCKLIST",
             "PROHIBITED_CONTENT",
             "SPII",
             "IMAGE_SAFETY":
            throw TranslationResponseParserError.contentFiltered
        default:
            break
        }

        let parts = candidate.content?.parts?
            .filter { $0.thought != true }
            .compactMap(\.text)
            ?? []
        let result = parts.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else {
            throw TranslationResponseParserError.empty
        }
        return result
    }

    private struct GeminiResponse: Decodable {
        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?

        enum CodingKeys: String, CodingKey {
            case candidates
            case promptFeedback
        }

        struct Candidate: Decodable {
            let content: Content?
            let finishReason: String?

            enum CodingKeys: String, CodingKey {
                case content
                case finishReason
            }
        }

        struct Content: Decodable {
            let parts: [Part]?
        }

        struct Part: Decodable {
            let text: String?
            let thought: Bool?
        }

        struct PromptFeedback: Decodable {
            let blockReason: String?

            enum CodingKeys: String, CodingKey {
                case blockReason
            }
        }
    }
}
