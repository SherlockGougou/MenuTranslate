import Foundation

protocol TranslationServicing {
    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String

    func testConnection(
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws

    func listModels(
        address: String,
        format: ServiceAPIFormat,
        apiKey: String?
    ) async throws -> [String]
}

extension TranslationServicing {
    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws -> String {
        try await translate(
            text: text,
            target: target,
            preference: preference,
            configuration: configuration,
            apiKey: apiKey,
            timeout: 30
        )
    }

    func translate(
        text: String,
        target: TargetLanguage,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String {
        try await translate(
            text: text,
            target: target,
            preference: .default,
            configuration: configuration,
            apiKey: apiKey,
            timeout: timeout
        )
    }

    func listModels(
        address: String,
        apiKey: String?
    ) async throws -> [String] {
        try await listModels(
            address: address,
            format: .openAIChat,
            apiKey: apiKey
        )
    }
}

struct RemoteTranslationService: TranslationServicing {
    private static let maximumResponseBytes = 2 * 1024 * 1024
    private static let modelListTimeout: TimeInterval = 15
    typealias SessionFactory = (URLSessionConfiguration) -> URLSession

    private let sessionFactory: SessionFactory

    init(
        sessionFactory: @escaping SessionFactory = { configuration in
            URLSession(
                configuration: configuration,
                delegate: NoRedirectSessionDelegate(),
                delegateQueue: nil
            )
        }
    ) {
        self.sessionFactory = sessionFactory
    }

    func translate(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) async throws -> String {
        let request: URLRequest
        do {
            request = try makeTranslationRequest(
                text: text,
                target: target,
                preference: preference,
                configuration: configuration,
                apiKey: apiKey,
                timeout: timeout
            )
        } catch {
            throw TranslationError.invalidConfiguration(
                error.localizedDescription
            )
        }

        let data: Data
        let httpResponse: HTTPURLResponse
        do {
            (data, httpResponse) = try await perform(
                request,
                timeout: timeout
            )
        } catch TransportError.url(let error) {
            throw TranslationError.from(urlError: error)
        } catch TransportError.cancelled {
            throw TranslationError.cancelled
        } catch TransportError.invalidResponse {
            throw TranslationError.invalidResponse
        } catch TransportError.other {
            throw TranslationError.offline
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw TranslationError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw TranslationError.responseTooLarge
        }

        do {
            return try TranslationResponseParser.parse(
                data,
                format: configuration.format
            )
        } catch TranslationResponseParserError.empty {
            throw TranslationError.emptyResponse
        } catch TranslationResponseParserError.truncated {
            throw TranslationError.truncated
        } catch TranslationResponseParserError.contentFiltered {
            throw TranslationError.contentFiltered
        } catch {
            throw TranslationError.invalidResponse
        }
    }

    func testConnection(
        configuration: ServiceConfiguration,
        apiKey: String?
    ) async throws {
        _ = try await translate(
            text: "Hello",
            target: .simplifiedChinese,
            preference: .default,
            configuration: configuration,
            apiKey: apiKey,
            timeout: 15
        )
    }

    func listModels(
        address: String,
        format: ServiceAPIFormat,
        apiKey: String?
    ) async throws -> [String] {
        let resolved: ResolvedEndpoint
        do {
            resolved = try EndpointResolver.resolve(
                address,
                format: format
            )
        } catch {
            throw ModelListError.invalidConfiguration(error.localizedDescription)
        }

        var request = URLRequest(url: resolved.modelsURL)
        request.httpMethod = "GET"
        request.timeoutInterval = Self.modelListTimeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthorizationHeaders(
            to: &request,
            format: format,
            apiKey: apiKey
        )

        let data: Data
        let httpResponse: HTTPURLResponse
        do {
            (data, httpResponse) = try await perform(
                request,
                timeout: Self.modelListTimeout
            )
        } catch TransportError.url(let error) {
            throw ModelListError.from(urlError: error)
        } catch TransportError.cancelled {
            throw ModelListError.cancelled
        } catch TransportError.invalidResponse {
            throw ModelListError.invalidResponse
        } catch TransportError.other {
            throw ModelListError.offline
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ModelListError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw ModelListError.responseTooLarge
        }

        let rawIdentifiers: [String]
        switch format {
        case .gemini:
            let responsePayload: GeminiModelListResponse
            do {
                responsePayload = try JSONDecoder().decode(
                    GeminiModelListResponse.self,
                    from: data
                )
            } catch {
                throw ModelListError.invalidResponse
            }
            guard let models = responsePayload.models else {
                throw ModelListError.invalidResponse
            }
            rawIdentifiers = models.map(\.name)
        case .openAIChat, .openAIResponses, .anthropicMessages:
            let responsePayload: ModelListResponse
            do {
                responsePayload = try JSONDecoder().decode(
                    ModelListResponse.self,
                    from: data
                )
            } catch {
                throw ModelListError.invalidResponse
            }
            rawIdentifiers = responsePayload.data.map(\.id)
        }

        var seen = Set<String>()
        let modelIDs = rawIdentifiers.compactMap { rawIdentifier -> String? in
            var identifier = rawIdentifier.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            if format == .gemini, identifier.hasPrefix("models/") {
                identifier.removeFirst("models/".count)
            }
            guard !identifier.isEmpty, seen.insert(identifier).inserted else {
                return nil
            }
            return identifier
        }.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }

