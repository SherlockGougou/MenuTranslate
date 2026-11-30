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
            try resolved.translationURL(model: "test-model").absoluteString,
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
            "https://api.example.com/v1"
        )
        XCTAssertEqual(
            try resolved.translationURL(model: "test-model").absoluteString,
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
            XCTAssertEqual(
                try resolved.translationURL(model: "model")
                    .lastPathComponent,
                "completions"
            )
        }
    }

    func testResponsesFormatUsesResponsesPath() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1",
            format: .openAIResponses
        )

        XCTAssertEqual(
            try resolved.translationURL(model: "model").absoluteString,
            "https://api.example.com/v1/responses"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.example.com/v1/models"
        )
    }

    func testAnthropicFormatUsesMessagesPath() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.anthropic.com/v1",
            format: .anthropicMessages
        )

        XCTAssertEqual(
            try resolved.translationURL(model: "claude-sonnet-4-5")
                .absoluteString,
            "https://api.anthropic.com/v1/messages"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.anthropic.com/v1/models"
        )
    }

    func testGeminiFormatPlacesModelInPath() throws {
        let resolved = try EndpointResolver.resolve(
            "https://generativelanguage.googleapis.com/v1beta",
            format: .gemini
        )

        XCTAssertEqual(
            try resolved.translationURL(model: "gemini-2.5-flash")
                .absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models"
        )
    }

    func testGeminiFullURLIsNormalizedToBase() throws {
        let resolved = try EndpointResolver.resolve(
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
            format: .gemini
        )

        XCTAssertEqual(
            resolved.normalizedAddress,
            "https://generativelanguage.googleapis.com/v1beta"
        )
        XCTAssertEqual(
            try resolved.translationURL(model: "gemini-2.5-pro")
                .absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent"
        )
    }

    func testSwitchingFormatReplacesPreviousEndpointSuffix() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1/chat/completions",
            format: .openAIResponses
        )

        XCTAssertEqual(
            resolved.normalizedAddress,
            "https://api.example.com/v1"
        )
        XCTAssertEqual(
            try resolved.translationURL(model: "model").absoluteString,
            "https://api.example.com/v1/responses"
        )
    }

    func testCredentialQueryIsRejected() {
        XCTAssertThrowsError(
            try EndpointResolver.resolve(
                "https://api.example.com/v1?key=secret",
                format: .gemini
            )
        ) { error in
            XCTAssertEqual(
                error as? EndpointValidationError,
                .credentialsInQuery
            )
        }
    }

    func testNonCredentialQueryIsPreserved() throws {
        let resolved = try EndpointResolver.resolve(
            "https://api.example.com/v1?api-version=2026-01-01",
            format: .openAIResponses
        )

        XCTAssertEqual(
            try resolved.translationURL(model: "model").absoluteString,
            "https://api.example.com/v1/responses?api-version=2026-01-01"
        )
        XCTAssertEqual(
            resolved.modelsURL.absoluteString,
            "https://api.example.com/v1/models?api-version=2026-01-01"
        )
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

