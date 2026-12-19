import Alamofire
import Foundation

enum StudyRouter: URLRequestConvertible {
    case studies(offset: Int, limit: Int, timeZone: String? = nil)
    case searchStudies(query: StudySearchQuery, offset: Int, limit: Int, timeZone: String? = nil)
    case study(id: Study.ID, timeZone: String? = nil)
    case myStudies(accessToken: String)
    case myApplicationStatus(studyID: Study.ID, accessToken: String)
    case applicationForm(studyID: Study.ID)
    case submitApplication(studyID: Study.ID, accessToken: String, body: SubmitStudyApplicationRequestDTO)

    private static let baseURL = APIHost.root.appending(path: "api/")
    private static let maxTimeZoneLength = 64
    private static let utcAliases: Set<String> = [
        "UTC", "Etc/UTC", "Etc/UCT", "UCT", "Etc/Universal", "Universal",
        "Etc/Zulu", "Zulu", "GMT", "Etc/GMT", "GMT0", "Etc/GMT0",
        "Etc/GMT+0", "Etc/GMT-0", "Etc/Greenwich", "Greenwich"
    ]
    private static let linkAliases: [String: String] = [
        "ROK": "Asia/Seoul",
        "Japan": "Asia/Tokyo",
        "PRC": "Asia/Shanghai",
        "Hongkong": "Asia/Hong_Kong",
        "Singapore": "Asia/Singapore",
        "GB": "Europe/London",
        "GB-Eire": "Europe/London",
        "US/Alaska": "America/Anchorage",
        "US/Arizona": "America/Phoenix",
        "US/Central": "America/Chicago",
        "US/East-Indiana": "America/Indiana/Indianapolis",
        "US/Eastern": "America/New_York",
        "US/Hawaii": "Pacific/Honolulu",
        "US/Mountain": "America/Denver",
        "US/Pacific": "America/Los_Angeles",
        "Canada/Atlantic": "America/Halifax",
        "Canada/Central": "America/Winnipeg",
        "Canada/Eastern": "America/Toronto",
        "Canada/Mountain": "America/Edmonton",
        "Canada/Newfoundland": "America/St_Johns",
        "Canada/Pacific": "America/Vancouver"
    ]
    private static let allowedAreaPrefixes: [String] = [
        "Africa/", "America/", "Antarctica/", "Arctic/", "Asia/",
        "Atlantic/", "Australia/", "Europe/", "Indian/", "Pacific/"
    ]
    private static let disallowedRuleNames: Set<String> = [
        "CET", "EET", "MET", "WET", "EST", "MST", "HST"
    ]
    private static let etcOffsetPattern = #"\AEtc/GMT[+-]\d{1,2}\z"#
    private static let fixedOffsetPattern = #"\A(?:GMT|UTC|UT)?[+-]\d{1,2}(?::?\d{2})?(?::?\d{2})?\z"#
    private static let posixRulePattern = #"\A[A-Z]{3}\d[A-Z]{3}\z"#

    private var method: HTTPMethod {
        switch self {
        case .submitApplication: .post
        default: .get
        }
    }

    private var path: String {
        switch self {
        case .studies, .searchStudies, .study,
             .myApplicationStatus, .applicationForm, .submitApplication:
            "studies"
        case .myStudies:
            "me/studies"
        }
    }

    private var headers: HTTPHeaders { [.accept("application/json")] }

