import XCTest
@testable import MenuTranslate

final class AppLinksTests: XCTestCase {
    func testSharedLinksUseHTTPS() {
        let links = [
            AppLinks.repositoryURL,
            AppLinks.releasesURL,
            AppLinks.issuesURL,
        ]

        for link in links {
            XCTAssertEqual(link.scheme, "https")
        }
        XCTAssertEqual(
            AppLinks.repositoryDisplayName,
            "SherlockGougou/MenuTranslate"
        )
    }
}
