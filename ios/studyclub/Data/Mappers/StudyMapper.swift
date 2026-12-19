import Foundation

extension StudyDTO {
    func toDomain() -> Study {
        Study(
            id: String(studyId),
            category: category,
            title: title,
            summary: oneLineSummary,
            participantCount: currentApplicants,
            capacity: capacity,
            phase: phase,
            closingSoon: closingSoon,
            schedule: schedule,
            recruitmentTimeZoneLabel: recruitmentTimeZoneLabel,
            canApply: canApply,
            startAtFormatted: startAtFormatted?.toDomain(),
            recruitDeadlineFormatted: recruitDeadlineFormatted?.toDomain(),
            kickoffAt: try? StudyDateParser.parse(kickoffAt),
            kickoffAtFormatted: kickoffAtFormatted?.toDomain()
        )
    }
}