        guard !modelIDs.isEmpty else {
            throw ModelListError.emptyList
        }
        return modelIDs
    }

    private func makeTranslationRequest(
        text: String,
        target: TargetLanguage,
        preference: TranslationPreference,
        configuration: ServiceConfiguration,
        apiKey: String?,
        timeout: TimeInterval
    ) throws -> URLRequest {
        let resolved = try EndpointResolver.resolve(
            configuration.address,
            format: configuration.format
        )
        let url = try resolved.translationURL(model: configuration.model)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthorizationHeaders(
            to: &request,
            format: configuration.format,
            apiKey: apiKey
        )

        let systemPrompt = TranslationPromptBuilder.systemPrompt(
            target: target,
            preference: preference
        )
        switch configuration.format {
        case .openAIChat:
            let payload = ChatCompletionRequest(
                model: configuration.model,
                messages: TranslationPromptBuilder.messages(
                    text: text,
                    target: target,
                    preference: preference
                ),
                stream: false
            )
            request.httpBody = try JSONEncoder().encode(payload)
        case .openAIResponses:
            let payload = OpenAIResponsesRequest(
                model: configuration.model,
                instructions: systemPrompt,
                input: text,
                store: false
            )
            request.httpBody = try JSONEncoder().encode(payload)
        case .anthropicMessages:
            let payload = AnthropicMessageRequest(
                model: configuration.model,
                maxTokens: 8_192,
                system: systemPrompt,
                messages: [ChatMessage(role: "user", content: text)]
            )
            request.httpBody = try JSONEncoder().encode(payload)
        case .gemini:
            let payload = GeminiGenerateContentRequest(
                systemInstruction: .init(
                    role: nil,
                    parts: [.init(text: systemPrompt)]
                ),
                contents: [
                    .init(role: "user", parts: [.init(text: text)]),
                ]
            )
            request.httpBody = try JSONEncoder().encode(payload)
        }
        return request
    }

    private func applyAuthorizationHeaders(
        to request: inout URLRequest,
        format: ServiceAPIFormat,
        apiKey: String?
    ) {
        if format == .anthropicMessages {
            request.setValue(
                "2023-06-01",
                forHTTPHeaderField: "anthropic-version"
            )
        }
        guard let apiKey, !apiKey.isEmpty else {
            return
        }

        switch format {
        case .openAIChat, .openAIResponses:
            request.setValue(
                "Bearer \(apiKey)",
                forHTTPHeaderField: "Authorization"
            )
        case .anthropicMessages:
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue(
                "Bearer \(apiKey)",
                forHTTPHeaderField: "Authorization"
            )
        case .gemini:
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        }
    }

    private func perform(
        _ request: URLRequest,
        timeout: TimeInterval
    ) async throws -> (Data, HTTPURLResponse) {
        let session = makeSession(timeout: timeout)
        defer {
            session.finishTasksAndInvalidate()
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw TransportError.invalidResponse
            }
            return (data, httpResponse)
        } catch let error as URLError {
            throw TransportError.url(error)
        } catch is CancellationError {
            throw TransportError.cancelled
        } catch let error as TransportError {
            throw error
        } catch {
            throw TransportError.other
        }
    }

    private func makeSession(timeout: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.waitsForConnectivity = false
        return sessionFactory(configuration)
    }

    private enum TransportError: Error {
        case url(URLError)
        case cancelled
        case invalidResponse
        case other
    }
}

private final class NoRedirectSessionDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

