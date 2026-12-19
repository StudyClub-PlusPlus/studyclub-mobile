import XCTest
@testable import studyclub

/// Small synthetic contracts for public list and detail decoding across PROD (`main`) and STAGE (`beta`).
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

    func testDecodesBothProdMainAndStageBetaListResponses() throws {
        let mainJSON = """
        {
          "items": [
            {
              "studyId": 10,
              "category": "SOFTWARE",
              "title": "PROD 스터디",
              "oneLineSummary": "요약",
              "currentApplicants": 4,
              "capacity": 10,
              "phase": "RECRUITING",
              "closingSoon": false
            }
          ],
          "total": 1,
          "offset": 0
        }
        """
        let mainResponse = try JSONDecoder().decode(StudyListResponseDTO.self, from: Data(mainJSON.utf8))
        XCTAssertNil(mainResponse.displayTimeZone)
        let mainStudy = try XCTUnwrap(mainResponse.items.first).toDomain()
        XCTAssertEqual(mainStudy.id, "10")
        XCTAssertNil(mainStudy.schedule)
        XCTAssertNil(mainStudy.startAtFormatted)

        let betaJSON = """
        {
          "items": [
            {
              "studyId": 11,
              "category": "ALGORITHM",
              "title": "BETA 시작 예정 스터디",
              "oneLineSummary": "요약",
              "currentApplicants": 8,
              "capacity": 8,
              "phase": "UPCOMING",
              "closingSoon": false,
              "schedule": "매주 화 21:00",
              "recruitmentTimeZoneLabel": "한국 / 미국 서부",
              "canApply": false,
              "startAtFormatted": {
                "instant": "2026-10-14T15:00:00Z",
                "displayTimeZone": "Asia/Seoul",
                "localDate": "2026-10-15",
                "localTime": "00:00",
                "clock24": true,
                "abbreviation": "KST",
                "offsetLabel": "UTC+09:00",
                "dDay": null
              },
              "recruitDeadlineFormatted": {
                "instant": "2026-10-10T14:59:59Z",
                "displayTimeZone": "Asia/Seoul",
                "localDate": "2026-10-10",
                "localTime": "23:59",
                "clock24": true,
                "abbreviation": "KST",
                "offsetLabel": "UTC+09:00",
                "dDay": 3
              },
              "kickoffAt": "2026-10-12T11:00:00Z",
              "kickoffAtFormatted": {
                "instant": "2026-10-12T11:00:00Z",
                "displayTimeZone": "Asia/Seoul",
                "localDate": "2026-10-12",
                "localTime": "20:00",
                "clock24": true,
                "abbreviation": "KST",
                "offsetLabel": "UTC+09:00",
                "dDay": null
              }
            }
          ],
          "total": 1,
          "offset": 0,
          "limit": 20,
          "displayTimeZone": "Asia/Seoul"
        }
        """
        let betaResponse = try JSONDecoder().decode(StudyListResponseDTO.self, from: Data(betaJSON.utf8))
        XCTAssertEqual(betaResponse.displayTimeZone, "Asia/Seoul")
        let betaStudy = try XCTUnwrap(betaResponse.items.first).toDomain()
        XCTAssertEqual(betaStudy.phase, .upcoming)
        XCTAssertEqual(betaStudy.schedule, "매주 화 21:00")
        XCTAssertEqual(betaStudy.recruitmentTimeZoneLabel, "한국 / 미국 서부")
        XCTAssertEqual(betaStudy.canApply, false)
        XCTAssertEqual(betaStudy.startAtFormatted?.localDate, "2026-10-15")
        XCTAssertEqual(betaStudy.recruitDeadlineFormatted?.dDay, 3)
        XCTAssertEqual(betaStudy.kickoffAtFormatted?.localTime, "20:00")
        XCTAssertNotNil(betaStudy.kickoffAt)
    }

    func testDecodesStageBetaDetailResponseWithFormattedInstantsAndEndDate() throws {
        let betaDetailJSON = """
        {
          "id": 88,
          "title": "타임존 스터디",
          "description": "## 소개",
          "category": "SOFTWARE",
          "studyKind": "STUDY",
          "status": "OPEN",
          "recruitStatus": "RECRUITING",
          "phase": "UPCOMING",
          "canApply": false,
          "displayTimeZone": "America/Los_Angeles",
          "schedule": "매주 목 19:00",
          "recruitmentTimeZoneLabel": "동시",
          "capacity": 12,
          "startAt": "2026-10-15T07:00:00Z",
          "endAt": "2026-12-15T08:00:00Z",
          "endDate": "2026-12-14",
          "startAtFormatted": {
            "instant": "2026-10-15T07:00:00Z",
            "displayTimeZone": "America/Los_Angeles",
            "localDate": "2026-10-15",
            "localTime": "00:00",
            "clock24": true,
            "abbreviation": "PDT",
            "offsetLabel": "UTC-07:00",
            "dDay": null
          },
          "kickoffAt": "2026-10-13T02:00:00Z",
          "kickoffAtFormatted": {
            "instant": "2026-10-13T02:00:00Z",
            "displayTimeZone": "America/Los_Angeles",
            "localDate": "2026-10-12",
            "localTime": "19:00",
            "clock24": true,
            "abbreviation": "PDT",
            "offsetLabel": "UTC-07:00",
            "dDay": null
          }
        }
        """
        let detail = try JSONDecoder().decode(StudyDetailDTO.self, from: Data(betaDetailJSON.utf8)).toDomain()
        XCTAssertEqual(detail.id, "88")
        XCTAssertEqual(detail.phase, .upcoming)
        XCTAssertEqual(detail.canApply, false)
        XCTAssertEqual(detail.displayTimeZone, "America/Los_Angeles")
        XCTAssertEqual(detail.schedule, "매주 목 19:00")
        XCTAssertEqual(detail.recruitmentTimeZoneLabel, "동시")
        XCTAssertEqual(detail.endDate, "2026-12-14")
        XCTAssertEqual(detail.startAtFormatted?.abbreviation, "PDT")
        XCTAssertEqual(detail.kickoffAtFormatted?.localDate, "2026-10-12")
        XCTAssertEqual(detail.kickoffAtFormatted?.localTime, "19:00")
        XCTAssertNotNil(detail.kickoffAt)
    }

    private func decode(extra: String, id: Int = 42) throws -> StudyDetailDTO {
        let json = """
        {"id":\(id),"title":"스터디","category":"SOFTWARE","studyKind":"STUDY","status":"OPEN"\(extra)}
        """
        return try JSONDecoder().decode(StudyDetailDTO.self, from: Data(json.utf8))
    }
}
