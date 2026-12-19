import Combine
import Foundation

@MainActor
final class DetailViewModel {
    enum LoadState: Equatable {
        case loading
        case content
        case empty
        case failure
    }

    private(set) var category = ""
    private(set) var title = ""
    private(set) var descriptionText = ""
    private(set) var metadataText = ""
    private(set) var recruitStatusText = ""
    private(set) var curriculum = ""
    private(set) var scheduleText = ""

    private let stateSubject = CurrentValueSubject<LoadState, Never>(.loading)
    var statePublisher: AnyPublisher<LoadState, Never> {
        stateSubject.eraseToAnyPublisher()
    }
    var currentState: LoadState { stateSubject.value }

    private let studyID: Study.ID
    private let repository: any RepositoryProtocol

    convenience init(studyID: Study.ID) {
        self.init(studyID: studyID, repository: RepositoryFactory.makeDetailRepository())
    }

    init(studyID: Study.ID, repository: any RepositoryProtocol) {
        self.studyID = studyID
        self.repository = repository
        fetchDetail()
    }

    private func fetchDetail() {
        let repository = repository
        let studyID = studyID
        Task { [weak self] in
            do {
                let study = try await repository.fetchStudy(id: studyID)
                guard let self else { return }
                guard study.id == studyID else {
                    self.stateSubject.send(.empty)
                    return
                }
                self.category = study.category.displayText
                self.title = study.title
                self.descriptionText = study.description
                self.metadataText = Self.metadataText(for: study)
                self.recruitStatusText = Self.statusDisplayText(for: study)
                self.curriculum = study.curriculum
                self.scheduleText = Self.scheduleText(for: study)
                self.stateSubject.send(.content)
            } catch is CancellationError {
                return
            } catch let error as RepositoryError where error == .notFound || error == .invalidData {
                self?.stateSubject.send(.empty)
            } catch {
                self?.stateSubject.send(.failure)
            }
        }
    }

    private static func statusDisplayText(for study: StudyDetail) -> String {
        study.phase?.displayText ?? study.recruitStatus?.displayText ?? ""
    }

    private static func metadataText(for study: StudyDetail) -> String {
        var values = [study.studyKind.displayText]
        if let capacity = study.capacity {
            values.append("정원 \(capacity)명")
        }
        if let tzLabel = trimmedNonEmpty(study.recruitmentTimeZoneLabel) {
            values.append("모집 시간대 \(tzLabel)")
        }
        return values.joined(separator: "  ·  ")
    }

    static func scheduleText(for study: StudyDetail) -> String {
        let resolvedTimeZone = TimeZone(identifier: study.displayTimeZone ?? "")
            ?? TimeZone(identifier: "Asia/Seoul")
            ?? .current
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "ko_KR")
        dateFormatter.timeZone = resolvedTimeZone
        dateFormatter.dateFormat = "yyyy. M. d."

        let startString = formattedDateString(fromISODate: study.startAtFormatted?.localDate)
            ?? study.startAt.map { dateFormatter.string(from: $0) }

        let endString: String?
        if let serverEndDate = formattedDateString(fromISODate: study.endDate) {
            endString = serverEndDate
        } else if let end = study.endAt {
            let adjustedEnd = adjustExclusiveEnd(end, startAt: study.startAt)
            endString = dateFormatter.string(from: adjustedEnd)
        } else {
            endString = nil
        }

        let periodText: String? = switch (startString, endString) {
        case let (start?, end?): "\(start) - \(end)"
        case let (start?, nil): start
        case let (nil, end?): "~ \(end)"
        case (nil, nil): nil
        }

        let regularSchedule = trimmedNonEmpty(study.schedule)
        let kickoffText = formattedKickoffText(for: study, in: resolvedTimeZone)

        let primaryLine = [periodText, regularSchedule]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "  ·  ")

        return [primaryLine, kickoffText]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Matches backend `StudyDateInput.lastDayOf`: subtracts 1ms from `endAt` so exclusive
    /// boundary instants (including DST spring-forward days like 01:00) resolve to the final active day.
    /// Skips subtraction only when `endAt <= startAt` to avoid inverting a zero-duration instant.
    private static func adjustExclusiveEnd(_ endAt: Date, startAt: Date?) -> Date {
        if let startAt, endAt <= startAt {
            return endAt
        }
        return endAt.addingTimeInterval(-0.001)
    }

    private static func formattedKickoffText(for study: StudyDetail, in timeZone: TimeZone) -> String? {
        if let kickoff = study.kickoffAtFormatted {
            let datePart = formattedDateString(fromISODate: kickoff.localDate) ?? kickoff.localDate
            let zonePart = kickoff.abbreviation ?? kickoff.offsetLabel
            let parts = [datePart, kickoff.localTime, zonePart].filter { !$0.isEmpty }
            guard !parts.isEmpty else { return nil }
            return "킥오프 " + parts.joined(separator: " ")
        }
        if let kickoffAt = study.kickoffAt {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ko_KR")
            formatter.timeZone = timeZone
            formatter.dateFormat = "yyyy. M. d. HH:mm"
            let zonePart = timeZone.abbreviation(for: kickoffAt) ?? ""
            let parts = [formatter.string(from: kickoffAt), zonePart].filter { !$0.isEmpty }
            return "킥오프 " + parts.joined(separator: " ")
        }
        return nil
    }

    private static func formattedDateString(fromISODate value: String?) -> String? {
        guard let value = trimmedNonEmpty(value) else { return nil }
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              year > 0, (1...12).contains(month), (1...31).contains(day)
        else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return nil }
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        guard resolved.year == year, resolved.month == month, resolved.day == day else { return nil }
        return "\(year). \(month). \(day)."
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
