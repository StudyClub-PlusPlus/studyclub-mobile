import Foundation

struct StudyListResponseDTO: Decodable, Sendable {
    let items: [StudyDTO]
    let total: Int
    let offset: Int
    let displayTimeZone: String?

    init(items: [StudyDTO], total: Int, offset: Int, displayTimeZone: String? = nil) {
        self.items = items
        self.total = total
        self.offset = offset
        self.displayTimeZone = displayTimeZone
    }
}

struct StudyDTO: Decodable, Sendable {
    let studyId: Int
    let category: StudyCategory
    let title: String
    let oneLineSummary: String
    let currentApplicants: Int
    let capacity: Int?
    let phase: StudyPhase
    let closingSoon: Bool
    let schedule: String?
    let recruitmentTimeZoneLabel: String?
    let canApply: Bool?
    let startAtFormatted: FormattedInstantDTO?
    let recruitDeadlineFormatted: FormattedInstantDTO?
    let kickoffAt: String?
    let kickoffAtFormatted: FormattedInstantDTO?

    init(
        studyId: Int,
        category: StudyCategory,
        title: String,
        oneLineSummary: String,
        currentApplicants: Int,
        capacity: Int?,
        phase: StudyPhase,
        closingSoon: Bool,
        schedule: String? = nil,
        recruitmentTimeZoneLabel: String? = nil,
        canApply: Bool? = nil,
        startAtFormatted: FormattedInstantDTO? = nil,
        recruitDeadlineFormatted: FormattedInstantDTO? = nil,
        kickoffAt: String? = nil,
        kickoffAtFormatted: FormattedInstantDTO? = nil
    ) {
        self.studyId = studyId
        self.category = category
        self.title = title
        self.oneLineSummary = oneLineSummary
        self.currentApplicants = currentApplicants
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
