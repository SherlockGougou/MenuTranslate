import Foundation

enum EndpointValidationError: LocalizedError, Equatable {
    case emptyAddress
    case invalidAddress
    case unsupportedScheme
    case insecureRemoteHost
    case credentialsInURL
    case credentialsInQuery
    case fragmentInURL
    case invalidModel

    var errorDescription: String? {
        switch self {
        case .emptyAddress:
            return "请填写 API 地址"
        case .invalidAddress:
            return "API 地址格式不正确"
        case .unsupportedScheme:
            return "API 地址必须使用 HTTPS，或使用本机回环 HTTP"
        case .insecureRemoteHost:
            return "远程 API 地址必须使用 HTTPS"
        case .credentialsInURL:
            return "API 地址不能包含用户名或密码，请使用 API Key 字段"
        case .credentialsInQuery:
            return "API 地址不能包含密钥参数，请使用 API Key 字段"
        case .fragmentInURL:
            return "API 地址不能包含片段"
        case .invalidModel:
            return "模型名称无法写入请求地址"
        }
    }
}

struct ResolvedEndpoint: Equatable {
    let format: ServiceAPIFormat
    let baseURL: URL
    let modelsURL: URL
    let normalizedAddress: String
    let originKey: String

    func translationURL(model: String) throws -> URL {
        guard var components = URLComponents(
            url: baseURL,
            resolvingAgainstBaseURL: false
        ) else {
            throw EndpointValidationError.invalidAddress
        }

        switch format {
        case .openAIChat:
            components.path = components.path + "/chat/completions"
        case .openAIResponses:
            components.path = components.path + "/responses"
        case .anthropicMessages:
            components.path = components.path + "/messages"
        case .gemini:
            let trimmedModel = model.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !trimmedModel.isEmpty,
                  let encodedModel = trimmedModel.addingPercentEncoding(
                    withAllowedCharacters: Self.modelPathCharacters
                  ) else {
                throw EndpointValidationError.invalidModel
            }
            components.percentEncodedPath = components.percentEncodedPath
                + "/models/"
                + encodedModel
                + ":generateContent"
        }

        guard let url = components.url else {
            throw EndpointValidationError.invalidAddress
        }
        return url
    }

    private static let modelPathCharacters: CharacterSet = {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return allowed
    }()
}

enum EndpointResolver {
    static func resolve(
        _ rawAddress: String,
        format: ServiceAPIFormat = .openAIChat
    ) throws -> ResolvedEndpoint {
        let trimmed = rawAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw EndpointValidationError.emptyAddress
        }
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty else {
            throw EndpointValidationError.invalidAddress
        }
        guard scheme == "https" || scheme == "http" else {
            throw EndpointValidationError.unsupportedScheme
        }
        guard components.user == nil, components.password == nil else {
            throw EndpointValidationError.credentialsInURL
        }
        guard components.fragment == nil else {
            throw EndpointValidationError.fragmentInURL
        }
        if components.queryItems?.contains(where: isCredentialQueryItem) == true {
            throw EndpointValidationError.credentialsInQuery
        }
        if scheme == "http", !isLoopbackHost(host) {
            throw EndpointValidationError.insecureRemoteHost
        }

        components.scheme = scheme
        var path = components.path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        if path == "/" {
            path = ""
        }
        if format == .gemini {
            path = geminiBasePath(from: path)
        } else {
            path = basePathByRemovingEndpointSuffix(from: path)
        }
        components.path = path

        guard let baseURL = components.url else {
            throw EndpointValidationError.invalidAddress
        }

        var modelsComponents = components
        modelsComponents.path = path + "/models"
        guard let modelsURL = modelsComponents.url else {
            throw EndpointValidationError.invalidAddress
        }

        let effectivePort = components.port ?? (scheme == "https" ? 443 : 80)
        let normalizedHost = host
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let originHost = normalizedHost.contains(":") ? "[\(normalizedHost)]" : normalizedHost

        return ResolvedEndpoint(
            format: format,
            baseURL: baseURL,
            modelsURL: modelsURL,
            normalizedAddress: baseURL.absoluteString,
            originKey: "\(scheme)://\(originHost):\(effectivePort)"
        )
    }

    private static func basePathByRemovingEndpointSuffix(
        from path: String
    ) -> String {
        for suffix in ["/chat/completions", "/responses", "/messages"]
        where path.hasSuffix(suffix) {
            var result = String(path.dropLast(suffix.count))
            if result == "/" {
                result = ""
            }
            return result
        }
        return path
    }

    private static func geminiBasePath(from path: String) -> String {
        var result = path
        if let range = result.range(of: "/models/", options: .backwards) {
            result = String(result[..<range.lowerBound])
        } else if result.hasSuffix("/models") {
            result = String(result.dropLast("/models".count))
        } else if result.hasSuffix(":generateContent"),
                  let range = result.range(of: "/", options: .backwards) {
            result = String(result[..<range.lowerBound])
        }
        while result.count > 1, result.hasSuffix("/") {
            result.removeLast()
        }
        return result == "/" ? "" : result
    }

    private static func isCredentialQueryItem(_ item: URLQueryItem) -> Bool {
        let name = item.name.lowercased()
        guard ["key", "api_key", "api-key", "access_token"].contains(name) else {
            return false
        }
        return !(item.value ?? "").isEmpty
    }

    static func isLoopbackHost(_ host: String) -> Bool {
        let normalized = host
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return normalized == "localhost"
            || normalized == "127.0.0.1"
            || normalized == "::1"
    }
}

