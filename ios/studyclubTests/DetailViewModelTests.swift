import Combine
import XCTest
@testable import studyclub

@MainActor
final class DetailViewModelTests: XCTestCase {
    func testNilCapacityOmitsOnlyCapacityMetadata() async {
        let repository = DetailRepositoryDouble(capacity: nil)
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let content = expectation(description: "content without capacity")
        let subscription = model.statePublisher.filter { $0 == .content }.prefix(1).sink { _ in content.fulfill() }
        await fulfillment(of: [content], timeout: 2)
        XCTAssertEqual(model.title, "상세 응답")
        XCTAssertEqual(model.metadataText, "스터디")
        withExtendedLifetime(subscription) {}
    }

    func testDisplayValuesAreReadyWhenContentIsPublishedAndInitialLoadRunsOnce() async {
        let repository = DetailRepositoryDouble()
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let content = expectation(description: "content")
        var states: [DetailViewModel.LoadState] = []
        let subscription = model.statePublisher.sink { state in
            states.append(state)
            if state == .content {
                XCTAssertEqual(model.title, "상세 응답")
                XCTAssertEqual(model.category, "소프트웨어")
                XCTAssertEqual(model.descriptionText, "전체 설명")
                XCTAssertEqual(model.metadataText, "스터디  ·  정원 8명")
                XCTAssertEqual(model.recruitStatusText, "모집 중")
                XCTAssertEqual(model.curriculum, "")
                XCTAssertEqual(model.scheduleText, "2026. 10. 15. - 2026. 12. 15.")
                content.fulfill()
            }
        }
        await fulfillment(of: [content], timeout: 2)
        let ids = await repository.requestedIDs
        XCTAssertEqual(ids, ["selected"])
        XCTAssertEqual(states, [.loading, .content])
        withExtendedLifetime(subscription) {}
    }

    func testScheduleTextUsesServerEndDateAndStartAtFormattedWhenAvailable() {
        let detail = StudyDetail(
            id: "beta",
            title: "베타",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 10,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-15T15:00:00Z", strategy: .iso8601),
            displayTimeZone: "Asia/Seoul",
            schedule: "매주 목 20:00",
            recruitmentTimeZoneLabel: "한국 / 미국 서부",
            endDate: "2026-12-14",
            startAtFormatted: FormattedInstant(
                instant: "2026-10-14T15:00:00Z",
                displayTimeZone: "Asia/Seoul",
                localDate: "2026-10-15",
                localTime: "00:00",
                clock24: true,
                abbreviation: "KST",
                offsetLabel: "UTC+09:00",
                dDay: nil
            ),
            kickoffAtFormatted: FormattedInstant(
                instant: "2026-10-10T11:00:00Z",
                displayTimeZone: "Asia/Seoul",
                localDate: "2026-10-10",
                localTime: "20:00",
                clock24: true,
                abbreviation: "KST",
                offsetLabel: "UTC+09:00",
                dDay: nil
            )
        )

        XCTAssertEqual(
            DetailViewModel.scheduleText(for: detail),
            "2026. 10. 15. - 2026. 12. 14.  ·  매주 목 20:00\n킥오프 2026. 10. 10. 20:00 KST"
        )
    }

    func testScheduleTextSubtractsOneMillisecondWhenProdEndAtIsMidnightInDisplayTimeZone() {
        // 2026-10-14T15:00:00Z = 2026-10-15 00:00:00 KST
        // 2026-12-14T15:00:00Z = 2026-12-15 00:00:00 KST (backend toEnd exclusive midnight -> lastDay is 2026-12-14)
        let kstMidnightStudy = StudyDetail(
            id: "prod-kst",
            title: "PROD KST",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-14T15:00:00Z", strategy: .iso8601)
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: kstMidnightStudy),
            "2026. 10. 15. - 2026. 12. 14."
        )

