#if DEBUG
import Foundation

struct MockRepository: RepositoryProtocol {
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

    private static let defaultStudy = Study(
        id: "1", category: .software, title: "UIKit 아키텍처 같이 읽기",
        summary: "작은 예제를 만들며 MVVM과 Repository의 책임을 함께 정리해요.",
        participantCount: 5, capacity: 8, phase: .recruiting, closingSoon: false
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

    private static let defaultDetail = makeDetail(study: defaultStudy, category: .software, curriculum: "의존성 역전\nSwift Concurrency\n테스트 가능한 ViewModel")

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
