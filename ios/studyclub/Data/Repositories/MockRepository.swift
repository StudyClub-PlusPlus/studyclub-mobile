#if DEBUG
import Foundation

struct MockRepository: RepositoryProtocol {
    private final class ApplicationMockStore: @unchecked Sendable {
        private let lock = NSLock()
        private var statuses: [Study.ID: MyApplicationStatus] = [:]
        private var nextApplicationID = 100

        func status(for studyID: Study.ID) -> MyApplicationStatus {
            lock.lock()
            defer { lock.unlock() }
            return statuses[studyID] ?? MyApplicationStatus(
                applied: false,
                applicationID: nil,
                submittedAt: nil,
                withdrawn: false
            )
        }

        func submit(
            study: Study,
            form: ApplicationForm,
            submission: ApplicationSubmission
        ) throws {
            lock.lock()
            defer { lock.unlock() }
            let current = statuses[study.id] ?? MyApplicationStatus(
                applied: false,
                applicationID: nil,
                submittedAt: nil,
                withdrawn: false
            )
            if current.withdrawn {
                throw StudyApplicationError.studyWithdrawn
            }
            if current.applied {
                throw StudyApplicationError.conflict(.alreadyApplied)
            }
            if study.phase != .recruiting {
                throw StudyApplicationError.conflict(.recruitmentClosed)
            }
            if let submittedVersion = submission.questionVersion,
               submittedVersion != form.questionVersion {
                throw StudyApplicationError.formChanged
            }
            if let firstIssue = submission.validate(against: form).first {
                throw StudyApplicationError.invalidInput(
                    field: firstIssue.fieldKey,
                    reason: firstIssue.reason.rawValue
                )
            }
            let id = String(nextApplicationID)
            nextApplicationID += 1
            statuses[study.id] = MyApplicationStatus(
                applied: true,
                applicationID: id,
                submittedAt: Date(),
                withdrawn: false
            )
        }
    }

    private let isStudyApplicationEnabled: @Sendable () -> Bool
    private let applicationStore = ApplicationMockStore()

    init(
        isStudyApplicationEnabled: @escaping @Sendable () -> Bool = {
            DevelopmentSettingsStore().isEnabled(FeatureFlag.studyApplication.definition)
        }
    ) {
        self.isStudyApplicationEnabled = isStudyApplicationEnabled
    }

    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage {
        let matches = (Self.studies + [Self.closedStudy]).filter { study in
            (query.phase == nil || study.phase == query.phase)
                && (query.category == nil || study.category == query.category)
                && (study.title.localizedCaseInsensitiveContains(query.keyword)
                    || study.summary.localizedCaseInsensitiveContains(query.keyword))
        }
        return StudyPage(studies: Array(matches.dropFirst(offset).prefix(20)),
                         totalCount: matches.count, offset: offset)
    }

    func fetchStudies(offset: Int) async throws -> StudyPage {
        StudyPage(studies: Array(Self.studies.dropFirst(offset).prefix(20)),
                  totalCount: Self.studies.count, offset: offset)
    }

    func fetchStudy(id: Study.ID) async throws -> StudyDetail {
        if let detail = Self.details[id] { return detail }
        guard let study = (Self.studies + [Self.closedStudy]).first(where: { $0.id == id }) else {
            throw RepositoryError.notFound
        }
        return Self.makeDetail(study: study, category: study.category,
                               curriculum: "함께 읽기\n실습과 토론\n결과 공유",
                               recruitStatus: study.phase == .recruiting ? .recruiting : .closed)
    }

