import Foundation

struct StudyDetail: Identifiable, Equatable, Sendable {
    let id: Study.ID
    let title: String
    let description: String
    let category: StudyCategory
    let studyKind: StudyKind
    let thumbnailURL: URL?
    let status: StudyStatus
    let recruitStatus: RecruitStatus?
    let curriculum: String
    let capacity: Int?
    let recruitDeadlineAt: Date?
    let startAt: Date?
    let endAt: Date?
    let phase: StudyPhase?
    let canApply: Bool?
    let displayTimeZone: String?
    let schedule: String?
    let recruitmentTimeZoneLabel: String?
    let endDate: String?
    let startAtFormatted: FormattedInstant?
    let recruitDeadlineFormatted: FormattedInstant?
    let kickoffAt: Date?
    let kickoffAtFormatted: FormattedInstant?

    init(
        id: Study.ID,
        title: String,
        description: String,
        category: StudyCategory,
        studyKind: StudyKind,
        thumbnailURL: URL?,
        status: StudyStatus,
        recruitStatus: RecruitStatus?,
        curriculum: String,
        capacity: Int?,
        recruitDeadlineAt: Date?,
        startAt: Date?,
        endAt: Date?,
        phase: StudyPhase? = nil,
        canApply: Bool? = nil,
        displayTimeZone: String? = nil,
        schedule: String? = nil,
        recruitmentTimeZoneLabel: String? = nil,
        endDate: String? = nil,
        startAtFormatted: FormattedInstant? = nil,
        recruitDeadlineFormatted: FormattedInstant? = nil,
        kickoffAt: Date? = nil,
        kickoffAtFormatted: FormattedInstant? = nil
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
}