        // UTC midnight endAt with displayTimeZone = "UTC"
        let utcMidnightStudy = StudyDetail(
            id: "prod-utc",
            title: "PROD UTC",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-15T00:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-15T00:00:00Z", strategy: .iso8601),
            displayTimeZone: "UTC"
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: utcMidnightStudy),
            "2026. 10. 15. - 2026. 12. 14."
        )

        // DST spring-forward in America/Santiago (2026-09-06 01:00:00 -03:00 = 2026-09-06T04:00:00Z -> -1ms = 2026-09-05)
        let santiagoSpringForward = StudyDetail(
            id: "santiago-dst",
            title: "Santiago DST",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-08-01T04:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-09-06T04:00:00Z", strategy: .iso8601),
            displayTimeZone: "America/Santiago"
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: santiagoSpringForward),
            "2026. 8. 1. - 2026. 9. 5."
        )

        // 23:59:59 KST keeps the same day after -1ms
        let endOfDayStudy = StudyDetail(
            id: "eod-kst",
            title: "EOD KST",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-14T14:59:59Z", strategy: .iso8601),
            displayTimeZone: "Asia/Seoul"
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: endOfDayStudy),
            "2026. 10. 15. - 2026. 12. 14."
        )

        // Same-instant startAt == endAt guard does not subtract 1ms into previous day
        let sameInstantStudy = StudyDetail(
            id: "same-instant",
            title: "Same Instant",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            displayTimeZone: "Asia/Seoul"
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: sameInstantStudy),
            "2026. 10. 15. - 2026. 10. 15."
        )

        // startAt == nil with endDate or endAt
        let endOnlyStudy = StudyDetail(
            id: "end-only",
            title: "End Only",
            description: "",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: nil,
            endAt: try! Date("2026-12-14T15:00:00Z", strategy: .iso8601),
            displayTimeZone: "Asia/Seoul"
        )
        XCTAssertEqual(
            DetailViewModel.scheduleText(for: endOnlyStudy),
            "~ 2026. 12. 14."
        )
    }

    func testPhaseStatusParityAcrossAllFourPhasesAndNilPhaseFallback() async {
        let cases: [(StudyPhase?, RecruitStatus?, String)] = [
            (.recruiting, .closed, "모집 중"),
            (.upcoming, .closed, "시작 예정"),
            (.ongoing, .recruiting, "진행 중"),
            (.closed, .recruiting, "종료"),
            (nil, .recruiting, "모집 중"),
            (nil, .closed, "모집 마감"),
            (nil, nil, "")
        ]

        for (phase, recruitStatus, expected) in cases {
            let detail = StudyDetail(
                id: "selected",
                title: "단계 테스트",
                description: "설명",
                category: .software,
                studyKind: .study,
                thumbnailURL: nil,
                status: .open,
                recruitStatus: recruitStatus,
                curriculum: "",
                capacity: 8,
                recruitDeadlineAt: nil,
                startAt: nil,
                endAt: nil,
                phase: phase
            )
            let repository = DetailRepositoryDouble(customDetail: detail)
            let model = DetailViewModel(studyID: "selected", repository: repository)
            let content = expectation(description: "content for \(String(describing: phase))")
            let subscription = model.statePublisher.filter { $0 == .content }.prefix(1).sink { _ in content.fulfill() }
            await fulfillment(of: [content], timeout: 2)
            XCTAssertEqual(model.recruitStatusText, expected)
            withExtendedLifetime(subscription) {}
        }
    }

    func testMetadataAndScheduleSurfaceNewMetadataWhenPresent() async {
        let customDetail = StudyDetail(
            id: "selected",
            title: "메타데이터 스터디",
            description: "설명",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: 12,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-14T15:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-14T15:00:00Z", strategy: .iso8601),
            displayTimeZone: "Asia/Seoul",
            schedule: "매주 토 10:00",
            recruitmentTimeZoneLabel: "한국 / 미국 서부",
            endDate: "2026-12-14",
            kickoffAtFormatted: FormattedInstant(
                instant: "2026-10-10T01:00:00Z",
                displayTimeZone: "Asia/Seoul",
                localDate: "2026-10-10",
                localTime: "10:00",
                clock24: true,
                abbreviation: nil,
                offsetLabel: "UTC+09:00",
                dDay: nil
            )
        )
        let repository = DetailRepositoryDouble(customDetail: customDetail)
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let content = expectation(description: "content with metadata")
        let subscription = model.statePublisher.filter { $0 == .content }.prefix(1).sink { _ in content.fulfill() }
        await fulfillment(of: [content], timeout: 2)
        XCTAssertEqual(model.metadataText, "스터디  ·  정원 12명  ·  모집 시간대 한국 / 미국 서부")
        XCTAssertEqual(model.scheduleText, "2026. 10. 15. - 2026. 12. 14.  ·  매주 토 10:00\n킥오프 2026. 10. 10. 10:00 UTC+09:00")
        withExtendedLifetime(subscription) {}
    }

    func testFailureEndsLoadingWithoutAnotherRequest() async {
        let repository = DetailRepositoryDouble(shouldFail: true)
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let failed = expectation(description: "failure")
        let subscription = model.statePublisher.sink { state in
            if state == .failure { failed.fulfill() }
        }
        await fulfillment(of: [failed], timeout: 2)
        XCTAssertEqual(model.currentState, .failure)
        XCTAssertEqual(model.title, "")
        let ids = await repository.requestedIDs
        XCTAssertEqual(ids, ["selected"])
        withExtendedLifetime(subscription) {}
    }

    func testNotFoundShowsEmptyState() async {
        let repository = DetailRepositoryDouble(error: .notFound)
        let model = DetailViewModel(studyID: "missing", repository: repository)
        let empty = expectation(description: "empty")
        let subscription = model.statePublisher.sink { state in
            if state == .empty { empty.fulfill() }
        }
        await fulfillment(of: [empty], timeout: 2)
        XCTAssertEqual(model.currentState, .empty)
        withExtendedLifetime(subscription) {}
    }

    func testInvalidDataShowsEmptyState() async {
        let repository = DetailRepositoryDouble(error: .invalidData)
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let empty = expectation(description: "invalid detail is empty")
        let subscription = model.statePublisher.sink { state in
            if state == .empty { empty.fulfill() }
        }
        await fulfillment(of: [empty], timeout: 2)
        XCTAssertEqual(model.currentState, .empty)
        XCTAssertEqual(model.title, "")
        withExtendedLifetime(subscription) {}
    }

    func testMismatchedIdentityShowsEmptyInsteadOfContent() async {
        let repository = DetailRepositoryDouble(returnedID: "other")
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let empty = expectation(description: "mismatched detail is empty")
        let subscription = model.statePublisher.sink { state in
            if state == .empty { empty.fulfill() }
        }
        await fulfillment(of: [empty], timeout: 2)
        XCTAssertEqual(model.currentState, .empty)
        XCTAssertEqual(model.title, "")
        let ids = await repository.requestedIDs
        XCTAssertEqual(ids, ["selected"])
        withExtendedLifetime(subscription) {}
    }

    func testSubscriberReceivesContentAfterRequestHasAlreadyFinished() async {
        let repository = DetailRepositoryDouble()
        let model = DetailViewModel(studyID: "selected", repository: repository)
        let loaded = expectation(description: "loaded before binding")
        let initialSubscription = model.statePublisher.sink { state in
            if state == .content { loaded.fulfill() }
        }
        await fulfillment(of: [loaded], timeout: 2)
        initialSubscription.cancel()

        var receivedStates: [DetailViewModel.LoadState] = []
        let lateSubscription = model.statePublisher.sink { state in
            receivedStates.append(state)
            XCTAssertEqual(model.title, "상세 응답")
        }
        XCTAssertEqual(receivedStates, [.content])
        let ids = await repository.requestedIDs
        XCTAssertEqual(ids, ["selected"])
        withExtendedLifetime(lateSubscription) {}
    }
}

