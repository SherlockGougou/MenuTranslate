import Foundation

enum ModelListError: LocalizedError, Equatable {
    case invalidConfiguration(String)
    case redirect
    case unauthorized(Int)
    case unsupportedEndpoint
    case requestRejected(Int)
    case rateLimited
    case serverError(Int)
    case unhandledHTTP(Int)
    case offline
    case networkSecurity
    case timeout
    case cancelled
    case invalidResponse
    case responseTooLarge
    case emptyList
    case blankAPIKey
    case changedOriginRequiresKey
    case keychainRead

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            return message
        case .redirect:
            return "模型列表请求发生重定向，请填写最终 API 地址"
        case .unauthorized:
            return "API Key 无效或没有权限获取模型列表，请检查密钥"
        case .unsupportedEndpoint:
            return "当前服务不支持获取模型列表，请手动填写模型名称"
        case .requestRejected(let status):
            return "服务端拒绝了模型列表请求（HTTP \(status)），请手动填写模型名称"
        case .rateLimited:
            return "获取模型列表过于频繁或额度不足，请稍后重试或手动填写"
        case .serverError:
            return "服务端暂时无法返回模型列表，请稍后重试或手动填写"
        case .unhandledHTTP(let status):
            return "获取模型列表失败（HTTP \(status)），请手动填写模型名称"
        case .offline:
            return "无法连接服务获取模型列表，请检查网络和 API 地址"
        case .networkSecurity:
            return "无法安全连接服务，请检查 API 地址的 HTTPS 证书"
        case .timeout:
            return "获取模型列表超时，请稍后重试或手动填写"
        case .cancelled:
            return "已取消获取模型列表"
        case .invalidResponse:
            return "模型列表响应格式无法识别，请手动填写模型名称"
        case .responseTooLarge:
            return "模型列表响应内容过大，请手动填写模型名称"
        case .emptyList:
            return "服务端未返回可用模型，请手动填写模型名称"
        case .blankAPIKey:
            return "API Key 不能只包含空白字符"
        case .changedOriginRequiresKey:
            return "API 地址已变化，请先输入新地址的 API Key 再获取模型列表"
        case .keychainRead:
            return "无法读取已保存的 API Key，请检查钥匙串访问后重试"
        }
    }

    static func httpStatus(_ status: Int) -> ModelListError {
        switch status {
        case 300..<400:
            return .redirect
        case 401, 403:
            return .unauthorized(status)
        case 404:
            return .unsupportedEndpoint
        case 400, 422:
            return .requestRejected(status)
        case 429:
            return .rateLimited
        case 500..<600:
            return .serverError(status)
        default:
            return .unhandledHTTP(status)
        }
    }

    static func from(urlError: URLError) -> ModelListError {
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
