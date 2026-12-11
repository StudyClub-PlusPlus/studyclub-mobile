import Foundation

/// Defines the server-supported time zone whitelist shared across all build environments.
struct TimeZoneCatalog: Equatable, Sendable {
    public static let serverSupportedIdentifiers: [String] = [
        "America/Los_Angeles",
        "America/New_York",
        "America/Vancouver",
        "Asia/Seoul",
    ]

    static let `default` = TimeZoneCatalog()

    let identifiers: [String]
    private let allowedSet: Set<String>

    init(identifiers: [String] = serverSupportedIdentifiers) {
        var seen = Set<String>()
        let sanitized = identifiers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .sorted()
        self.identifiers = sanitized
        self.allowedSet = Set(sanitized)
    }

    /// Returns `true` when the trimmed identifier is allowed by this catalog.
    func contains(_ identifier: String) -> Bool {
        acceptedIdentifier(for: identifier) != nil
    }

    /// Trims whitespace and returns the identifier iff it is in this catalog, otherwise `nil`.
    /// Does not normalize UTC aliases or silently substitute a fallback identifier.
    func acceptedIdentifier(for identifier: String) -> String? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return allowedSet.contains(trimmed) ? trimmed : nil
    }
}
