import XCTest
@testable import MenuTranslate

final class TranslationProtocolTests: XCTestCase {
    override func tearDown() {
        ProtocolMockURLProtocol.handler = nil
        super.tearDown()
    }

    func testResponsesRequestUsesInstructionsAndParsesOutputText() async throws {
        var capturedRequest: URLRequest?
        var capturedBody: Data?
        ProtocolMockURLProtocol.handler = { request in
            capturedRequest = request
            capturedBody = Self.bodyData(from: request)
            return (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: """
                    {"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"你好"}]}]}
                    """.data(using: .utf8)!
                ),
                """
                {"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"你好"}]}]}
                """.data(using: .utf8)!
            )
        }

        let result = try await makeService().translate(
            text: "hello",
            target: .simplifiedChinese,
            configuration: try configuration(format: .openAIResponses),
            apiKey: "unit" + "-token",
            timeout: 5
        )

        XCTAssertEqual(result, "你好")
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1/responses"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer " + ("unit" + "-token")
        )
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(capturedBody)
            ) as? [String: Any]
        )
        XCTAssertEqual(json["model"] as? String, "test-model")
        XCTAssertEqual(json["input"] as? String, "hello")
        XCTAssertEqual(json["store"] as? Bool, false)
        XCTAssertTrue(
            (json["instructions"] as? String)?.contains("translation engine")
                == true
        )
        XCTAssertNil(json["messages"])
    }

    func testAnthropicRequestUsesMessagesHeadersAndParsesText() async throws {
        var capturedRequest: URLRequest?
        var capturedBody: Data?
        ProtocolMockURLProtocol.handler = { request in
            capturedRequest = request
            capturedBody = Self.bodyData(from: request)
            let body = """
            {"content":[{"type":"thinking","thinking":"internal"},{"type":"text","text":"你好"}],"stop_reason":"end_turn"}
            """.data(using: .utf8)!
            return (
                Self.response(for: request, statusCode: 200, body: body),
                body
            )
        }

        let result = try await makeService().translate(
            text: "hello",
            target: .simplifiedChinese,
            configuration: try configuration(format: .anthropicMessages),
            apiKey: "unit" + "-token",
            timeout: 5
        )

        XCTAssertEqual(result, "你好")
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1/messages"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "x-api-key"),
            "unit" + "-token"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-version"),
            "2023-06-01"
        )
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(capturedBody)
            ) as? [String: Any]
        )
        XCTAssertEqual(json["model"] as? String, "test-model")
        XCTAssertEqual(json["max_tokens"] as? Int, 8_192)
        XCTAssertTrue(
            (json["system"] as? String)?.contains("translation engine")
                == true
        )
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["role"] as? String, "user")
        XCTAssertEqual(messages[0]["content"] as? String, "hello")
    }

    func testGeminiRequestUsesModelPathAndParsesTextParts() async throws {
        var capturedRequest: URLRequest?
        var capturedBody: Data?
        ProtocolMockURLProtocol.handler = { request in
            capturedRequest = request
            capturedBody = Self.bodyData(from: request)
            let body = """
            {"candidates":[{"content":{"parts":[{"text":"internal","thought":true},{"text":"你好"}]},"finishReason":"STOP"}]}
            """.data(using: .utf8)!
            return (
                Self.response(for: request, statusCode: 200, body: body),
                body
            )
        }

        let result = try await makeService().translate(
            text: "hello",
            target: .simplifiedChinese,
            configuration: try configuration(
                format: .gemini,
                model: "gemini-2.5-flash"
            ),
            apiKey: "unit" + "-token",
            timeout: 5
        )

        XCTAssertEqual(result, "你好")
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1beta/models/gemini-2.5-flash:generateContent"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "x-goog-api-key"),
            "unit" + "-token"
        )
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(capturedBody)
            ) as? [String: Any]
        )
        let systemInstruction = try XCTUnwrap(
            json["systemInstruction"] as? [String: Any]
        )
        let systemParts = try XCTUnwrap(
            systemInstruction["parts"] as? [[String: Any]]
        )
        XCTAssertTrue(
            (systemParts.first?["text"] as? String)?
                .contains("translation engine") == true
        )
        let contents = try XCTUnwrap(json["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.first?["role"] as? String, "user")
    }

    func testGeminiModelListStripsModelsPrefix() async throws {
        var capturedRequest: URLRequest?
        ProtocolMockURLProtocol.handler = { request in
            capturedRequest = request
            let body = """
            {"models":[
              {"name":"models/gemini-2.5-pro"},
              {"name":"models/gemini-2.5-flash"},
              {"name":"models/gemini-2.5-pro"}
            ]}
            """.data(using: .utf8)!
            return (
                Self.response(for: request, statusCode: 200, body: body),
                body
            )
        }

        let models = try await makeService().listModels(
            address: "https://api.example.com/v1beta",
            format: .gemini,
            apiKey: "unit" + "-token"
        )

        XCTAssertEqual(models, ["gemini-2.5-flash", "gemini-2.5-pro"])
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1beta/models"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "x-goog-api-key"),
            "unit" + "-token"
        )
    }

    func testAnthropicModelListUsesProtocolHeaders() async throws {
        var capturedRequest: URLRequest?
        ProtocolMockURLProtocol.handler = { request in
            capturedRequest = request
            let body = #"{"data":[{"id":"claude-sonnet-4-5"}]}"#
                .data(using: .utf8)!
            return (
                Self.response(for: request, statusCode: 200, body: body),
                body
            )
        }

        let models = try await makeService().listModels(
            address: "https://api.example.com/v1",
            format: .anthropicMessages,
            apiKey: "unit" + "-token"
        )

        XCTAssertEqual(models, ["claude-sonnet-4-5"])
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "x-api-key"),
            "unit" + "-token"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-version"),
            "2023-06-01"
        )
    }

    private func makeService() -> RemoteTranslationService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProtocolMockURLProtocol.self]
        return RemoteTranslationService { _ in
            URLSession(configuration: configuration)
        }
    }

    private func configuration(
        format: ServiceAPIFormat,
        model: String = "test-model"
    ) throws -> ServiceConfiguration {
        let address = format == .gemini
            ? "https://api.example.com/v1beta"
            : "https://api.example.com/v1"
        let resolved = try EndpointResolver.resolve(
            address,
            format: format
        )
        return ServiceConfiguration(
            address: resolved.normalizedAddress,
            model: model,
            originKey: resolved.originKey,
            format: format
        )
    }

    private static func response(
        for request: URLRequest,
        statusCode: Int,
        body: Data
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url!,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
    }

    private static func bodyData(from request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return nil
        }

        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else {
                break
            }
            data.append(contentsOf: buffer[0..<count])
        }
        return data.isEmpty ? nil : data
    }
}

