import Foundation

enum EndpointValidationError: LocalizedError, Equatable {
    case emptyAddress
    case invalidAddress
    case unsupportedScheme
    case insecureRemoteHost
    case credentialsInURL
    case fragmentInURL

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
        case .fragmentInURL:
            return "API 地址不能包含片段"
        }
    }
}

struct ResolvedEndpoint: Equatable {
    let requestURL: URL
    let modelsURL: URL
    let normalizedAddress: String
    let originKey: String
}

enum EndpointResolver {
    static func resolve(_ rawAddress: String) throws -> ResolvedEndpoint {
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
        components.path = path

        guard let normalizedURL = components.url else {
            throw EndpointValidationError.invalidAddress
        }

        var requestComponents = components
        if !path.hasSuffix("/chat/completions") {
            requestComponents.path = path + "/chat/completions"
        }
        guard let requestURL = requestComponents.url else {
            throw EndpointValidationError.invalidAddress
        }

        var modelsComponents = components
        if path.hasSuffix("/chat/completions") {
            modelsComponents.path = String(
                path.dropLast("/chat/completions".count)
            ) + "/models"
        } else {
            modelsComponents.path = path + "/models"
        }
        guard let modelsURL = modelsComponents.url else {
            throw EndpointValidationError.invalidAddress
        }

        let effectivePort = components.port ?? (scheme == "https" ? 443 : 80)
        let normalizedHost = host
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let originHost = normalizedHost.contains(":") ? "[\(normalizedHost)]" : normalizedHost

        return ResolvedEndpoint(
            requestURL: requestURL,
            modelsURL: modelsURL,
            normalizedAddress: normalizedURL.absoluteString,
            originKey: "\(scheme)://\(originHost):\(effectivePort)"
        )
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

