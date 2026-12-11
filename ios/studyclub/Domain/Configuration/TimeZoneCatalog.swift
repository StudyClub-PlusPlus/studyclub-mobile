import Foundation

/// Defines allowed server time zone identifiers and UTC alias normalization per server environment.
///
/// The active policy is derived from the same configured API host (`StudyClubAPIHost` in `Info.plist`)
/// used by `APIHost`, preventing build-configuration drift:
/// - Stage / local API hosts (`api-stage.studyclub-plusplus.com`, `localhost`, etc.): `.regionalIANA`
///   (`"UTC"` + candidate identifiers from `TimeZone.knownTimeZoneIdentifiers` matching backend
///   `TimeZoneIds` structural rules).
/// - Production API host (`api.studyclub-plusplus.com`): `.productionWhitelist` (4-zone whitelist
///   until BE PR #558 deploys to Production).
struct TimeZoneCatalog: Equatable, Sendable {
    enum Policy: Equatable, Sendable {
        /// Matches BE `TimeZoneIds.java` (Stage / Beta): `"UTC"` plus Apple regional IANA candidates
        /// filtered against backend structural rules (not a full IANA tzdb validator).
        case regionalIANA
        /// Matches current BE `main` `TimeZoneValidator.java` (Production): 4-zone whitelist.
        case productionWhitelist
    }

    static let utcIdentifier = "UTC"
    static let productionAPIHost = "api.studyclub-plusplus.com"
    static let stageAPIHost = "api-stage.studyclub-plusplus.com"
    static let apiHostInfoKey = "StudyClubAPIHost"
    static let productionIdentifiers: [String] = [
        "America/Los_Angeles",
        "America/New_York",
        "America/Vancouver",
        "Asia/Seoul",
    ]
    static let maxIdentifierLength = 64

    private static let utcAliases: Set<String> = [
        "Etc/UTC",
        "GMT",
        "Etc/GMT",
        "Etc/GMT+0",
        "Etc/GMT-0",
        "Etc/UCT",
        "Etc/Universal",
        "Etc/Zulu",
        "UTC",
        "UCT",
        "Universal",
        "Zulu",
    ]

    private static let excludedPrefixes = ["Etc/", "SystemV/"]

    /// Shared API root resolution reading `StudyClubAPIHost` from `bundle` (`API_HOST` in xcconfig),
    /// falling back to Production. Both `APIHost.root` and `TimeZoneCatalog.default` derive from this.
    static func resolvedAPIURL(in bundle: Bundle = .main) -> URL {
        let host = (bundle.object(forInfoDictionaryKey: apiHostInfoKey) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host, !host.isEmpty, let url = URL(string: "https://\(host)") else {
            return URL(string: "https://\(productionAPIHost)")!
        }
        return url
    }

    /// Maps an API host (or URL string) to the matching server time zone policy.
    ///
    /// Once BE PR #558 deploys to Production, return `.regionalIANA` for `productionAPIHost` as well.
    static func policy(forAPIHost rawHost: String?) -> Policy {
        guard let rawHost else { return .productionWhitelist }
        let trimmed = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return .productionWhitelist }

        let host: String
        if trimmed.contains("://"), let parsedHost = URL(string: trimmed)?.host?.lowercased() {
            host = parsedHost
        } else if let parsedHost = URL(string: "https://\(trimmed)")?.host?.lowercased() {
            host = parsedHost
        } else {
            host = trimmed
        }

        if host == productionAPIHost {
            return .productionWhitelist
        }
        if host == stageAPIHost
            || host.hasPrefix("api-stage.")
            || host.contains("stage")
            || host.contains("staging")
            || host == "localhost"
            || host == "127.0.0.1"
            || host == "::1" {
            return .regionalIANA
        }
        return .productionWhitelist
    }

    static func policy(in bundle: Bundle = .main) -> Policy {
        policy(forAPIHost: resolvedAPIURL(in: bundle).host)
    }

    static var activePolicy: Policy { policy(in: .main) }

    static let `default` = TimeZoneCatalog(policy: activePolicy)

    let policy: Policy
    let identifiers: [String]
    private let allowedSet: Set<String>

    init(
        policy: Policy = activePolicy,
        knownIdentifiers: [String] = TimeZone.knownTimeZoneIdentifiers
    ) {
        self.policy = policy
        switch policy {
        case .regionalIANA:
            var valid = Set(knownIdentifiers.filter(Self.matchesBackendRegionalCandidateRules))
            valid.insert(Self.utcIdentifier)
            self.identifiers = valid.sorted()
            self.allowedSet = valid
        case .productionWhitelist:
            let sorted = Self.productionIdentifiers.sorted()
            self.identifiers = sorted
            self.allowedSet = Set(sorted)
        }
    }

    /// Returns `"UTC"` when `identifier` is one of the recognized UTC aliases, or `nil` otherwise.
    static func normalizedUTCAlias(for identifier: String) -> String? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return utcAliases.contains(trimmed) ? utcIdentifier : nil
    }

    /// Normalizes known UTC aliases (such as `"Etc/UTC"` or `"GMT"`) to `"UTC"`, preserving other values.
    static func normalize(_ identifier: String) -> String {
        normalizedUTCAlias(for: identifier) ?? identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns `true` when the identifier (after UTC alias normalization) is allowed by this catalog.
    func contains(_ identifier: String) -> Bool {
        acceptedIdentifier(for: identifier) != nil
    }

    /// Normalizes and validates an identifier against this catalog, returning `nil` when disallowed.
    /// Does not silently substitute a fallback identifier.
    func acceptedIdentifier(for identifier: String) -> String? {
        let normalized = Self.normalize(identifier)
        return allowedSet.contains(normalized) ? normalized : nil
    }

    /// Filters Apple candidate identifiers against backend `TimeZoneIds` structural rules
    /// (`<= 64` chars, contains `"/"` with non-empty segments, excluding `Etc/*` and `SystemV/*`).
    /// This does not perform full IANA tzdb membership validation on arbitrary strings.
    static func matchesBackendRegionalCandidateRules(_ identifier: String) -> Bool {
        guard !identifier.isEmpty,
              identifier.count <= maxIdentifierLength,
              !identifier.contains(where: \.isWhitespace),
              identifier.contains("/") else {
            return false
        }
        if excludedPrefixes.contains(where: { identifier.hasPrefix($0) }) {
            return false
        }
        let segments = identifier.split(separator: "/", omittingEmptySubsequences: false)
        return segments.count >= 2 && segments.allSatisfy { !$0.isEmpty }
    }
}
