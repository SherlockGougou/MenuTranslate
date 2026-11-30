import Combine
import Foundation

@MainActor
final class UpdateCheckController: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate(AppRelease)
        case updateAvailable(AppRelease)
        case currentVersionNewer(AppRelease)
        case noRelease
        case failure(String)
    }

    static let lastCheckedAtKey = "update.lastCheckedAt"
    static let automaticCheckInterval: TimeInterval = 24 * 60 * 60

    @Published private(set) var status: Status = .idle
    @Published private(set) var isChecking = false
    @Published private(set) var lastCheckedAt: Date?

    let currentVersion: String

    private let service: UpdateChecking
    private let currentSemanticVersion: SemanticVersion?
    private let defaults: UserDefaults
    private let now: () -> Date

    init(
        service: UpdateChecking,
        currentVersion: String,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.service = service
        self.currentVersion = currentVersion
        self.currentSemanticVersion = try? SemanticVersion(currentVersion)
        self.defaults = defaults
        self.now = now
        self.lastCheckedAt = defaults.object(
            forKey: Self.lastCheckedAtKey
        ) as? Date
    }

    func checkIfNeeded() {
        guard !isChecking else {
            return
        }
        if let lastCheckedAt,
           now().timeIntervalSince(lastCheckedAt)
                < Self.automaticCheckInterval {
            return
        }
        startCheck()
    }

    func check() {
        guard !isChecking else {
            return
        }
        startCheck()
    }

    private func startCheck() {
        let checkDate = now()
        lastCheckedAt = checkDate
        defaults.set(checkDate, forKey: Self.lastCheckedAtKey)
        status = .checking
        isChecking = true

        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            let release: AppRelease?
            do {
                release = try await self.service.latestRelease()
            } catch {
                self.finishCheck(error: error)
                return
            }
            self.finishCheck(release: release)
        }
    }

    private func finishCheck(release: AppRelease?) {
        isChecking = false
        guard let release else {
            status = .noRelease
            return
        }
        guard let currentSemanticVersion else {
            status = .failure("当前应用版本号无法识别，暂时无法比较更新")
            return
        }

        if release.semanticVersion > currentSemanticVersion {
            status = .updateAvailable(release)
        } else if release.semanticVersion < currentSemanticVersion {
            status = .currentVersionNewer(release)
        } else {
            status = .upToDate(release)
        }
    }

    private func finishCheck(error: Error) {
        isChecking = false
        let message = error.localizedDescription.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        status = .failure(
            message.isEmpty ? "检查更新失败，请稍后重试" : message
        )
    }
}
