import XCTest
@testable import studyclub

@MainActor
final class MyStudiesListDisplayTests: XCTestCase {
    func testDuplicateIdentifiersKeepFirstPositionAndLastDisplayValue() {
        let first = card("12", "이전 제목")
        let second = card("24", "다른 스터디")
        let revised = card("12", "변경된 제목")
        let model = MyStudiesListViewModel(state: .content, items: [first, second, revised])
        XCTAssertEqual(model.items.map(\.id), ["12", "24"])
        XCTAssertEqual(model.items.first?.title, "변경된 제목")
    }

    func testSelectionRejectsRemovedIdentityAndGuestClearsPrivateDisplay() {
        let model = MyStudiesListViewModel(state: .content, items: [card("12", "이전 스터디")])
        XCTAssertEqual(model.selectedStudyID("12"), "12")
        model.update(state: .content, items: [card("24", "새 스터디")])
        XCTAssertNil(model.selectedStudyID("12"))
        XCTAssertEqual(model.selectedStudyID("24"), "24")
        model.update(state: .guest)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertNil(model.selectedStudyID("24"))
    }

    func testMapsRoleAndCaptainPrecedenceToKoreanDisplayText() async {
        let studies = [
            makeStudy(id: "1", relation: .ongoing, role: .leader, captain: true),
            makeStudy(id: "2", relation: .ongoing, role: .member, captain: true),
            makeStudy(id: "3", relation: .ongoing, role: .leader, captain: false),
            makeStudy(id: "4", relation: .ongoing, role: .member, captain: false)
        ]
        let items = await loadItems(studies)
        XCTAssertEqual(items.map(\.memberText), ["캡틴", "캡틴", "네비게이터", "크루"])
    }

    func testMapsAllRelationsToKoreanDisplayText() async {
        let studies = [
            makeStudy(id: "1", relation: .upcoming, role: .member, captain: false),
            makeStudy(id: "2", relation: .ongoing, role: .member, captain: false),
            makeStudy(id: "3", relation: .completed, role: .member, captain: false),
            makeStudy(id: "4", relation: .withdrawn, role: .member, captain: false)
        ]
        let items = await loadItems(studies)
        XCTAssertEqual(items.map(\.statusText), ["시작 전", "참여 중", "완주", "참여 중단"])
    }

    func testFiltersOutDeletedParticipationsFromVisibleCards() async {
        let studies = [
            makeStudy(id: "1", relation: .ongoing, status: .active, role: .member, captain: false),
            makeStudy(id: "2", relation: .withdrawn, status: .deleted, role: .member, captain: false),
            makeStudy(id: "3", relation: .completed, status: .completed, role: .leader, captain: true)
        ]
        let items = await loadItems(studies)
        XCTAssertEqual(items.map(\.id), ["1", "3"])
        XCTAssertEqual(items.map(\.memberText), ["크루", "캡틴"])
        XCTAssertEqual(items.map(\.statusText), ["참여 중", "완주"])
    }

    private func loadItems(_ studies: [MyStudy]) async -> [StudyCardCellViewModel] {
        let repository = StubMyStudiesRepository(studies: studies)
        let model = MyStudiesListViewModel(repository: repository, isFeatureEnabled: true, member: Member(nickname: "회원"))
        for _ in 0..<500 {
            if model.state == .content { return model.items }
            await Task.yield()
        }
        XCTFail("Expected MyStudiesListViewModel to reach .content")
        return model.items
    }

    private func makeStudy(
        id: String,
        relation: MyStudyRelation,
        status: ParticipantStatus = .active,
        role: ParticipantRole,
        captain: Bool
    ) -> MyStudy {
        MyStudy(
            id: id,
            title: "스터디 \(id)",
            category: .software,
            studyKind: .study,
            startAt: nil,
            endAt: nil,
            relation: relation,
            participantStatus: status,
            participantRole: role,
            captain: captain,
            discordChannelUrl: nil,
            driveUrl: nil,
            attendanceRate: nil,
            meetings: []
        )
    }

    private func card(_ id: String, _ title: String) -> StudyCardCellViewModel {
        .init(id: id, category: "백엔드", title: title, summary: "", memberText: "크루", statusText: "참여 중")
    }
}

private actor StubMyStudiesRepository: RepositoryProtocol {
    let studies: [MyStudy]

    init(studies: [MyStudy]) {
        self.studies = studies
    }

    func fetchStudies(offset: Int) async throws -> StudyPage { throw RepositoryError.unavailable }
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage { throw RepositoryError.unavailable }
    func fetchStudy(id: Study.ID) async throws -> StudyDetail { throw RepositoryError.unavailable }
    func fetchMyStudies() async throws -> [MyStudy] { studies }
}
