import Foundation

struct StudyDetailDTO: Decodable, Sendable {
    let id: Int
    let title: String
    let description: String?
    let category: StudyCategory
    let studyKind: StudyKind
    let thumbnailURL: URL?
    let status: StudyStatus
    let recruitStatus: RecruitStatus?
    let curriculum: String?
    let capacity: Int?
    let recruitDeadlineAt: String?
    let startAt: String?
    let endAt: String?
    let phase: StudyPhase?
    let canApply: Bool?
    let displayTimeZone: String?
    let schedule: String?
    let recruitmentTimeZoneLabel: String?
    let endDate: String?
    let startAtFormatted: FormattedInstantDTO?
    let recruitDeadlineFormatted: FormattedInstantDTO?
    let kickoffAt: String?
    let kickoffAtFormatted: FormattedInstantDTO?

    init(
        id: Int,
        title: String,
        description: String?,
        category: StudyCategory,
        studyKind: StudyKind,
        thumbnailURL: URL?,
        status: StudyStatus,
        recruitStatus: RecruitStatus?,
        curriculum: String?,
        capacity: Int?,
        recruitDeadlineAt: String?,
        startAt: String?,
        endAt: String?,
        phase: StudyPhase? = nil,
        canApply: Bool? = nil,
        displayTimeZone: String? = nil,
        schedule: String? = nil,
        recruitmentTimeZoneLabel: String? = nil,
        endDate: String? = nil,
        startAtFormatted: FormattedInstantDTO? = nil,
        recruitDeadlineFormatted: FormattedInstantDTO? = nil,
        kickoffAt: String? = nil,
        kickoffAtFormatted: FormattedInstantDTO? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.category = category
        self.studyKind = studyKind
        self.thumbnailURL = thumbnailURL
        self.status = status
        self.recruitStatus = recruitStatus
        self.curriculum = curriculum
        self.capacity = capacity
        self.recruitDeadlineAt = recruitDeadlineAt
        self.startAt = startAt
        self.endAt = endAt
        self.phase = phase
        self.canApply = canApply
        self.displayTimeZone = displayTimeZone
        self.schedule = schedule
        self.recruitmentTimeZoneLabel = recruitmentTimeZoneLabel
        self.endDate = endDate
        self.startAtFormatted = startAtFormatted
        self.recruitDeadlineFormatted = recruitDeadlineFormatted
        self.kickoffAt = kickoffAt
        self.kickoffAtFormatted = kickoffAtFormatted
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, category, studyKind
        case status, recruitStatus, curriculum, capacity, recruitDeadlineAt, startAt, endAt
        case thumbnailURL = "thumbnailUrl"
        case phase, canApply, displayTimeZone, schedule, recruitmentTimeZoneLabel, endDate
        case startAtFormatted, recruitDeadlineFormatted, kickoffAt, kickoffAtFormatted
    }
}