    func fetchMyStudies() async throws -> [MyStudy] {
        [
            MyStudy(id: "12", title: "DDIA 함께 읽기", category: .software, studyKind: .study,
                    startAt: nil, endAt: nil, relation: .ongoing, participantStatus: .active,
                    participantRole: .member, captain: false, discordChannelUrl: nil, driveUrl: nil,
                    attendanceRate: nil, meetings: []),
            MyStudy(id: "24", title: "Swift로 배우는 앱 개발과 함께 나누는 긴 스터디 제목", category: .software, studyKind: .study,
                    startAt: nil, endAt: nil, relation: .upcoming, participantStatus: .active,
                    participantRole: .leader, captain: false, discordChannelUrl: nil, driveUrl: nil,
                    attendanceRate: nil, meetings: []),
            MyStudy(id: "36", title: "코틀린 코루틴 파헤치기", category: .software, studyKind: .study,
                    startAt: nil, endAt: nil, relation: .completed, participantStatus: .completed,
                    participantRole: .leader, captain: true, discordChannelUrl: nil, driveUrl: nil,
                    attendanceRate: nil, meetings: []),
            MyStudy(id: "48", title: "CS 기초 스터디", category: .other, studyKind: .study,
                    startAt: nil, endAt: nil, relation: .withdrawn, participantStatus: .withdrawn,
                    participantRole: .member, captain: false, discordChannelUrl: nil, driveUrl: nil,
                    attendanceRate: nil, meetings: [])
        ]
    }

    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        guard isStudyApplicationEnabled() else { throw StudyApplicationError.featureUnavailable }
        guard Self.sampleStudy(id: studyID) != nil else { throw StudyApplicationError.notFound }
        return applicationStore.status(for: studyID)
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        guard isStudyApplicationEnabled() else { throw StudyApplicationError.featureUnavailable }
        guard let study = Self.sampleStudy(id: studyID) else { throw StudyApplicationError.notFound }
        return Self.sampleForm(for: study)
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        guard isStudyApplicationEnabled() else { throw StudyApplicationError.featureUnavailable }
        guard let study = Self.sampleStudy(id: studyID) else { throw StudyApplicationError.notFound }
        let form = Self.sampleForm(for: study)
        try applicationStore.submit(study: study, form: form, submission: submission)
    }

    private static func sampleForm(for study: Study) -> ApplicationForm {
        let recruitDeadline = study.phase == .recruiting
            // Fixed future deadline (2030-01-01T00:00:00Z) so mock recruiting forms remain submittable.
            ? Date(timeIntervalSince1970: 1_893_456_000)
            // Fixed past deadline (2026-01-01T00:00:00Z) matching closed mock studies.
            : Date(timeIntervalSince1970: 1_767_225_600)
        return ApplicationForm(
            studyID: study.id,
            title: "\(study.title) 신청",
            description: "매주 함께 학습하고 작은 결과물을 공유하는 스터디예요.",
            schedule: study.schedule,
            recruitDeadline: recruitDeadline,
            category: study.category.rawValue,
            summary: study.summary,
            detail: Self.details[study.id]?.description ?? study.summary,
            questions: Self.sampleApplicationQuestions,
            questionVersion: "mock-v1"
        )
    }

    private static func sampleStudy(id: Study.ID) -> Study? {
        (studies + [closedStudy]).first { $0.id == id }
    }

    private static let sampleApplicationQuestions: [ApplicationQuestion] = [
        ApplicationQuestion(
            id: "goal",
            label: "이번 스터디에서 얻고 싶은 목표",
            type: .text,
            required: true,
            placeholder: "예: UIKit과 Repository 경계를 직접 설계해 보기",
            showInRoster: true
        ),
        ApplicationQuestion(
            id: "motivation",
            label: "지원 동기와 관련 경험",
            type: .textarea,
            required: true,
            placeholder: "자유롭게 작성해 주세요.",
            description: "길지 않아도 괜찮아요."
        ),
        ApplicationQuestion(
            id: "level",
            label: "현재 학습 수준",
            type: .radio,
            required: true,
            options: ["입문", "기초", "중급"],
            allowOther: true
        ),
        ApplicationQuestion(
            id: "interests",
            label: "관심 있는 주제",
            type: .checkbox,
            required: false,
            options: ["아키텍처", "테스트", "동시성"],
            allowOther: true
        ),
        ApplicationQuestion(
            id: "track",
            label: "선호 참여 방식",
            type: .select,
            required: true,
            options: ["발제 참여", "실습 중심", "토론 중심"],
            allowOther: false
        )
    ]

    private static let defaultStudy = Study(
        id: "1", category: .software, title: "UIKit 아키텍처 같이 읽기",
        summary: "작은 예제를 만들며 MVVM과 Repository의 책임을 함께 정리해요.",
        participantCount: 5, capacity: 8, phase: .recruiting, closingSoon: false,
        schedule: "매주 목 20:00",
        recruitmentTimeZoneLabel: "한국 / 미국 서부"
    )

    // Public search also includes studies absent from the recruiting browse list.
    private static let closedStudy = Study(
        id: "9001", category: .software, title: "UIKit 지난 스터디",
        summary: "함께 만든 앱을 돌아보는 종료된 스터디예요.",
        participantCount: 8, capacity: 8, phase: .closed, closingSoon: false
    )

    private static let studies: [Study] = [
        defaultStudy,
        Study(
            id: "2", category: .algorithm, title: "알고리즘 문제 풀이",
            summary: "매주 두 문제를 풀고 풀이의 시간·공간 복잡도를 차분히 비교해요.",
            participantCount: 7, capacity: 8, phase: .recruiting, closingSoon: true
        ),
        Study(
            id: "3", category: .software, title: "확장 가능한 API 설계",
            summary: "실제 서비스 사례를 바탕으로 API 경계와 오류 계약을 설계해요.",
            participantCount: 4, capacity: 10, phase: .recruiting, closingSoon: false
        ),
        Study(
            id: "4", category: .other, title: "모바일 디자인 시스템 실습",
            summary: "토큰부터 접근성까지 작은 컴포넌트 라이브러리를 함께 다듬어요.",
            participantCount: 6, capacity: 9, phase: .recruiting, closingSoon: false
        )
    ] + (5...65).map { number in
        Study(
            id: String(number), category: number.isMultiple(of: 2) ? .software : .algorithm,
            title: "스터디 \(number) · 함께 만드는 작은 프로젝트",
            summary: "매주 학습한 내용을 나누고 작은 결과물을 완성해요.",
            participantCount: number % 8 + 1, capacity: 10,
            phase: .recruiting, closingSoon: number.isMultiple(of: 5)
        )
    }

    private static let defaultDetail = StudyDetail(
        id: defaultStudy.id,
        title: defaultStudy.title,
        description: """
        ## 스터디 소개
        작은 예제를 만들며 **MVVM**과 *Repository* 경계를 함께 정리해요. `Domain`은 외부 프레임워크 없이 순수하게 유지합니다.

        - 매주 핵심 챕터 발제 및 코드 리뷰
        - PR 템플릿과 [공식 문서 가이드](https://developer.apple.com/documentation/uikit) 참고
        - ~~불필요한 추상화~~ 대신 테스트 가능한 구조 지향

        1. 사전 아티클 읽기
        2. 실습 PR 제출 및 상호 리뷰
        """,
        category: .software,
        studyKind: .study,
        thumbnailURL: nil,
        status: .open,
        recruitStatus: .recruiting,
        curriculum: """
        ### 주차별 진행
        1. **레이어 경계**와 `RepositoryProtocol` 설계
        2. `DetailViewModel` 상태 전이 및 동시성 검증
        3. Dynamic Type과 UIKit 오토레이아웃

        ```swift
        protocol RepositoryProtocol: Sendable {
            func fetchStudy(id: Study.ID) async throws -> StudyDetail
        }
        ```
        """,
        capacity: defaultStudy.capacity,
        recruitDeadlineAt: Date(timeIntervalSince1970: 1_790_812_800),
        startAt: Date(timeIntervalSince1970: 1_791_990_000),
        endAt: Date(timeIntervalSince1970: 1_797_260_400),
        phase: .recruiting,
        canApply: true,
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
        kickoffAt: Date(timeIntervalSince1970: 1_791_630_000),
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

    private static let details: [Study.ID: StudyDetail] = [
        "1": defaultDetail,
        "2": makeDetail(study: studies[1], category: .algorithm, curriculum: "그래프 탐색\n동적 계획법\n코드 리뷰", recruitStatus: .closed),
        "3": makeDetail(study: studies[2], category: .software, curriculum: "REST 계약\n관찰 가능성\n장애 대응"),
        "4": makeDetail(study: studies[3], category: .other, curriculum: "디자인 토큰\nDynamic Type\n접근성")
    ]

    private static func makeDetail(
        study: Study,
        category: StudyCategory,
        curriculum: String,
        recruitStatus: RecruitStatus = .recruiting
    ) -> StudyDetail {
        StudyDetail(
            id: study.id,
            title: study.title,
            description: study.summary,
            category: category,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: recruitStatus,
            curriculum: curriculum,
            capacity: study.capacity,
            recruitDeadlineAt: Date(timeIntervalSince1970: 1_790_812_800),
            startAt: Date(timeIntervalSince1970: 1_792_022_400),
            endAt: Date(timeIntervalSince1970: 1_797_292_800)
        )
    }
}
#endif
