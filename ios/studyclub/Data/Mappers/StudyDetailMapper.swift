import Foundation

extension StudyDetailDTO {
    func toDomain() throws -> StudyDetail {
        guard
            id > 0,
            !title.isEmpty,
            capacity.map({ $0 > 0 }) ?? true
        else {
            throw RepositoryError.invalidData
        }

        return StudyDetail(
            id: String(id),
            title: title,
            description: description ?? "",
            category: category,
            studyKind: studyKind,
            thumbnailURL: thumbnailURL,
            status: status,
            recruitStatus: recruitStatus,
            curriculum: curriculum ?? "",
            capacity: capacity,
            recruitDeadlineAt: try StudyDateParser.parse(recruitDeadlineAt),
            startAt: try StudyDateParser.parse(startAt),
            endAt: try StudyDateParser.parse(endAt),
            phase: phase,
            canApply: canApply,
            displayTimeZone: displayTimeZone,
            schedule: schedule,
            recruitmentTimeZoneLabel: recruitmentTimeZoneLabel,
            endDate: endDate,
            startAtFormatted: startAtFormatted?.toDomain(),
            recruitDeadlineFormatted: recruitDeadlineFormatted?.toDomain(),
            kickoffAt: try? StudyDateParser.parse(kickoffAt),
            kickoffAtFormatted: kickoffAtFormatted?.toDomain()
        )
    }
}

enum StudyDateParser {
    static func parse(_ value: String?) throws -> Date? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) {
            return date
        }
        formatter.formatOptions.insert(.withFractionalSeconds)
        guard let date = formatter.date(from: value) else {
            throw RepositoryError.invalidData
        }
        return date
    }
}
