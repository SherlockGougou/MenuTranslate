import Foundation

struct AppRelease: Equatable, Sendable {
    let version: String
    let tagName: String
    let name: String?
    let pageURL: URL
    let publishedAt: Date?
    let semanticVersion: SemanticVersion

    init(
        tagName: String,
        name: String? = nil,
        pageURL: URL,
        publishedAt: Date? = nil
    ) throws {
        let parsedVersion = try SemanticVersion(tagName)
        self.version = parsedVersion.description
        self.tagName = tagName
        self.name = name
        self.pageURL = pageURL
        self.publishedAt = publishedAt
        self.semanticVersion = parsedVersion
    }
}

struct SemanticVersion: Hashable, Comparable, Sendable {
    private enum PrereleaseIdentifier: Hashable, Comparable {
        case numeric(Int)
        case text(String)

        static func < (
            lhs: PrereleaseIdentifier,
            rhs: PrereleaseIdentifier
        ) -> Bool {
            switch (lhs, rhs) {
            case (.numeric(let left), .numeric(let right)):
                return left < right
            case (.numeric, .text):
                return true
            case (.text, .numeric):
                return false
            case (.text(let left), .text(let right)):
                return left < right
            }
        }
    }

    let major: Int
    let minor: Int
    let patch: Int
    private let prerelease: [PrereleaseIdentifier]

    init(_ rawValue: String) throws {
        var value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.first == "v" || value.first == "V" {
            value.removeFirst()
        }
        guard !value.isEmpty else {
            throw SemanticVersionError.invalidFormat
        }

        let buildParts = value.split(
            separator: "+",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard buildParts.count <= 2 else {
            throw SemanticVersionError.invalidFormat
        }
        value = String(buildParts[0])
        if buildParts.count == 2 {
            guard Self.isValidBuildMetadata(String(buildParts[1])) else {
                throw SemanticVersionError.invalidFormat
            }
        }

        let prereleaseParts = value.split(
            separator: "-",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard prereleaseParts.count <= 2 else {
            throw SemanticVersionError.invalidFormat
        }

        let numbers = try Self.parseNumbers(String(prereleaseParts[0]))
        major = numbers[0]
        minor = numbers[1]
        patch = numbers[2]

        if prereleaseParts.count == 2 {
            prerelease = try Self.parsePrerelease(
                String(prereleaseParts[1])
            )
        } else {
            prerelease = []
        }
    }

    var description: String {
        var value = "\(major).\(minor).\(patch)"
        if !prerelease.isEmpty {
            let identifiers = prerelease
                .map(Self.description)
                .joined(separator: ".")
            value += "-" + identifiers
        }
        return value
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major {
            return lhs.major < rhs.major
        }
        if lhs.minor != rhs.minor {
            return lhs.minor < rhs.minor
        }
        if lhs.patch != rhs.patch {
            return lhs.patch < rhs.patch
        }
        if lhs.prerelease.isEmpty {
            return false
        }
        if rhs.prerelease.isEmpty {
            return true
        }

        for (left, right) in zip(lhs.prerelease, rhs.prerelease) {
            if left != right {
                return left < right
            }
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }

    private static func parseNumbers(
        _ value: String
    ) throws -> [Int] {
        let parts = value.split(
            separator: ".",
            omittingEmptySubsequences: false
        )
        guard (1...3).contains(parts.count) else {
            throw SemanticVersionError.invalidFormat
        }

        var numbers: [Int] = []
        for part in parts {
            guard part.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
                  let number = Int(part) else {
                throw SemanticVersionError.invalidFormat
            }
            numbers.append(number)
        }
        while numbers.count < 3 {
            numbers.append(0)
        }
        return numbers
    }

    private static func parsePrerelease(
        _ value: String
    ) throws -> [PrereleaseIdentifier] {
        let identifiers = value.split(
            separator: ".",
            omittingEmptySubsequences: false
        )
        guard !identifiers.isEmpty else {
            throw SemanticVersionError.invalidFormat
        }

        return try identifiers.map { identifier in
            guard isValidPrereleaseIdentifier(String(identifier)) else {
                throw SemanticVersionError.invalidFormat
            }
            if identifier.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
               let number = Int(identifier) {
                return .numeric(number)
            }
            return .text(String(identifier))
        }
    }

    private static func isValidPrereleaseIdentifier(
        _ value: String
    ) -> Bool {
        guard !value.isEmpty else {
            return false
        }
        return value.utf8.allSatisfy { byte in
            (48...57).contains(byte)
                || (65...90).contains(byte)
                || (97...122).contains(byte)
                || byte == 45
        }
    }

    private static func isValidBuildMetadata(_ value: String) -> Bool {
        let identifiers = value.split(
            separator: ".",
            omittingEmptySubsequences: false
        )
        guard !identifiers.isEmpty else {
            return false
        }
        return identifiers.allSatisfy {
            isValidPrereleaseIdentifier(String($0))
        }
    }

    private static func description(
        of identifier: PrereleaseIdentifier
    ) -> String {
        switch identifier {
        case .numeric(let value):
            return String(value)
        case .text(let value):
            return value
        }
    }
}

enum SemanticVersionError: LocalizedError, Equatable {
    case invalidFormat

    var errorDescription: String? {
        "版本号格式无效"
    }
}
