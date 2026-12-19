import XCTest
@testable import studyclub

final class StudyRouterTests: XCTestCase {
    func testSearchDefaultsToAllPublicStudiesWithoutAuthentication() throws {
        let request = try StudyRouter.searchStudies(
            query: StudySearchQuery(keyword: "한글 & Swift"), offset: 20, limit: 20
        ).asURLRequest()
        let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })

        XCTAssertEqual(components.path, "/api/studies")
        XCTAssertEqual(items["keyword"], "한글 & Swift")
        XCTAssertEqual(items["offset"], "20")
        XCTAssertEqual(items["limit"], "20")
        XCTAssertNil(items["status"])
        XCTAssertNil(items["category"])
        XCTAssertNil(items["timeZone"])
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testSearchUsesCurrentPhaseAndCategoryContract() throws {
        let request = try StudyRouter.searchStudies(
            query: StudySearchQuery(keyword: "앱", phase: .closed, category: .software), offset: 0, limit: 20
        ).asURLRequest()
        let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })

        XCTAssertEqual(items["status"], "CLOSED")
        XCTAssertEqual(items["category"], "SOFTWARE")
    }

    func testDetailRequestUsesBackendStudyPath() throws {
        let request = try StudyRouter.study(id: "42").asURLRequest()

        XCTAssertEqual(request.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testTimeZoneNormalizationAndAttachmentAcrossPublicRoutes() throws {
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("Asia/Seoul"), "Asia/Seoul")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("  America/Los_Angeles \n"), "America/Los_Angeles")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("ROK"), "Asia/Seoul")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("US/Pacific"), "America/Los_Angeles")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("UTC"), "UTC")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("Etc/UTC"), "UTC")
        XCTAssertEqual(StudyRouter.normalizedTimeZoneQueryValue("GMT"), "UTC")

        let invalidZones = [
            "",
            "   ",
            "Etc/GMT+9",
            "Etc/GMT-5",
            "SystemV/PST8PDT",
            "PST8PDT",
            "CET",
            "EET",
            "MET",
            "WET",
            "EST",
            "MST",
            "HST",
            "+09:00",
            "GMT+09:00",
            "GMT+9",
            "UTC+09:00",
            "US/Pacific-New",
            "Canada/East-Saskatchewan",
            "Invalid/Zone",
            String(repeating: "A", count: 65)
        ]
        for invalid in invalidZones {
            XCTAssertNil(StudyRouter.normalizedTimeZoneQueryValue(invalid), "Expected nil for \(invalid)")
        }

        let validStudies = try StudyRouter.studies(offset: 0, limit: 20, timeZone: "Etc/UTC").asURLRequest()
        let validStudiesItems = try queryItems(of: validStudies)
        XCTAssertEqual(validStudiesItems["timeZone"], "UTC")

        let invalidStudies = try StudyRouter.studies(offset: 0, limit: 20, timeZone: "Etc/GMT+9").asURLRequest()
        let invalidStudiesItems = try queryItems(of: invalidStudies)
        XCTAssertNil(invalidStudiesItems["timeZone"])

        let validSearch = try StudyRouter.searchStudies(
            query: StudySearchQuery(keyword: "스위프트", phase: .upcoming),
            offset: 0,
            limit: 20,
            timeZone: "Asia/Seoul"
        ).asURLRequest()
        let validSearchItems = try queryItems(of: validSearch)
        XCTAssertEqual(validSearchItems["status"], "UPCOMING")
        XCTAssertEqual(validSearchItems["timeZone"], "Asia/Seoul")

        let invalidSearch = try StudyRouter.searchStudies(
            query: StudySearchQuery(keyword: "스위프트"),
            offset: 0,
            limit: 20,
            timeZone: "PST8PDT"
        ).asURLRequest()
        XCTAssertNil(try queryItems(of: invalidSearch)["timeZone"])

        let validDetail = try StudyRouter.study(id: "42", timeZone: "GMT").asURLRequest()
        XCTAssertEqual(try queryItems(of: validDetail)["timeZone"], "UTC")

        let invalidDetail = try StudyRouter.study(id: "42", timeZone: "CET").asURLRequest()
        XCTAssertEqual(invalidDetail.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42")

        let legacyRejectedDetail = try StudyRouter.study(id: "42", timeZone: "US/Pacific-New").asURLRequest()
        XCTAssertEqual(legacyRejectedDetail.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42")

        let legacyRejectedList = try StudyRouter.studies(offset: 0, limit: 20, timeZone: "Canada/East-Saskatchewan").asURLRequest()
        XCTAssertNil(try queryItems(of: legacyRejectedList)["timeZone"])
    }

    func testMemberListUsesSharedAPIBaseAndBearerAuthorization() throws {
        let request = try StudyRouter.myStudies(accessToken: " test-token \n").asURLRequest()

        XCTAssertEqual(request.url?.absoluteString, "\(APIHost.root.absoluteString)/api/me/studies")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
    }

    func testMemberListRejectsMissingBearerToken() {
        XCTAssertThrowsError(try StudyRouter.myStudies(accessToken: " \n\t ").asURLRequest()) { error in
            XCTAssertEqual(error as? RepositoryError, .unauthorized)
        }
    }

    private func queryItems(of request: URLRequest) throws -> [String: String?] {
        let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false))
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
    }
}
