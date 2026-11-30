import Foundation

enum TranslationError: LocalizedError, Equatable {
    case missingConfiguration
    case invalidConfiguration(String)
    case redirect
    case unauthorized(Int)
    case notFound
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
    case emptyResponse
    case truncated
    case contentFiltered
    case keychainRead
    case clipboardFailure

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            return "请先配置翻译服务"
        case .invalidConfiguration(let message):
            return message
        case .redirect:
            return "API 地址发生重定向，请填写最终地址"
        case .unauthorized:
            return "API Key 无效或没有访问权限，请检查密钥与服务端权限"
        case .notFound:
            return "接口地址或模型不存在，请检查 API 地址与模型名称"
        case .requestRejected:
            return "服务端拒绝了请求，请检查模型名称与接口配置"
        case .rateLimited:
            return "请求过于频繁或额度不足，请稍后重试"
        case .serverError:
            return "翻译服务暂时不可用，请稍后重试"
        case .unhandledHTTP(let status):
            return "翻译服务请求失败（HTTP \(status)）"
        case .offline:
            return "无法连接翻译服务，请检查网络和 API 地址"
        case .networkSecurity:
            return "无法建立安全连接，请检查 API 地址的 HTTPS 证书"
        case .timeout:
            return "翻译请求超时，请检查服务状态后重试"
        case .cancelled:
            return "已取消"
        case .invalidResponse:
            return "翻译服务返回了无法识别的结果"
        case .responseTooLarge:
            return "翻译服务返回内容过大"
        case .emptyResponse:
            return "未收到有效译文，请重试或更换模型"
        case .truncated:
            return "译文未完整返回，请缩短原文或调整模型后重试"
        case .contentFiltered:
            return "译文被服务端内容策略拦截，请调整原文后重试"
        case .keychainRead:
            return "无法读取 API Key，请检查钥匙串访问后重试"
        case .clipboardFailure:
            return "翻译完成，但复制失败"
        }
    }

    static func httpStatus(_ status: Int) -> TranslationError {
        switch status {
        case 300..<400:
            return .redirect
        case 401, 403:
            return .unauthorized(status)
        case 404:
            return .notFound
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

    static func from(urlError: URLError) -> TranslationError {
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