final class ProtocolResponseParserTests: XCTestCase {
    func testResponsesIncompleteMaxTokensIsTruncated() {
        let data = Data(
            """
            {"status":"incomplete","incomplete_details":{"reason":"max_output_tokens"},"output":[]}
            """.utf8
        )

        XCTAssertThrowsError(
            try OpenAIResponsesResponseParser.parse(data)
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                .truncated
            )
        }
    }

    func testResponsesRefusalIsContentFiltered() {
        let data = Data(
            """
            {"status":"completed","output":[{"type":"message","content":[{"type":"refusal","refusal":"blocked"}]}]}
            """.utf8
        )

        XCTAssertThrowsError(
            try OpenAIResponsesResponseParser.parse(data)
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                .contentFiltered
            )
        }
    }

    func testAnthropicMaxTokensIsTruncated() {
        let data = Data(
            """
            {"content":[{"type":"text","text":"partial"}],"stop_reason":"max_tokens"}
            """.utf8
        )

        XCTAssertThrowsError(
            try AnthropicResponseParser.parse(data)
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                .truncated
            )
        }
    }

    func testGeminiSafetyBlockIsContentFiltered() {
        let data = Data(
            """
            {"candidates":[{"content":{"parts":[]},"finishReason":"SAFETY"}]}
            """.utf8
        )

        XCTAssertThrowsError(
            try GeminiResponseParser.parse(data)
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                .contentFiltered
            )
        }
    }

    func testGeminiEmptyTextIsRejected() {
        let data = Data(
            """
            {"candidates":[{"content":{"parts":[{"text":"   "}]},"finishReason":"STOP"}]}
            """.utf8
        )

        XCTAssertThrowsError(
            try GeminiResponseParser.parse(data)
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                .empty
            )
        }
    }
}

private final class ProtocolMockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.unknown)
            )
            return
        }
        let (response, data) = handler(request)
        client?.urlProtocol(
            self,
            didReceive: response,
            cacheStoragePolicy: .notAllowed
        )
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
