import Foundation

struct ServiceConfiguration: Equatable {
    var address: String
    var model: String
    var originKey: String
    var format: ServiceAPIFormat

    init(
        address: String,
        model: String,
        originKey: String,
        format: ServiceAPIFormat = .openAIChat
    ) {
        self.address = address
        self.model = model
        self.originKey = originKey
        self.format = format
    }

    static let empty = ServiceConfiguration(
        address: "",
        model: "",
        originKey: ""
    )

    var isUsable: Bool {
        !address.isEmpty && !model.isEmpty && !originKey.isEmpty
    }
}

