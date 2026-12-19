import Combine
import Foundation

/// Concrete root composition for profile/Settings and the member list; no global session.
@MainActor
final class MemberAreaViewModel {
    struct SubmissionCheckKey: Hashable {
        let sessionToken: UUID
        let studyID: Study.ID
    }

    let account: SettingAccountViewModel
    let myStudies: MyStudiesListViewModel
    let isMyPageEnabled: Bool
    private let studiesRepository: any RepositoryProtocol
    private let detailRepositoryProvider: () -> any RepositoryProtocol
    private var accountSubscription: AnyCancellable?
    private var isRecheckingListRejection = false
    private var pendingSubmissionChecks: Set<SubmissionCheckKey> = []

    convenience init() {
        let repositories = RepositoryFactory.makeMemberRepositories()
        let settings = DevelopmentSettingsStore()
        self.init(authRepository: repositories.auth, studiesRepository: repositories.studies,
                  detailRepositoryProvider: repositories.makeDetailRepository,
                  isAuthEnabled: settings.isEnabled(FeatureFlag.googleLogin.definition),
                  isListEnabled: settings.isEnabled(FeatureFlag.myStudies.definition),
                  isMyPageEnabled: settings.isEnabled(FeatureFlag.myPage.definition),
                  isMock: repositories.isMock)
    }

    init(authRepository: any AuthRepository, studiesRepository: any RepositoryProtocol,
         detailRepositoryProvider: (() -> any RepositoryProtocol)? = nil,
         isAuthEnabled: Bool, isListEnabled: Bool, isMyPageEnabled: Bool, isMock: Bool = false) {
        let account = SettingAccountViewModel(repository: authRepository, isFeatureEnabled: isAuthEnabled, isMock: isMock)
        let list = MyStudiesListViewModel(repository: studiesRepository, isFeatureEnabled: isListEnabled, member: nil)
        self.account = account
        self.myStudies = list
        self.isMyPageEnabled = isMyPageEnabled
        self.studiesRepository = studiesRepository
        self.detailRepositoryProvider = detailRepositoryProvider ?? { studiesRepository }
        list.onAuthenticationRequired = { [weak self] in
            guard let self, self.account.presentation == .none else { return }
            self.isRecheckingListRejection = true
            self.account.recheckSharedSession()
        }
        list.onSessionRecheck = { [weak self] in
            guard let self else { return }
            self.isRecheckingListRejection = false
            self.account.recheckSharedSession()
        }
        accountSubscription = account.statePublisher.sink { [weak self] state in
            self?.updateList(for: state)
        }
    }

    private func updateList(for state: SettingAccountViewModel.State) {
        pruneSubmissionChecksForCurrentSession()
        switch state {
        case let .member(nickname):
            if isRecheckingListRejection {
                // Membership alone does not authorize a list that the server just rejected.
                // Keep the failure for an explicit user retry instead of starting a request loop.
                isRecheckingListRejection = false
                myStudies.suspend(state: .failure)
            } else {
                myStudies.updateSession(Member(nickname: nickname))
            }
        case let .logoutFailure(nickname):
            if !isRecheckingListRejection { myStudies.updateSession(Member(nickname: nickname)) }
        case .guest:
            isRecheckingListRejection = false
            myStudies.updateSession(nil)
        case .hidden:
            isRecheckingListRejection = false
            myStudies.suspend(state: .unavailable)
        case .checking:
            // Retain the specific guest instruction while its one auth recheck is pending.
            if !isRecheckingListRejection { myStudies.suspend(state: .loading) }
        case .connectionFailure:
            isRecheckingListRejection = false
            myStudies.suspend(state: .failure)
        }
    }