    /// Normalizes a device time zone identifier to match backend `TimeZoneIds.normalize`.
    /// Common aliases (e.g. `ROK`, `US/Pacific`, `Etc/UTC`, `GMT`) are mapped to canonical IDs.
    /// After alias normalization, only `"UTC"` or standard IANA continent/ocean areas (`Africa/`, `America/`,
    /// `Antarctica/`, `Arctic/`, `Asia/`, `Atlantic/`, `Australia/`, `Europe/`, `Indian/`, `Pacific/`)
    /// are accepted so legacy/non-standard Foundation IDs (`US/Pacific-New`, `Canada/East-Saskatchewan`)
    /// never cause HTTP 400 on STAGE. Unrecognized, fixed-offset, or rule-only IDs return `nil` so
    /// `?timeZone=` is omitted and the server safely falls back to the member's profile or `Asia/Seoul`.
    static func normalizedTimeZoneQueryValue(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxTimeZoneLength else { return nil }
        if utcAliases.contains(trimmed) {
            return "UTC"
        }
        if trimmed.hasPrefix("SystemV/") || disallowedRuleNames.contains(trimmed) {
            return nil
        }
        if trimmed.range(of: etcOffsetPattern, options: .regularExpression) != nil
            || trimmed.range(of: fixedOffsetPattern, options: .regularExpression) != nil
            || trimmed.range(of: posixRulePattern, options: .regularExpression) != nil {
            return nil
        }
        let candidate = linkAliases[trimmed] ?? trimmed
        guard candidate.count <= maxTimeZoneLength else { return nil }
        guard allowedAreaPrefixes.contains(where: { candidate.hasPrefix($0) }) else {
            return nil
        }
        let segments = candidate.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count >= 2, !segments.contains(where: \.isEmpty) else {
            return nil
        }
        guard TimeZone(identifier: candidate) != nil else {
            return nil
        }
        return candidate
    }

    func asURLRequest() throws -> URLRequest {
        var url = Self.baseURL.appending(path: path)
        switch self {
        case let .study(id, timeZone):
            url = url.appending(path: id)
            if let validTimeZone = Self.normalizedTimeZoneQueryValue(timeZone) {
                var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
                components.queryItems = [URLQueryItem(name: "timeZone", value: validTimeZone)]
                url = components.url!
            }
        case let .studies(offset, limit, timeZone):
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            var items = [
                URLQueryItem(name: "status", value: "RECRUITING"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "limit", value: String(limit))
            ]
            if let validTimeZone = Self.normalizedTimeZoneQueryValue(timeZone) {
                items.append(URLQueryItem(name: "timeZone", value: validTimeZone))
            }
            components.queryItems = items
            url = components.url!
        case let .searchStudies(query, offset, limit, timeZone):
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            var items = [
                URLQueryItem(name: "keyword", value: query.keyword),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "limit", value: String(limit))
            ]
            if let phase = query.phase {
                items.append(URLQueryItem(name: "status", value: phase.rawValue))
            }
            if let category = query.category {
                items.append(URLQueryItem(name: "category", value: category.rawValue))
            }
            if let validTimeZone = Self.normalizedTimeZoneQueryValue(timeZone) {
                items.append(URLQueryItem(name: "timeZone", value: validTimeZone))
            }
            components.queryItems = items
            url = components.url!
        case .myStudies:
            break
        case let .myApplicationStatus(studyID, _):
            url = url.appending(path: studyID).appending(path: "applications").appending(path: "me")
        case let .applicationForm(studyID):
            url = url.appending(path: studyID).appending(path: "application-form")
        case let .submitApplication(studyID, _, _):
            url = url.appending(path: studyID).appending(path: "applications")
        }
        var request = URLRequest(url: url)
        request.method = method
        request.headers = headers
        switch self {
        case let .myStudies(accessToken):
            let token = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { throw RepositoryError.unauthorized }
            request.headers.add(.authorization(bearerToken: token))
        case let .myApplicationStatus(_, accessToken):
            let token = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { throw StudyApplicationError.unauthorized }
            request.headers.add(.authorization(bearerToken: token))
        case let .submitApplication(_, accessToken, body):
            let token = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { throw StudyApplicationError.unauthorized }
            request.headers.add(.authorization(bearerToken: token))
            request.headers.add(.contentType("application/json"))
            request.httpBody = try body.encodeJSONData()
        default:
            break
        }
        return request
    }
}
