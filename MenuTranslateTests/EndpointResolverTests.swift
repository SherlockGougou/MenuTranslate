import XCTest
@testable import MenuTranslate

final class EndpointResolverTests: XCTestCase {
    func testBaseURLAppendsChatCompletionsPath() throws {
        let resolved = try EndpointResolver.resolve("https://api.example.com/v1/")

        XCTAssertEqual(
            resolved.normalizedAddress,
            "https://api.example.com/v1"
        )
        XCTAssertEqual(
            resolved.requestURL.absoluteString,
            "https://api.example.com/v1/chat/completions"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.example.com/v1/models"
        )
    }

    func testFullEndpointIsNotAppendedTwice() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1/chat/completions/"
        )

        XCTAssertEqual(
            resolved.normalizedAddress,
            "https://api.example.com/v1/chat/completions"
        )
        XCTAssertEqual(
            resolved.requestURL.absoluteString,
            "https://api.example.com/v1/chat/completions"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.example.com/v1/models"
        )
    }

    func testRootBaseURLModelsPathIsNotNested() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.deepseek.com"
        )

        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.deepseek.com/models"
        )
    }

    func testLoopbackHTTPEndpointsAreAccepted() throws {
        for address in [
            "http://localhost:11434/v1",
            "http://127.0.0.1:8080/v1",
            "http://[::1]:8080/v1",
        ] {
            let resolved = try EndpointResolver.resolve(address)
            XCTAssertEqual(resolved.requestURL.lastPathComponent, "completions")
        }
    }

    func testIPv6OriginIsBracketedOnce() throws {
        let resolved = try EndpointResolver.resolve("http://[::1]:8080/v1")

        XCTAssertEqual(resolved.originKey, "http://[::1]:8080")
    }

    func testRemoteHTTPIsRejected() {
        XCTAssertThrowsError(
            try EndpointResolver.resolve("http://example.com/v1")
        ) { error in
            XCTAssertEqual(
                error as? EndpointValidationError,
                .insecureRemoteHost
            )
        }
    }

    func testLookalikeLocalhostIsRejected() {
        XCTAssertThrowsError(
            try EndpointResolver.resolve("http://localhost.example.com/v1")
        ) { error in
            XCTAssertEqual(
                error as? EndpointValidationError,
                .insecureRemoteHost
            )
        }
    }

    func testCredentialsInURLAreRejected() {
        let address = "https://" + "user" + ":" + "example" + "@" + "example.com/v1"
        XCTAssertThrowsError(
            try EndpointResolver.resolve(address)
        ) { error in
            XCTAssertEqual(
                error as? EndpointValidationError,
                .credentialsInURL
            )
        }
    }

    func testOriginUsesNormalizedDefaultPorts() throws {
        let implicitPort = try EndpointResolver.resolve(
            "https://api.example.com/v1"
        )
        let explicitPort = try EndpointResolver.resolve(
            "https://api.example.com:443/v1/chat/completions"
        )

        XCTAssertEqual(implicitPort.originKey, "https://api.example.com:443")
        XCTAssertEqual(implicitPort.originKey, explicitPort.originKey)
    }
}