    func makeDetailViewModel(
        studyID: Study.ID,
        isStudyApplicationEnabled: @escaping () -> Bool = {
            DevelopmentSettingsStore().isEnabled(FeatureFlag.studyApplication.definition)
        }
    ) -> DetailViewModel {
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: account.statePublisher.map { [weak account] state in
                Self.mapSessionStatus(state, member: account?.authenticatedMember)
            }.eraseToAnyPublisher(),
            currentStatus: { [weak account] in
                guard let account else { return .unavailable }
                return Self.mapSessionStatus(account.state, member: account.authenticatedMember)
            },
            currentSessionToken: { [weak account] in
                account?.currentMemberSessionToken
            }
        )
        return DetailViewModel(
            studyID: studyID,
            repository: detailRepositoryProvider(),
            isStudyApplicationEnabled: isStudyApplicationEnabled,
            applicationSession: session
        )
    }

    func needsSubmissionVerification(studyID: Study.ID, sessionToken: UUID?) -> Bool {
        guard let sessionToken else { return false }
        return pendingSubmissionChecks.contains(SubmissionCheckKey(sessionToken: sessionToken, studyID: studyID))
    }

    private func pruneSubmissionChecksForCurrentSession() {
        guard let currentToken = account.currentMemberSessionToken else {
            pendingSubmissionChecks.removeAll()
            return
        }
        pendingSubmissionChecks = pendingSubmissionChecks.filter { $0.sessionToken == currentToken }
    }

    func makeApplicationViewModel(
        studyID: Study.ID,
        initialDiscordNickname: String?,
        expectedSessionToken: UUID?,
        isStudyApplicationEnabled: @escaping () -> Bool = {
            DevelopmentSettingsStore().isEnabled(FeatureFlag.studyApplication.definition)
        },
        onSubmitted: (() -> Void)? = nil,
        onStatusUncertain: (() -> Void)? = nil
    ) -> StudyApplicationViewModel {
        let startWithVerification = needsSubmissionVerification(studyID: studyID, sessionToken: expectedSessionToken)
        let pinnedNickname = account.authenticatedMember?.nickname ?? account.nickname
        let pinnedGuidance: String
        if let pinnedNickname, !pinnedNickname.isEmpty {
            pinnedGuidance = "웹에서 현재 계정(\(pinnedNickname))으로 로그인한 뒤 Discord를 연결해 주세요.\n연결을 마친 뒤 다시 확인해 주세요."
        } else {
            pinnedGuidance = "웹에서 현재 계정으로 로그인한 뒤 Discord를 연결해 주세요.\n연결을 마친 뒤 다시 확인해 주세요."
        }
        return StudyApplicationViewModel(
            studyID: studyID,
            repository: detailRepositoryProvider(),
            initialDiscordNickname: initialDiscordNickname,
            expectedSessionToken: expectedSessionToken,
            currentSessionToken: { [weak account] in account?.currentMemberSessionToken },
            sessionStatusPublisher: account.statePublisher.map { [weak account] state in
                Self.mapSessionStatus(state, member: account?.authenticatedMember)
            }.eraseToAnyPublisher(),
            isStudyApplicationEnabled: isStudyApplicationEnabled,
            startWithSubmissionVerification: startWithVerification,
            onSubmitted: { [weak self] in
                if let self, let expectedSessionToken {
                    self.pendingSubmissionChecks.remove(
                        SubmissionCheckKey(sessionToken: expectedSessionToken, studyID: studyID)
                    )
                }
                onSubmitted?()
                guard let self else { return }
                if self.account.authenticatedMember != nil {
                    self.myStudies.refresh(queueIfBusy: true)
                    // Non-blocking refresh so updated `discordNickname` syncs back to account state without affecting `.submitted`.
                    self.account.refreshMemberForApplication(
                        expectedSessionToken: expectedSessionToken,
                        isApplicationEnabled: isStudyApplicationEnabled,
                        queueIfBusy: true
                    ) { _ in }
                }
            },
            onStatusUncertain: onStatusUncertain,
            onSubmissionVerificationStateChange: { [weak self] isPending in
                guard let self, let expectedSessionToken else { return }
                let key = SubmissionCheckKey(sessionToken: expectedSessionToken, studyID: studyID)
                if isPending {
                    self.pendingSubmissionChecks.insert(key)
                } else {
                    self.pendingSubmissionChecks.remove(key)
                }
            },
            discordPromptContext: {
                StudyApplicationViewModel.DiscordPrompt(
                    guidance: pinnedGuidance,
                    sessionToken: expectedSessionToken
                )
            }
        )
    }

    private static func mapSessionStatus(
        _ state: SettingAccountViewModel.State,
        member: Member?
    ) -> DetailViewModel.SessionStatus {
        switch state {
        case .hidden:
            return .unavailable
        case .guest:
            return .guest
        case .checking:
            return .checking
        case .connectionFailure:
            return .connectionFailure
        case let .member(nickname), let .logoutFailure(nickname):
            return .member(member ?? Member(nickname: nickname))
        }
    }

    func invalidate() async throws {
        isRecheckingListRejection = false
        pendingSubmissionChecks.removeAll()
        myStudies.suspend(state: .loading)
        try await account.invalidate()
    }
}