private actor DetailRepositoryDouble: RepositoryProtocol {
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage {
        throw RepositoryError.unavailable
    }

    private(set) var requestedIDs: [Study.ID] = []
    let error: RepositoryError?
    let returnedID: Study.ID?
    let capacity: Int?
    let customDetail: StudyDetail?

    init(
        shouldFail: Bool = false,
        error: RepositoryError? = nil,
        returnedID: Study.ID? = nil,
        capacity: Int? = 8,
        customDetail: StudyDetail? = nil
    ) {
        self.error = error ?? (shouldFail ? .unavailable : nil)
        self.returnedID = returnedID
        self.capacity = capacity
        self.customDetail = customDetail
    }

    func fetchStudies(offset: Int) async throws -> StudyPage {
        XCTFail("Detail must not fetch the list")
        return StudyPage(studies: [], totalCount: 0, offset: offset)
    }

    func fetchStudy(id: Study.ID) async throws -> StudyDetail {
        requestedIDs.append(id)
        if let error { throw error }
        if let customDetail { return customDetail }
        return StudyDetail(
            id: returnedID ?? id,
            title: "상세 응답",
            description: "전체 설명",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: "",
            capacity: capacity,
            recruitDeadlineAt: nil,
            startAt: try! Date("2026-10-15T00:00:00Z", strategy: .iso8601),
            endAt: try! Date("2026-12-15T00:00:00Z", strategy: .iso8601)
        )
    }

    func fetchMyStudies() async throws -> [MyStudy] { throw RepositoryError.unavailable }
}
