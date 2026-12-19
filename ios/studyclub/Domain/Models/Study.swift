import Foundation

struct Study: Identifiable, Hashable, Sendable {
    let id: String
    let category: StudyCategory
    let title: String
    let summary: String
    let participantCount: Int
    let capacity: Int?
    let phase: StudyPhase
    let closingSoon: Bool
    let schedule: String?
    let recruitmentTimeZoneLabel: String?
    let canApply: Bool?
    let startAtFormatted: FormattedInstant?
    let recruitDeadlineFormatted: FormattedInstant?
    let kickoffAt: Date?
    let kickoffAtFormatted: FormattedInstant?

    init(
        id: String,
        category: StudyCategory,
        title: String,
        summary: String,
        participantCount: Int,
        capacity: Int?,
        phase: StudyPhase,
        closingSoon: Bool,
        schedule: String? = nil,
        recruitmentTimeZoneLabel: String? = nil,
        canApply: Bool? = nil,
        startAtFormatted: FormattedInstant? = nil,
        recruitDeadlineFormatted: FormattedInstant? = nil,
        kickoffAt: Date? = nil,
        kickoffAtFormatted: FormattedInstant? = nil
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.summary = summary
        self.participantCount = participantCount
        self.capacity = capacity
        self.phase = phase
        self.closingSoon = closingSoon
        self.schedule = schedule
        self.recruitmentTimeZoneLabel = recruitmentTimeZoneLabel
        self.canApply = canApply
        self.startAtFormatted = startAtFormatted
        self.recruitDeadlineFormatted = recruitDeadlineFormatted
        self.kickoffAt = kickoffAt
        self.kickoffAtFormatted = kickoffAtFormatted
    }
}

struct StudyPage: Sendable {
    let studies: [Study]
    let totalCount: Int
    let offset: Int
    let displayTimeZone: String?

    init(studies: [Study], totalCount: Int, offset: Int, displayTimeZone: String? = nil) {
        self.studies = studies
        self.totalCount = totalCount
        self.offset = offset
        self.displayTimeZone = displayTimeZone
    }
}
