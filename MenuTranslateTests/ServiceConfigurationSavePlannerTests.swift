import XCTest
@testable import MenuTranslate

final class ServiceConfigurationSavePlannerTests: XCTestCase {
    func testSameOriginKeepsExistingKey() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "old-model"
        )

        let plan = try ServiceConfigurationSavePlanner.makePlan(
            address: "https://api.example.com/v2/",
            model: " new-model ",
            currentConfiguration: current,
            existingKeyExists: true,
            newAPIKey: "",
            deleteKeyRequested: false
        )

        XCTAssertEqual(plan.keyChange, .keep)
        XCTAssertEqual(plan.configuration.model, "new-model")
        XCTAssertEqual(
            plan.configuration.address,
            "https://api.example.com/v2"
        )
    }

    func testOriginChangeRequiresKeyDecision() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        XCTAssertThrowsError(
            try ServiceConfigurationSavePlanner.makePlan(
                address: "https://other.example.com/v1",
                model: "model",
                currentConfiguration: current,
                existingKeyExists: true,
                newAPIKey: "",
                deleteKeyRequested: false
            )
        ) { error in
            XCTAssertEqual(
                error as? ConfigurationSavePlanningError,
                .originChangedNeedsKeyDecision
            )
        }
    }

    func testOriginChangeWithNewKeyIsAccepted() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        let plan = try ServiceConfigurationSavePlanner.makePlan(
            address: "https://other.example.com/v1",
            model: "model",
            currentConfiguration: current,
            existingKeyExists: true,
            newAPIKey: "new-secret",
            deleteKeyRequested: false
        )

        XCTAssertEqual(plan.keyChange, .replace("new-secret"))
        XCTAssertEqual(plan.configuration.originKey, "https://other.example.com:443")
    }

    func testDeleteKeyAtSameOriginIsAccepted() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        let plan = try ServiceConfigurationSavePlanner.makePlan(
            address: "https://api.example.com/v1",
            model: "model",
            currentConfiguration: current,
            existingKeyExists: true,
            newAPIKey: "",
            deleteKeyRequested: true
        )

        XCTAssertEqual(plan.keyChange, .delete)
    }

    func testBlankModelIsRejected() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        XCTAssertThrowsError(
            try ServiceConfigurationSavePlanner.makePlan(
                address: "https://api.example.com/v1",
                model: " \n ",
                currentConfiguration: current,
                existingKeyExists: false,
                newAPIKey: "",
                deleteKeyRequested: false
            )
        ) { error in
            XCTAssertEqual(
                error as? ConfigurationSavePlanningError,
                .missingModel
            )
        }
    }

    func testWhitespaceOnlyKeyIsRejected() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        XCTAssertThrowsError(
            try ServiceConfigurationSavePlanner.makePlan(
                address: "https://api.example.com/v1",
                model: "model",
                currentConfiguration: current,
                existingKeyExists: false,
                newAPIKey: "   ",
                deleteKeyRequested: false
            )
        ) { error in
            XCTAssertEqual(
                error as? ConfigurationSavePlanningError,
                .blankAPIKey
            )
        }
    }

    func testResponseFormatIsPersistedWithConfiguration() throws {
        let current = try configuration(
            address: "https://api.example.com/v1",
            model: "model"
        )

        let plan = try ServiceConfigurationSavePlanner.makePlan(
            address: "https://api.example.com/v1/messages",
            model: "claude-sonnet-4-5",
            format: .anthropicMessages,
            currentConfiguration: current,
            existingKeyExists: false,
            newAPIKey: "",
            deleteKeyRequested: false
        )

        XCTAssertEqual(plan.configuration.format, .anthropicMessages)
        XCTAssertEqual(
            plan.configuration.address,
            "https://api.example.com/v1"
        )
    }

    private func configuration(
        address: String,
        model: String,
        format: ServiceAPIFormat = .openAIChat
    ) throws -> ServiceConfiguration {
        let resolved = try EndpointResolver.resolve(
            address,
            format: format
        )
        return ServiceConfiguration(
            address: resolved.normalizedAddress,
            model: model,
            originKey: resolved.originKey,
            format: format
        )
    }
}

