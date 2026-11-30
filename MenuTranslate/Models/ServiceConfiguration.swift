import Foundation

struct ServiceConfiguration: Equatable {
    var address: String
    var model: String
    var originKey: String

    static let empty = ServiceConfiguration(address: "", model: "", originKey: "")

    var isUsable: Bool {
        !address.isEmpty && !model.isEmpty && !originKey.isEmpty
    }
}

