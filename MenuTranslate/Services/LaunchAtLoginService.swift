import Foundation
import ServiceManagement

enum LaunchAtLoginState: Equatable {
    case notRegistered
    case enabled
    case requiresApproval
    case unavailable(String)

    var isOn: Bool {
        switch self {
        case .enabled, .requiresApproval:
            return true
        case .notRegistered, .unavailable:
            return false
        }
    }

    var statusText: String {
        switch self {
        case .notRegistered:
            return "已关闭"
        case .enabled:
            return "已启用"
        case .requiresApproval:
            return "等待系统批准"
        case .unavailable(let message):
            return message
        }
    }
}

protocol LaunchAtLoginManaging {
    var state: LaunchAtLoginState { get }
    func setEnabled(_ enabled: Bool) throws
    func openSystemSettings()
}

struct LaunchAtLoginService: LaunchAtLoginManaging {
    var state: LaunchAtLoginState {
        switch SMAppService.mainApp.status {
        case .notRegistered:
            return .notRegistered
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .unavailable("系统无法找到当前登录项")
        @unknown default:
            return .unavailable("当前登录项状态不可用")
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        if enabled {
            guard service.status == .notRegistered else {
                return
            }
            try service.register()
        } else {
            guard service.status != .notRegistered else {
                return
            }
            try service.unregister()
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

