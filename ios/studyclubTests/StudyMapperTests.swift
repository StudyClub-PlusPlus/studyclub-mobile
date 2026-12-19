import XCTest
@testable import studyclub

final class StudyMapperTests: XCTestCase {
    func testMapsNumericIDAndNullableCapacityWithoutInventingFields() {
        let dto = makeDTO(capacity: nil)
        let study = dto.toDomain()
        XCTAssertEqual(study.id, "42")
        XCTAssertEqual(study.category, .software)
        XCTAssertEqual(study.summary, "요약")
        XCTAssertNil(study.capacity)
        XCTAssertEqual(study.participantCount, 3)
        XCTAssertEqual(StudyCardCellViewModel(study: study).memberText, "참여 3명 · 정원 제한 없음")
    }

    func testCountAboveCapacityRemainsValidAndKnownOtherPhaseIsDisplayed() {
        let study = makeDTO(count: 9, capacity: 8, phase: .ongoing).toDomain()
        XCTAssertEqual(study.participantCount, 9)
        XCTAssertEqual(StudyCardCellViewModel(study: study).statusText, "진행 중")
    }

    func testUpcomingPhaseDisplaysStartPlannedText() {
        let study = makeDTO(phase: .upcoming, closingSoon: true).toDomain()
        XCTAssertEqual(StudyCardCellViewModel(study: study).statusText, "시작 예정")
    }

    func testClosingSoonIsNotDisplayedForClosedPhase() {
        let study = makeDTO(phase: .closed, closingSoon: true).toDomain()
        XCTAssertEqual(StudyCardCellViewModel(study: study).statusText, "종료")
    }

    func testCardCellViewModelAppendsCompactScheduleWhenPresent() {
        let study = makeDTO(schedule: " 매주 목 20:00 ", recruitmentTimeZoneLabel: "한국").toDomain()
        XCTAssertEqual(StudyCardCellViewModel(study: study).memberText, "참여 3/8명 · 매주 목 20:00")
    }

    private func makeDTO(
        id: Int = 42,
        title: String = "Swift",
        count: Int = 3,
        capacity: Int? = 8,
        phase: StudyPhase = .recruiting,
        closingSoon: Bool = false,
        schedule: String? = nil,
        recruitmentTimeZoneLabel: String? = nil
    ) -> StudyDTO {
        StudyDTO(
            studyId: id,
            category: .software,
            title: title,
            oneLineSummary: "요약",
            currentApplicants: count,
            capacity: capacity,
            phase: phase,
            closingSoon: closingSoon,
            schedule: schedule,
            recruitmentTimeZoneLabel: recruitmentTimeZoneLabel
        )
    }
}
