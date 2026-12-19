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

    enum ApplicationCTA: Equatable {
        case applied
        case dropped
        case apply
        case closed

        var title: String {
            switch self {
            case .applied: "신청 완료"
            case .dropped: "참여 중단됨"
            case .apply: "신청하기"
            case .closed: "모집 마감"
            }
        }

        var isEnabled: Bool { self == .apply }
    }

    enum SessionStatus: Equatable {
        case unavailable
        case guest
        case checking
        case connectionFailure
        case member(Member)
    }

    enum ApplyAction: Equatable {
        case none
        case authUnavailable
        case recheckSession
        case requestLogin
        case discordLinkRequired(guidance: String, sessionToken: UUID?)
        case openForm(initialDiscordNickname: String?)
    }

    struct ApplicationSession {
        let statusPublisher: AnyPublisher<SessionStatus, Never>
        let currentStatus: () -> SessionStatus
        let currentSessionToken: () -> UUID?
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

    private let applicationCTASubject = CurrentValueSubject<ApplicationCTA?, Never>(nil)
    var applicationCTAPublisher: AnyPublisher<ApplicationCTA?, Never> {
        applicationCTASubject.eraseToAnyPublisher()
    }
    var applicationCTA: ApplicationCTA? { applicationCTASubject.value }

    let studyID: Study.ID
    var isStudyApplicationEnabled: Bool { isStudyApplicationEnabledProvider() }
    private let repository: any RepositoryProtocol
    private let isStudyApplicationEnabledProvider: () -> Bool
    private let applicationSession: ApplicationSession?
    private var loadedDetail: StudyDetail?
    private var applicationStatus: MyApplicationStatus?
    private var detailTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    var isFetchingDetail: Bool { detailTask != nil }
    var isFetchingApplicationStatus: Bool { statusTask != nil }
    private(set) var settledDetailTaskCount = 0
    private(set) var settledStatusTaskCount = 0
    private var sessionSubscription: AnyCancellable?
    private var activeMemberSessionToken: UUID?
    private var confirmedAppliedSessionToken: UUID?
    private var hasHandledInitialSession = false

    convenience init(studyID: Study.ID) {
        self.init(studyID: studyID, repository: RepositoryFactory.makeDetailRepository())
    }

    init(
        studyID: Study.ID,
        repository: any RepositoryProtocol,
        isStudyApplicationEnabled: @escaping () -> Bool = { false },
        applicationSession: ApplicationSession? = nil
    ) {
        self.studyID = studyID
        self.repository = repository
        self.isStudyApplicationEnabledProvider = isStudyApplicationEnabled
        self.applicationSession = applicationSession
        fetchDetail()
        if applicationSession != nil {
            bindSession()
        }
    }

    deinit {
        detailTask?.cancel()
        statusTask?.cancel()
    }

    func refreshApplicationFlag() {
        if isStudyApplicationEnabled {
            recomputeApplicationCTA()
            if case .member = applicationSession?.currentStatus(),
               applicationStatus == nil,
               statusTask == nil {
                activeMemberSessionToken = applicationSession?.currentSessionToken()
                fetchApplicationStatus()
            }
        } else {
            statusTask?.cancel()
            statusTask = nil
            applicationStatus = nil
            // Keep `confirmedAppliedSessionToken` for the same session so OFF->ON preserves `.applied`.
            publishCTA(nil)
        }
    }

    func handleApplyTap() -> ApplyAction {
        guard isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return .none
        }
        guard applicationCTA == .apply, let loadedDetail else {
            return .none
        }
        guard loadedDetail.canApply ?? (loadedDetail.recruitStatus == .recruiting) else {
            return .none
        }
        let status = applicationSession?.currentStatus() ?? .guest
        switch status {
        case .checking:
            return .none
        case .unavailable:
            return .authUnavailable
        case .connectionFailure:
            return .recheckSession
        case .guest:
            return .requestLogin
        case let .member(member):
            guard member.discordLinked else {
                let guidance = "웹에서 현재 계정(\(member.nickname))으로 로그인한 뒤 Discord를 연결해 주세요.\n연결을 마친 뒤 아래 버튼으로 다시 확인해 주세요."
                return .discordLinkRequired(
                    guidance: guidance,
                    sessionToken: applicationSession?.currentSessionToken()
                )
            }
            let nickname = member.discordNickname.flatMap { $0.javaIsBlank ? nil : $0 }
            return .openForm(initialDiscordNickname: nickname)
        }
    }

    func didSubmitApplication(forSessionToken sessionToken: UUID? = nil) {
        let currentToken = applicationSession?.currentSessionToken()
        if let sessionToken, sessionToken != currentToken {
            return
        }
        confirmedAppliedSessionToken = currentToken
        applicationStatus = MyApplicationStatus(
            applied: true,
            applicationID: applicationStatus?.applicationID,
            submittedAt: Date(),
            withdrawn: false
        )
        guard isStudyApplicationEnabled else {
            publishCTA(nil)
            return
        }
        recomputeApplicationCTA()
        if case .member = applicationSession?.currentStatus() {
            fetchApplicationStatus()
        }
    }

    func recheckApplicationStatusAfterUncertainty(expectedSessionToken: UUID?) {
        guard isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        guard expectedSessionToken == applicationSession?.currentSessionToken(),
              case .member = applicationSession?.currentStatus() else {
            return
        }
        fetchApplicationStatus()
    }

    func refreshAfterAccountChange() {
        refreshDetailKeepingContentIfNeeded()
        guard isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        if case .member = applicationSession?.currentStatus() {
            fetchApplicationStatus()
        }
    }

    private func bindSession() {
        guard let applicationSession else { return }
        sessionSubscription = applicationSession.statusPublisher.sink { [weak self] status in
            self?.handleSessionChange(status)
        }
    }

    private func handleSessionChange(_ status: SessionStatus) {
        let isInitial = !hasHandledInitialSession
        hasHandledInitialSession = true

        switch status {
        case .checking, .connectionFailure:
            // Clear personal state whenever the session is unconfirmed.
            statusTask?.cancel()
            statusTask = nil
            activeMemberSessionToken = nil
            confirmedAppliedSessionToken = nil
            applicationStatus = nil
            recomputeApplicationCTA()
        case .member:
            let nextToken = applicationSession?.currentSessionToken()
            let tokenChanged = activeMemberSessionToken != nextToken
            activeMemberSessionToken = nextToken
            if isInitial {
                if isStudyApplicationEnabled {
                    fetchApplicationStatus()
                }
            } else if tokenChanged {
                statusTask?.cancel()
                statusTask = nil
                confirmedAppliedSessionToken = nil
                applicationStatus = nil
                recomputeApplicationCTA()
                if isStudyApplicationEnabled {
                    refreshDetailKeepingContentIfNeeded()
                    fetchApplicationStatus()
                }
            }
        case .guest, .unavailable:
            let hadSession = activeMemberSessionToken != nil || applicationStatus != nil || confirmedAppliedSessionToken != nil
            activeMemberSessionToken = nil
            confirmedAppliedSessionToken = nil
            if hadSession {
                statusTask?.cancel()
                statusTask = nil
                applicationStatus = nil
                recomputeApplicationCTA()
            }
        }
    }

    private func fetchDetail() {
        detailTask?.cancel()
        let repository = repository
        let studyID = studyID
        detailTask = Task { [weak self] in
            defer { self?.settledDetailTaskCount += 1 }
            do {
                let study = try await repository.fetchStudy(id: studyID)
                guard !Task.isCancelled, let self else { return }
                self.detailTask = nil
                self.applyDetail(study, expectedID: studyID)
            } catch is CancellationError {
                return
            } catch let error as RepositoryError where error == .notFound || error == .invalidData {
                guard !Task.isCancelled, let self else { return }
                self.detailTask = nil
                self.clearDetailAndPublish(.empty)
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.detailTask = nil
                self.clearDetailAndPublish(.failure)
            }
        }
    }

    private func refreshDetailKeepingContentIfNeeded() {
        detailTask?.cancel()
        let repository = repository
        let studyID = studyID
        detailTask = Task { [weak self] in
            defer { self?.settledDetailTaskCount += 1 }
            do {
                let study = try await repository.fetchStudy(id: studyID)
                guard !Task.isCancelled, let self else { return }
                self.detailTask = nil
                self.applyDetail(study, expectedID: studyID)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.detailTask = nil
                if self.loadedDetail == nil {
                    if let repoError = error as? RepositoryError,
                       repoError == .notFound || repoError == .invalidData {
                        self.clearDetailAndPublish(.empty)
                    } else {
                        self.clearDetailAndPublish(.failure)
                    }
                }
            }
        }
    }

    private func fetchApplicationStatus() {
        guard isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        statusTask?.cancel()
        let repository = repository
        let studyID = studyID
        let requestToken = applicationSession?.currentSessionToken()
        statusTask = Task { [weak self] in
            defer { self?.settledStatusTaskCount += 1 }
            do {
                let status = try await repository.fetchMyApplicationStatus(studyID: studyID)
                guard !Task.isCancelled, let self else { return }
                self.statusTask = nil
                guard self.isStudyApplicationEnabled else {
                    self.applicationStatus = nil
                    self.publishCTA(nil)
                    return
                }
                guard self.applicationSession?.currentSessionToken() == requestToken else {
                    return
                }
                // Keep a confirmed `.applied` state for this session even if a follow-up GET returns `.none`.
                if let confirmed = self.confirmedAppliedSessionToken,
                   confirmed == requestToken,
                   !status.applied,
                   !status.withdrawn {
                    self.recomputeApplicationCTA()
                    return
                }
                self.applicationStatus = status
                if status.withdrawn {
                    self.confirmedAppliedSessionToken = nil
                } else if status.applied {
                    self.confirmedAppliedSessionToken = requestToken
                }
                self.recomputeApplicationCTA()
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.statusTask = nil
                guard self.isStudyApplicationEnabled else {
                    self.applicationStatus = nil
                    self.publishCTA(nil)
                    return
                }
                guard self.applicationSession?.currentSessionToken() == requestToken else {
                    return
                }
                // Keep a confirmed `.applied` state for this session even if a follow-up GET fails.
                if let confirmed = self.confirmedAppliedSessionToken,
                   confirmed == requestToken {
                    self.recomputeApplicationCTA()
                    return
                }
                // A status fetch error must never hide loaded study detail.
                self.applicationStatus = nil
                self.recomputeApplicationCTA()
            }
        }
    }

    private func applyDetail(_ study: StudyDetail, expectedID: Study.ID) {
        guard study.id == expectedID else {
            clearDetailAndPublish(.empty)
            return
        }
        loadedDetail = study
        category = study.category.displayText
        title = study.title
        descriptionText = study.description
        metadataText = Self.metadataText(for: study)
        recruitStatusText = Self.statusDisplayText(for: study)
        curriculum = study.curriculum
        scheduleText = Self.scheduleText(for: study)
        recomputeApplicationCTA()
        stateSubject.send(.content)
    }

    private func clearDetailAndPublish(_ state: LoadState) {
        loadedDetail = nil
        publishCTA(nil)
        stateSubject.send(state)
    }

    private func recomputeApplicationCTA() {
        guard isStudyApplicationEnabled, let detail = loadedDetail else {
            publishCTA(nil)
            return
        }
        let next: ApplicationCTA
        let hasConfirmedApplied = confirmedAppliedSessionToken != nil
            && confirmedAppliedSessionToken == applicationSession?.currentSessionToken()
        if applicationStatus?.withdrawn == true {
            next = .dropped
        } else if applicationStatus?.applied == true || hasConfirmedApplied {
            next = .applied
        } else if detail.canApply ?? (detail.recruitStatus == .recruiting) {
            next = .apply
        } else {
            next = .closed
        }
        publishCTA(next)
    }

    private func publishCTA(_ next: ApplicationCTA?) {
        guard applicationCTASubject.value != next else { return }
        applicationCTASubject.send(next)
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
