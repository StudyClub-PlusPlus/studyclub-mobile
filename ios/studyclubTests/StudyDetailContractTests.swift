import XCTest
@testable import studyclub

/// Small synthetic contracts for public detail decoding; no live IDs or production-dependent tests.
final class StudyDetailContractTests: XCTestCase {
    func testDecodesValidDetailAndIgnoresUnknownOrLegacyKeys() throws {
        for extra in ["", #", "deliveryFormat": "ONLINE""#, #", "extraField": "ignored""#] {
            let detail = try decode(extra: extra).toDomain()
            XCTAssertEqual(detail.id, "42")
            XCTAssertEqual(detail.title, "스터디")
        }
    }

    func testMissingAndInvalidIdentityStillFail() {
        let missingID = #"{"title":"스터디","category":"SOFTWARE","studyKind":"STUDY","status":"OPEN"}"#
        XCTAssertThrowsError(try JSONDecoder().decode(StudyDetailDTO.self, from: Data(missingID.utf8)))
        XCTAssertThrowsError(try decode(extra: "", id: 0).toDomain())
    }

    private func decode(extra: String, id: Int = 42) throws -> StudyDetailDTO {
        let json = """
        {"id":\(id),"title":"스터디","category":"SOFTWARE","studyKind":"STUDY","status":"OPEN"\(extra)}
        """
        return try JSONDecoder().decode(StudyDetailDTO.self, from: Data(json.utf8))
    }
}
