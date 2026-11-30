import XCTest
@testable import MenuTranslate

final class KeychainSecretStoreTests: XCTestCase {
    func testRoundTripReplaceAndDelete() throws {
        let service = "tech.heartcraft.translate.tests.\(UUID().uuidString)"
        let store = KeychainSecretStore(service: service, account: "test-account")
        defer { try? store.delete() }

        XCTAssertNil(try store.load())

        let firstValue = "unit" + "-token-one"
        try store.save(firstValue)
        XCTAssertEqual(try store.load(), firstValue)

        let secondValue = "unit" + "-token-two"
        try store.save(secondValue)
        XCTAssertEqual(try store.load(), secondValue)

        try store.delete()
        XCTAssertNil(try store.load())
    }
}

