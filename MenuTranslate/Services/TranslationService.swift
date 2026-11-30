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
}

struct OpenAICompatibleService: TranslationServicing {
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
        let resolved: ResolvedEndpoint
        do {
            resolved = try EndpointResolver.resolve(configuration.address)
        } catch {
            throw TranslationError.invalidConfiguration(
                error.localizedDescription
            )
        }

        var request = URLRequest(url: resolved.requestURL)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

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

        let session = makeSession(timeout: timeout)
        defer {
            session.finishTasksAndInvalidate()
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw TranslationError.from(urlError: error)
        } catch is CancellationError {
            throw TranslationError.cancelled
        } catch {
            throw TranslationError.offline
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranslationError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw TranslationError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw TranslationError.responseTooLarge
        }

        do {
            return try OpenAIResponseParser.parse(data)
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
        apiKey: String?
    ) async throws -> [String] {
        let resolved: ResolvedEndpoint
        do {
            resolved = try EndpointResolver.resolve(address)
        } catch {
            throw ModelListError.invalidConfiguration(error.localizedDescription)
        }

        var request = URLRequest(url: resolved.modelsURL)
        request.httpMethod = "GET"
        request.timeoutInterval = Self.modelListTimeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let session = makeSession(timeout: Self.modelListTimeout)
        defer {
            session.finishTasksAndInvalidate()
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw ModelListError.from(urlError: error)
        } catch is CancellationError {
            throw ModelListError.cancelled
        } catch {
            throw ModelListError.offline
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ModelListError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ModelListError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw ModelListError.responseTooLarge
        }

        let responsePayload: ModelListResponse
        do {
            responsePayload = try JSONDecoder().decode(
                ModelListResponse.self,
                from: data
            )
        } catch {
            throw ModelListError.invalidResponse
        }

        var seen = Set<String>()
        let modelIDs = responsePayload.data.compactMap { model -> String? in
            let identifier = model.id.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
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

