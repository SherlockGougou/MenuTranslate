import Foundation

protocol UpdateChecking {
    func latestRelease() async throws -> AppRelease?
}

enum UpdateCheckError: LocalizedError, Equatable {
    case redirect
    case rateLimited
    case serverError(Int)
    case unhandledHTTP(Int)
    case offline
    case networkSecurity
    case timeout
    case cancelled
    case invalidResponse
    case responseTooLarge
    case invalidRelease

    var errorDescription: String? {
        switch self {
        case .redirect:
            return "更新检查发生重定向，已停止请求"
        case .rateLimited:
            return "GitHub 更新检查请求过于频繁，请稍后再试"
        case .serverError(let status):
            return "GitHub 更新服务暂时不可用（HTTP \(status)）"
        case .unhandledHTTP(let status):
            return "检查更新失败（HTTP \(status)）"
        case .offline:
            return "无法连接 GitHub 检查更新，请检查网络"
        case .networkSecurity:
            return "无法安全连接 GitHub 检查更新"
        case .timeout:
            return "检查更新超时，请稍后重试"
        case .cancelled:
            return "已取消检查更新"
        case .invalidResponse:
            return "GitHub 更新响应格式无法识别"
        case .responseTooLarge:
            return "GitHub 更新响应内容过大"
        case .invalidRelease:
            return "GitHub 最新版本的标签无法识别为语义版本"
        }
    }

    static func httpStatus(_ status: Int) -> UpdateCheckError {
        switch status {
        case 300..<400:
            return .redirect
        case 403, 429:
            return .rateLimited
        case 500..<600:
            return .serverError(status)
        default:
            return .unhandledHTTP(status)
        }
    }

    static func from(urlError: URLError) -> UpdateCheckError {
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut:
            return .timeout
        case .serverCertificateHasBadDate,
             .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid,
             .secureConnectionFailed:
            return .networkSecurity
        default:
            return .offline
        }
    }
}

struct GitHubUpdateService: UpdateChecking {
    typealias SessionFactory = (URLSessionConfiguration) -> URLSession

    private static let latestReleaseURL = URL(
        string: "https://api.github.com/repos/SherlockGougou/MenuTranslate/releases/latest"
    )!
    private static let timeout: TimeInterval = 15
    private static let maximumResponseBytes = 2 * 1024 * 1024

    private let appVersion: String
    private let sessionFactory: SessionFactory

    init(
        appVersion: String? = nil,
        sessionFactory: @escaping SessionFactory = { configuration in
            URLSession(
                configuration: configuration,
                delegate: UpdateNoRedirectSessionDelegate(),
                delegateQueue: nil
            )
        }
    ) {
        let version = appVersion?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        if let version, !version.isEmpty {
            self.appVersion = version
        } else {
            self.appVersion = Bundle.main.object(
                forInfoDictionaryKey: "CFBundleShortVersionString"
            ) as? String ?? "unknown"
        }
        self.sessionFactory = sessionFactory
    }

    func latestRelease() async throws -> AppRelease? {
        var request = URLRequest(url: Self.latestReleaseURL)
        request.httpMethod = "GET"
        request.timeoutInterval = Self.timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        request.setValue(
            "application/vnd.github+json",
            forHTTPHeaderField: "Accept"
        )
        request.setValue(
            "2022-11-28",
            forHTTPHeaderField: "X-GitHub-Api-Version"
        )
        request.setValue(
            "MenuTranslate/\(appVersion)",
            forHTTPHeaderField: "User-Agent"
        )

        let session = makeSession()
        defer {
            session.finishTasksAndInvalidate()
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw UpdateCheckError.from(urlError: error)
        } catch is CancellationError {
            throw UpdateCheckError.cancelled
        } catch {
            throw UpdateCheckError.offline
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateCheckError.invalidResponse
        }
        guard httpResponse.url == Self.latestReleaseURL else {
            throw UpdateCheckError.redirect
        }
        if httpResponse.statusCode == 404 {
            return nil
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw UpdateCheckError.httpStatus(httpResponse.statusCode)
        }
        if httpResponse.expectedContentLength > Int64(
            Self.maximumResponseBytes
        ) {
            throw UpdateCheckError.responseTooLarge
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw UpdateCheckError.responseTooLarge
        }
        guard let release = try? JSONDecoder().decode(
            GitHubReleasePayload.self,
            from: data
        ) else {
            throw UpdateCheckError.invalidResponse
        }
        guard !release.draft, !release.prerelease else {
            return nil
        }
        guard release.pageURL.scheme?.lowercased() == "https" else {
            throw UpdateCheckError.invalidResponse
        }

        let tagName = release.tagName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !tagName.isEmpty else {
            throw UpdateCheckError.invalidRelease
        }

        do {
            return try AppRelease(
                tagName: tagName,
                name: release.name,
                pageURL: release.pageURL,
                publishedAt: Self.parseDate(release.publishedAt)
            )
        } catch {
            throw UpdateCheckError.invalidRelease
        }
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.timeout
        configuration.timeoutIntervalForResource = Self.timeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.waitsForConnectivity = false
        return sessionFactory(configuration)
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else {
            return nil
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds,
        ]
        if let date = formatter.date(from: value) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}

private struct GitHubReleasePayload: Decodable {
    let tagName: String
    let name: String?
    let pageURL: URL
    let publishedAt: String?
    let draft: Bool
    let prerelease: Bool

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case pageURL = "html_url"
        case publishedAt = "published_at"
        case draft
        case prerelease
    }
}

private final class UpdateNoRedirectSessionDelegate:
    NSObject,
    URLSessionTaskDelegate
{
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
