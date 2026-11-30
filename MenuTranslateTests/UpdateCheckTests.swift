import XCTest
@testable import MenuTranslate

@MainActor
final class UpdateCheckTests: XCTestCase {
    override func tearDown() {
        UpdateMockURLProtocol.handler = nil
        super.tearDown()
    }

    func testSemanticVersionsCompareNewerEqualOlderAndPrerelease() throws {
        let newer = try SemanticVersion("v1.2.4")
        let current = try SemanticVersion("1.2.3")
        let older = try SemanticVersion("1.2.2")
        let betaOne = try SemanticVersion("1.2.3-beta.1")
        let betaTwo = try SemanticVersion("1.2.3-beta.2")
        let release = try AppRelease(
            tagName: "v1.2.3-beta.1",
            pageURL: AppLinks.releasesURL
        )

        XCTAssertGreaterThan(newer, current)
        XCTAssertLessThan(older, current)
        XCTAssertEqual(current, try SemanticVersion("v1.2.3"))
        XCTAssertLessThan(betaOne, current)
        XCTAssertLessThan(betaOne, betaTwo)
        XCTAssertEqual(release.version, "1.2.3-beta.1")
        XCTAssertEqual(release.tagName, "v1.2.3-beta.1")
    }

    func testGitHubReleaseJSONParsesAndBuildsRequest() async throws {
        var capturedRequest: URLRequest?
        UpdateMockURLProtocol.handler = { request in
            capturedRequest = request
            let body = Self.releaseJSON()
            return (
                Self.response(for: request, statusCode: 200),
                body
            )
        }

        let latest = try await makeService().latestRelease()
        let release = try XCTUnwrap(latest)
        let expectedDate = ISO8601DateFormatter().date(
            from: "2026-11-28T03:00:00Z"
        )

        XCTAssertEqual(release.version, "0.2.0")
        XCTAssertEqual(release.tagName, "v0.2.0")
        XCTAssertEqual(release.name, "MenuTranslate 0.2.0")
        XCTAssertEqual(
            release.pageURL.absoluteString,
            "https://github.com/SherlockGougou/MenuTranslate/releases/tag/v0.2.0"
        )
        XCTAssertEqual(release.publishedAt, expectedDate)

        let request = try XCTUnwrap(capturedRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://api.github.com/repos/SherlockGougou/MenuTranslate/releases/latest"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Accept"),
            "application/vnd.github+json"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "X-GitHub-Api-Version"),
            "2022-11-28"
        )
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "User-Agent"),
            "MenuTranslate/0.1.0"
        )
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.httpBody)
    }

    func testDraftAndPrereleaseReleasesAreIgnored() async throws {
        let flags = [
            (draft: true, prerelease: false),
            (draft: false, prerelease: true),
        ]

        for flag in flags {
            UpdateMockURLProtocol.handler = { request in
                (
                    Self.response(for: request, statusCode: 200),
                    Self.releaseJSON(
                        draft: flag.draft,
                        prerelease: flag.prerelease
                    )
                )
            }

            let latest = try await makeService().latestRelease()
            XCTAssertNil(latest)
        }
    }

    func testMissingReleaseReturnsNil() async throws {
        UpdateMockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 404),
                Data()
            )
        }

        let latest = try await makeService().latestRelease()

        XCTAssertNil(latest)
    }

    func testRateLimitHasClearLocalizedError() async throws {
        UpdateMockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 403),
                Data()
            )
        }

        do {
            _ = try await makeService().latestRelease()
            XCTFail("Expected rate limit failure")
        } catch {
            XCTAssertEqual(error as? UpdateCheckError, .rateLimited)
            XCTAssertEqual(
                error.localizedDescription,
                "GitHub 更新检查请求过于频繁，请稍后再试"
            )
        }
    }

    func testInvalidJSONHasLocalizedError() async throws {
        UpdateMockURLProtocol.handler = { request in
            (
                Self.response(for: request, statusCode: 200),
                Data("not-json".utf8)
            )
        }

        do {
            _ = try await makeService().latestRelease()
            XCTFail("Expected invalid response failure")
        } catch {
            XCTAssertEqual(error as? UpdateCheckError, .invalidResponse)
            XCTAssertEqual(
                error.localizedDescription,
                "GitHub 更新响应格式无法识别"
            )
        }
    }

    func testControllerReportsUpdateAvailable() async throws {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.2.0")
        environment.service.result = .success(release)

        environment.controller.check()
        await waitUntil {
            environment.controller.status == .updateAvailable(release)
        }

        XCTAssertFalse(environment.controller.isChecking)
    }

    func testControllerReportsUpToDate() async throws {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.1.0")
        environment.service.result = .success(release)

        environment.controller.check()
        await waitUntil {
            environment.controller.status == .upToDate(release)
        }

        XCTAssertFalse(environment.controller.isChecking)
    }

    func testControllerReportsCurrentVersionNewer() async throws {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.0.9")
        environment.service.result = .success(release)

        environment.controller.check()
        await waitUntil {
            environment.controller.status == .currentVersionNewer(release)
        }

        XCTAssertFalse(environment.controller.isChecking)
    }

    func testNoPublishedReleaseProducesNoReleaseState() async {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        environment.service.result = .success(nil)

        environment.controller.check()
        await waitUntil {
            environment.controller.status == .noRelease
        }

        XCTAssertFalse(environment.controller.isChecking)
    }

    func testFailureProducesLocalizedFailureState() async {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        environment.service.result = .failure(
            UpdateCheckError.rateLimited
        )

        environment.controller.check()
        await waitUntil {
            environment.controller.status == .failure(
                "GitHub 更新检查请求过于频繁，请稍后再试"
            )
        }

        XCTAssertFalse(environment.controller.isChecking)
    }

    func testCheckIfNeededThrottlesForTwentyFourHours() async throws {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.1.0")
        environment.service.result = .success(release)

        environment.controller.checkIfNeeded()
        await waitUntil {
            environment.service.callCount == 1
                && environment.controller.status == .upToDate(release)
        }
        XCTAssertEqual(
            environment.controller.lastCheckedAt,
            environment.clock.now
        )

        environment.clock.advance(by: 23 * 60 * 60 + 59 * 60)
        environment.controller.checkIfNeeded()

        XCTAssertEqual(environment.service.callCount, 1)
        XCTAssertEqual(environment.controller.status, .upToDate(release))

        environment.clock.advance(by: 60)
        environment.controller.checkIfNeeded()
        await waitUntil {
            environment.service.callCount == 2
                && environment.controller.status == .upToDate(release)
        }
    }

    func testManualCheckBypassesThrottle() async throws {
        let lastCheckedAt = Date(timeIntervalSince1970: 1_800_000_000 - 60)
        let environment = makeControllerEnvironment(
            lastCheckedAt: lastCheckedAt
        )
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.1.0")
        environment.service.result = .success(release)

        environment.controller.checkIfNeeded()

        XCTAssertEqual(environment.service.callCount, 0)
        XCTAssertEqual(environment.controller.status, .idle)
        XCTAssertEqual(environment.controller.lastCheckedAt, lastCheckedAt)

        environment.controller.check()
        await waitUntil {
            environment.service.callCount == 1
                && environment.controller.status == .upToDate(release)
        }
    }

    func testConcurrentChecksUseSingleRequest() async throws {
        let environment = makeControllerEnvironment()
        defer { environment.removeDefaults() }
        let release = try makeRelease("v0.1.0")
        environment.service.result = .success(release)
        environment.service.delayNanoseconds = 100_000_000

        environment.controller.check()
        environment.controller.check()

        XCTAssertTrue(environment.controller.isChecking)
        await waitUntil {
            environment.controller.status == .upToDate(release)
        }
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(environment.service.callCount, 1)
        XCTAssertFalse(environment.controller.isChecking)
    }

    private func makeService() -> GitHubUpdateService {
        GitHubUpdateService(appVersion: "0.1.0") { configuration in
            configuration.protocolClasses = [UpdateMockURLProtocol.self]
            return URLSession(configuration: configuration)
        }
    }

    private func makeRelease(_ tagName: String) throws -> AppRelease {
        try AppRelease(
            tagName: tagName,
            name: "MenuTranslate \(tagName)",
            pageURL: AppLinks.releasesURL,
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func makeControllerEnvironment(
        lastCheckedAt: Date? = nil
    ) -> ControllerEnvironment {
        let suite = "MenuTranslateTests.UpdateCheck.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        if let lastCheckedAt {
            defaults.set(
                lastCheckedAt,
                forKey: UpdateCheckController.lastCheckedAtKey
            )
        }
        let clock = TestClock(
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let service = StubUpdateService(result: .success(nil))
        let controller = UpdateCheckController(
            service: service,
            currentVersion: "0.1.0",
            defaults: defaults,
            now: { clock.now }
        )
        return ControllerEnvironment(
            defaults: defaults,
            suite: suite,
            clock: clock,
            service: service,
            controller: controller
        )
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "Timed out waiting for asynchronous state")
    }

    private static func releaseJSON(
        draft: Bool = false,
        prerelease: Bool = false
    ) -> Data {
        Data(
            """
            {
              "tag_name": "v0.2.0",
              "name": "MenuTranslate 0.2.0",
              "html_url": "https://github.com/SherlockGougou/MenuTranslate/releases/tag/v0.2.0",
              "published_at": "2026-11-28T03:00:00Z",
              "draft": \(draft),
              "prerelease": \(prerelease)
            }
            """.utf8
        )
    }

    private static func response(
        for request: URLRequest,
        statusCode: Int
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url!,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
    }
}

private struct ControllerEnvironment {
    let defaults: UserDefaults
    let suite: String
    let clock: TestClock
    let service: StubUpdateService
    let controller: UpdateCheckController

    func removeDefaults() {
        defaults.removePersistentDomain(forName: suite)
    }
}

private final class TestClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func advance(by interval: TimeInterval) {
        now = now.addingTimeInterval(interval)
    }
}

private final class StubUpdateService: UpdateChecking {
    var result: Result<AppRelease?, Error>
    var delayNanoseconds: UInt64 = 0
    private(set) var callCount = 0

    init(result: Result<AppRelease?, Error>) {
        self.result = result
    }

    func latestRelease() async throws -> AppRelease? {
        callCount += 1
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return try result.get()
    }
}

private final class UpdateMockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(
        for request: URLRequest
    ) -> URLRequest {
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
