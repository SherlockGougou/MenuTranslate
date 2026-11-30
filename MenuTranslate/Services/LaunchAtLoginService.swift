import Foundation
import ServiceManagement

enum LaunchAtLoginState: Equatable {
    case notRegistered
    case enabled
    case requiresApproval
    case unavailable(String)

    init(status: SMAppService.Status) {
        switch status {
        case .notRegistered, .notFound:
            self = .notRegistered
        case .enabled:
            self = .enabled
        case .requiresApproval:
            self = .requiresApproval
        @unknown default:
            self = .unavailable("当前登录项状态不可用")
        }
    }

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
        LaunchAtLoginState(status: SMAppService.mainApp.status)
    }

    func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        let status = service.status
        if enabled {
            guard status == .notRegistered || status == .notFound else {
                return
            }
            try service.register()
        } else {
            guard status == .enabled || status == .requiresApproval else {
                return
            }
            try service.unregister()
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

