import XCTest
@testable import studyclub

final class StudyDetailMapperTests: XCTestCase {
    func testMapsThumbnailAndFractionalDate() throws {
        let detail = try makeDTO(
            thumbnailURL: URL(string: "https://example.com/thumbnail.png"),
            startAt: "2026-10-15T00:00:00.123Z"
        ).toDomain()

        XCTAssertEqual(detail.id, "42")
        XCTAssertEqual(detail.thumbnailURL?.absoluteString, "https://example.com/thumbnail.png")
        XCTAssertEqual(try XCTUnwrap(detail.startAt).timeIntervalSince1970, 1_792_022_400.123, accuracy: 0.001)
    }

    func testMapsClosedStudyWithNullRecruitmentStatus() throws {
        let detail = try makeDTO(category: .algorithm, status: .closed, recruitStatus: nil).toDomain()
        XCTAssertEqual(detail.category, .algorithm)
        XCTAssertEqual(detail.status, .closed)
        XCTAssertNil(detail.recruitStatus)
    }

    func testPreservesBackendLifecycleValues() throws {
        for status in [StudyStatus.draft, .open, .ongoing, .ended, .closed] {
            let detail = try makeDTO(status: status).toDomain()
            XCTAssertEqual(detail.status, status)
        }
    }

    func testMapsBackendDetailContractToDomain() throws {
        let detail = try makeDTO().toDomain()

        XCTAssertEqual(detail.id, "42")
        XCTAssertEqual(detail.category, .software)
        XCTAssertEqual(detail.studyKind, .study)
        XCTAssertEqual(detail.recruitStatus, .recruiting)
        XCTAssertEqual(detail.capacity, 20)
        XCTAssertNotNil(detail.startAt)
    }

    func testOptionalContentUsesEmptyDisplayValues() throws {
        let detail = try makeDTO(description: nil, curriculum: nil, capacity: nil).toDomain()

        XCTAssertEqual(detail.description, "")
        XCTAssertEqual(detail.curriculum, "")
        XCTAssertNil(detail.capacity)
    }

    func testMapsBetaFieldsWhenPresent() throws {
        let formatted = FormattedInstantDTO(
            instant: "2026-10-10T11:00:00Z",
            displayTimeZone: "Asia/Seoul",
            localDate: "2026-10-10",
            localTime: "20:00",
            clock24: true,
            abbreviation: "KST",
            offsetLabel: "UTC+09:00",
            dDay: nil
        )
        let detail = try StudyDetailDTO(
            id: 42,
            title: "베타 스터디",
            description: "설명",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "1주차",
            capacity: 10,
            recruitDeadlineAt: "2026-10-01T14:59:59Z",
            startAt: "2026-10-14T15:00:00Z",
            endAt: "2026-12-14T15:00:00Z",
            phase: .upcoming,
            canApply: false,
            displayTimeZone: "Asia/Seoul",
            schedule: "매주 목 20:00",
            recruitmentTimeZoneLabel: "한국 / 미국 서부",
            endDate: "2026-12-14",
            startAtFormatted: formatted,
            recruitDeadlineFormatted: formatted,
            kickoffAt: "2026-10-10T11:00:00Z",
            kickoffAtFormatted: formatted
        ).toDomain()

        XCTAssertEqual(detail.phase, .upcoming)
        XCTAssertEqual(detail.canApply, false)
        XCTAssertEqual(detail.displayTimeZone, "Asia/Seoul")
        XCTAssertEqual(detail.schedule, "매주 목 20:00")
        XCTAssertEqual(detail.recruitmentTimeZoneLabel, "한국 / 미국 서부")
        XCTAssertEqual(detail.endDate, "2026-12-14")
        XCTAssertEqual(detail.startAtFormatted, formatted.toDomain())
        XCTAssertEqual(detail.recruitDeadlineFormatted, formatted.toDomain())
        XCTAssertEqual(detail.kickoffAtFormatted, formatted.toDomain())
        XCTAssertNotNil(detail.kickoffAt)
    }

    func testRejectsInvalidDateWhileBadKickoffAtIsNonFatal() throws {
        XCTAssertThrowsError(try makeDTO(startAt: "not-a-date").toDomain()) { error in
            XCTAssertEqual(error as? RepositoryError, .invalidData)
        }
        let detail = try makeDTO(kickoffAt: "bad-kickoff").toDomain()
        XCTAssertNil(detail.kickoffAt)
    }

    func testRejectsInvalidIdentityAndCapacity() {
        XCTAssertThrowsError(try makeDTO(id: 0).toDomain())
        XCTAssertThrowsError(try makeDTO(capacity: 0).toDomain())
    }

    private func makeDTO(
        id: Int = 42,
        description: String? = "설명",
        category: StudyCategory = .software,
        thumbnailURL: URL? = nil,
        status: StudyStatus = .open,
        recruitStatus: RecruitStatus? = .recruiting,
        curriculum: String? = "1주차",
        capacity: Int? = 20,
        startAt: String? = "2026-10-15T00:00:00Z",
        kickoffAt: String? = nil
    ) -> StudyDetailDTO {
        StudyDetailDTO(
            id: id,
            title: "백엔드 스터디",
            description: description,
            category: category,
            studyKind: .study,
            thumbnailURL: thumbnailURL,
            status: status,
            recruitStatus: recruitStatus,
            curriculum: curriculum,
            capacity: capacity,
            recruitDeadlineAt: "2026-10-01T00:00:00Z",
            startAt: startAt,
            endAt: "2026-12-15T00:00:00Z",
            kickoffAt: kickoffAt
        )
    }
}
