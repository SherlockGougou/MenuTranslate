import XCTest
@testable import MenuTranslate

final class OpenAIResponseParserTests: XCTestCase {
    func testStringContent() throws {
        let data = Data(
            """
            {"choices":[{"message":{"content":"你好"},"finish_reason":"stop"}]}
            """.utf8
        )

        XCTAssertEqual(try OpenAIResponseParser.parse(data), "你好")
    }

    func testTextPartContentIsJoinedInOrder() throws {
        let data = Data(
            """
            {
              "choices": [{
                "message": {
                  "content": [
                    {"type":"text","text":"你"},
                    {"type":"text","text":"好"}
                  ]
                },
                "finish_reason": "stop"
              }]
            }
            """.utf8
        )

        XCTAssertEqual(try OpenAIResponseParser.parse(data), "你好")
    }

    func testWhitespaceOnlyContentIsRejected() {
        let data = Data(
            """
            {"choices":[{"message":{"content":"   "},"finish_reason":"stop"}]}
            """.utf8
        )

        assertParserError(data, equals: .empty)
    }

    func testLengthFinishReasonIsRejected() {
        let data = Data(
            """
            {"choices":[{"message":{"content":"partial"},"finish_reason":"length"}]}
            """.utf8
        )

        assertParserError(data, equals: .truncated)
    }

    func testContentFilterIsRejected() {
        let data = Data(
            """
            {"choices":[{"message":{"content":"blocked"},"finish_reason":"content_filter"}]}
            """.utf8
        )

        assertParserError(data, equals: .contentFiltered)
    }

    func testMalformedJSONIsRejected() {
        assertParserError(Data("not json".utf8), equals: .malformed)
    }

    func testMissingChoicesIsRejected() {
        assertParserError(Data("{}".utf8), equals: .malformed)
    }

    func testHTTPStatusMapping() {
        XCTAssertEqual(TranslationError.httpStatus(302), .redirect)
        XCTAssertEqual(TranslationError.httpStatus(401), .unauthorized(401))
        XCTAssertEqual(TranslationError.httpStatus(403), .unauthorized(403))
        XCTAssertEqual(TranslationError.httpStatus(404), .notFound)
        XCTAssertEqual(TranslationError.httpStatus(422), .requestRejected(422))
        XCTAssertEqual(TranslationError.httpStatus(429), .rateLimited)
        XCTAssertEqual(TranslationError.httpStatus(503), .serverError(503))
        XCTAssertEqual(TranslationError.httpStatus(418), .unhandledHTTP(418))
    }

    private func assertParserError(
        _ data: Data,
        equals expected: TranslationResponseParserError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(
            try OpenAIResponseParser.parse(data),
            file: file,
            line: line
        ) { error in
            XCTAssertEqual(
                error as? TranslationResponseParserError,
                expected,
                file: file,
                line: line
            )
        }
    }
}

