import ServiceManagement
import XCTest
@testable import MenuTranslate

final class LaunchAtLoginStateTests: XCTestCase {
    func testKnownSystemStatusesMapToDisplayStates() {
        XCTAssertEqual(
            LaunchAtLoginState(status: .notRegistered),
            .notRegistered
        )
        XCTAssertEqual(
            LaunchAtLoginState(status: .notFound),
            .notRegistered
        )
        XCTAssertEqual(
            LaunchAtLoginState(status: .enabled),
            .enabled
        )
        XCTAssertEqual(
            LaunchAtLoginState(status: .requiresApproval),
            .requiresApproval
        )
    }

    func testNotFoundIsPresentedAsDisabled() {
        let state = LaunchAtLoginState(status: .notFound)

        XCTAssertFalse(state.isOn)
        XCTAssertEqual(state.statusText, "已关闭")
    }
}
