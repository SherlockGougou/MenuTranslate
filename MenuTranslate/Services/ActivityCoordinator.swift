import Foundation

@MainActor
final class ActivityCoordinator: ObservableObject {
    enum Kind: Equatable {
        case translation
        case connectionTest
        case modelList
    }

    struct Token: Equatable {
        let id: UUID
        let kind: Kind
    }

    @Published private(set) var activeKind: Kind?

    private var activeTokenID: UUID?
    private var cancellation: (() -> Void)?

    func start(kind: Kind, cancellation: @escaping () -> Void) -> Token? {
        guard activeKind == nil else {
            return nil
        }
        let token = Token(id: UUID(), kind: kind)
        activeKind = kind
        activeTokenID = token.id
        self.cancellation = cancellation
        return token
    }

    func isActive(_ token: Token) -> Bool {
        activeTokenID == token.id && activeKind == token.kind
    }

    func finish(_ token: Token) {
        guard isActive(token) else {
            return
        }
        clear()
    }

    func cancel(kind: Kind) {
        guard activeKind == kind else {
            return
        }
        let cancellation = cancellation
        clear()
        cancellation?()
    }

    func cancelAll() {
        let cancellation = cancellation
        clear()
        cancellation?()
    }

    private func clear() {
        activeKind = nil
        activeTokenID = nil
        cancellation = nil
    }
}

