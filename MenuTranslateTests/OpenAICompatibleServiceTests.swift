import XCTest
@testable import MenuTranslate

final class RemoteTranslationServiceTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    func testSuccessfulRequestBuildsOpenAICompatiblePayload() async throws {
        let apiKey = "unit" + "-test-token"
        var capturedRequest: URLRequest?
        var capturedBody: Data?
        MockURLProtocol.handler = { request in
            capturedRequest = request
            capturedBody = Self.bodyData(from: request)
            return (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: """
                    {"choices":[{"message":{"content":"你好"},"finish_reason":"stop"}]}
                    """.data(using: .utf8)!
                ),
                """
                {"choices":[{"message":{"content":"你好"},"finish_reason":"stop"}]}
                """.data(using: .utf8)!
            )
        }

        let service = makeService()
        let preference = TranslationPreference(
            style: .technical,
            customInstructions: "Use short labels."
        )
        let result = try await service.translate(
            text: "hello",
            target: .simplifiedChinese,
            preference: preference,
            configuration: try configuration(),
            apiKey: apiKey,
            timeout: 5
        )

        XCTAssertEqual(result, "你好")
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1/chat/completions"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer " + apiKey
        )

        let body = try XCTUnwrap(capturedBody)
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: body) as? [String: Any]
        )
        XCTAssertEqual(json["model"] as? String, "test-model")
        XCTAssertEqual(json["stream"] as? Bool, false)
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertTrue(
            (messages[0]["content"] as? String)?
                .contains("Use short labels.") == true
        )
        XCTAssertEqual(messages[1]["content"] as? String, "hello")
    }

    func testHTTPStatusErrorMapping() async throws {
        MockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 401, body: Data()),
                Data()
            )
        }

        do {
            _ = try await makeService().translate(
                text: "hello",
                target: .simplifiedChinese,
                configuration: try configuration(),
                apiKey: "bad-key",
                timeout: 5
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(error as? TranslationError, .unauthorized(401))
        }
    }

    func testRedirectResponseIsNotTreatedAsTranslation() async throws {
        MockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 302, body: Data()),
                Data()
            )
        }

        do {
            _ = try await makeService().translate(
                text: "hello",
                target: .simplifiedChinese,
                configuration: try configuration(),
                apiKey: nil,
                timeout: 5
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(error as? TranslationError, .redirect)
        }
    }

    func testMalformedBodyMapsToInvalidResponse() async throws {
        MockURLProtocol.handler = { request in
            (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: Data("not-json".utf8)
                ),
                Data("not-json".utf8)
            )
        }

        do {
            _ = try await makeService().translate(
                text: "hello",
                target: .simplifiedChinese,
                configuration: try configuration(),
                apiKey: nil,
                timeout: 5
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(error as? TranslationError, .invalidResponse)
        }
    }

    func testConnectionUsesDefaultNaturalPreference() async throws {
        var capturedBody: Data?
        MockURLProtocol.handler = { request in
            capturedBody = Self.bodyData(from: request)
            let body = """
            {"choices":[{"message":{"content":"你好"},"finish_reason":"stop"}]}
            """.data(using: .utf8)!
            return (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: body
                ),
                body
            )
        }

        try await makeService().testConnection(
            configuration: try configuration(),
            apiKey: nil
        )

        let body = try XCTUnwrap(capturedBody)
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: body) as? [String: Any]
        )
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        let systemPrompt = try XCTUnwrap(
            messages.first?["content"] as? String
        )
        XCTAssertTrue(
            systemPrompt.contains(TranslationStyle.natural.promptInstruction)
        )
        XCTAssertFalse(
            systemPrompt.contains("<user_translation_preference>")
        )
    }

    func testModelListUsesGETAndReturnsSortedUniqueIDs() async throws {
        let apiKey = "unit" + "-test-token"
        var capturedRequest: URLRequest?
        MockURLProtocol.handler = { request in
            capturedRequest = request
            let body = """
            {"object":"list","data":[
              {"id":"model-b"},
              {"id":"model-a"},
              {"id":"model-b"},
              {"id":"  "}
            ]}
            """.data(using: .utf8)!
            return (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: body
                ),
                body
            )
        }

        let models = try await makeService().listModels(
            address: "https://api.example.com/v1/chat/completions",
            apiKey: apiKey
        )

        XCTAssertEqual(models, ["model-a", "model-b"])
        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.example.com/v1/models"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer " + apiKey
        )
    }

    func testModelListHTTPStatusErrorMapping() async throws {
        MockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 401, body: Data()),
                Data()
            )
        }

        do {
            _ = try await makeService().listModels(
                address: "https://api.example.com/v1",
                apiKey: "bad-key"
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(
                error as? ModelListError,
                .unauthorized(401)
            )
        }
    }

    func testUnsupportedModelListEndpointIsMapped() async throws {
        MockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 404, body: Data()),
                Data()
            )
        }

        do {
            _ = try await makeService().listModels(
                address: "https://api.example.com/v1",
                apiKey: nil
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(
                error as? ModelListError,
                .unsupportedEndpoint
            )
        }
    }

    func testEmptyModelListIsRejected() async throws {
        MockURLProtocol.handler = { request in
            let body = Data("{\"data\":[]}".utf8)
            return (
                Self.response(
                    for: request,
                    statusCode: 200,
                    body: body
                ),
                body
            )
        }

        do {
            _ = try await makeService().listModels(
                address: "https://api.example.com/v1",
                apiKey: nil
            )
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertEqual(error as? ModelListError, .emptyList)
        }
    }

    private func makeService() -> RemoteTranslationService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return RemoteTranslationService { _ in
            URLSession(configuration: configuration)
        }
    }

    private func configuration(
        format: ServiceAPIFormat = .openAIChat
    ) throws -> ServiceConfiguration {
        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1",
            format: format
        )
        return ServiceConfiguration(
            address: resolved.normalizedAddress,
            model: "test-model",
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

private final class MockURLProtocol: URLProtocol {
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

