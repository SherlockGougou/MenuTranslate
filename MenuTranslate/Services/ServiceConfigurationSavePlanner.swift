import Foundation

enum APIKeyChange: Equatable {
    case keep
    case replace(String)
    case delete
}

struct ServiceConfigurationSavePlan: Equatable {
    let configuration: ServiceConfiguration
    let keyChange: APIKeyChange
}

enum ConfigurationSavePlanningError: LocalizedError, Equatable {
    case missingModel
    case blankAPIKey
    case originChangedNeedsKeyDecision

    var errorDescription: String? {
        switch self {
        case .missingModel:
            return "请填写模型名称"
        case .blankAPIKey:
            return "API Key 不能只包含空白字符"
        case .originChangedNeedsKeyDecision:
            return "API 地址主机已变化，请重新输入密钥或选择删除已保存密钥"
        }
    }
}

enum ServiceConfigurationSavePlanner {
    static func makePlan(
        address: String,
        model: String,
        format: ServiceAPIFormat = .openAIChat,
        currentConfiguration: ServiceConfiguration,
        existingKeyExists: Bool,
        newAPIKey: String,
        deleteKeyRequested: Bool
    ) throws -> ServiceConfigurationSavePlan {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw ConfigurationSavePlanningError.missingModel
        }

        let resolved = try EndpointResolver.resolve(
            address,
            format: format
        )
        let rawKey = newAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !newAPIKey.isEmpty, rawKey.isEmpty {
            throw ConfigurationSavePlanningError.blankAPIKey
        }

        let originChanged = currentConfiguration.originKey != resolved.originKey
        if existingKeyExists,
           originChanged,
           rawKey.isEmpty,
           !deleteKeyRequested {
            throw ConfigurationSavePlanningError.originChangedNeedsKeyDecision
        }

        let keyChange: APIKeyChange
        if !rawKey.isEmpty {
            keyChange = .replace(rawKey)
        } else if deleteKeyRequested, existingKeyExists {
            keyChange = .delete
        } else {
            keyChange = .keep
        }

        return ServiceConfigurationSavePlan(
            configuration: ServiceConfiguration(
                address: resolved.normalizedAddress,
                model: trimmedModel,
                originKey: resolved.originKey,
                format: format
            ),
            keyChange: keyChange
        )
    }
}

