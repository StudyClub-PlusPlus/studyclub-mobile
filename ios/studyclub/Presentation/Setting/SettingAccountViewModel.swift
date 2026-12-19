import Combine
import Foundation

/// Owns the root's shared auth repository and the login/onboarding display models.
/// View controllers receive those display models and callbacks, never the repository.
@MainActor
final class SettingAccountViewModel {
    enum State: Equatable {
        case hidden, guest, checking, connectionFailure
        case member(nickname: String)
        case logoutFailure(nickname: String)
    }

    enum Action: Equatable { case login, recheck, logout }

    enum Presentation: Equatable { case none, login, signup }

    enum MemberRefreshOutcome: Equatable {
        case member(Member)
        case guest
        case failed(String)
        case ignored
    }

    enum DiscordLinkState: Equatable {
        case hidden
        case unlinked(guidance: String, isBusy: Bool, errorMessage: String?)
        case linked(displayName: String, isBusy: Bool, errorMessage: String?)
    }

    private let repository: any AuthRepository
    private let allowsConsentAndSubmit: Bool
    private let isMock: Bool
    private let timeZoneCatalog: TimeZoneCatalog
    private let deviceTimeZone: String
    private let stateSubject: CurrentValueSubject<State, Never>
    private let presentationSubject: CurrentValueSubject<Presentation, Never>
    private let discordLinkStateSubject: CurrentValueSubject<DiscordLinkState, Never>
    private var accountTask: Task<Void, Never>?
    private var discordTask: Task<Void, Never>?
    private var sharedRecheckRequested = false
    /// Identity of the task that may still change account state.
    private var operationID: UUID?
    private var discordOperationID: UUID?
    /// Root invalidation may publish only while this value is still current.
    private var invalidateToken: UUID?
    /// The last `discardPendingSignup()` failed, so retry repeats that cleanup.
    private var discardFailed = false
    private var currentMember: Member?
    private(set) var currentMemberSessionToken: UUID?
    private var discordErrorMessage: String?
    /// Login cleanup stays on the sheet until discard succeeds. Close dismisses only after that.
    private enum LoginCleanup { case cancel, close }
    private enum DiscordOperation { case refresh, unlink }
    private struct PendingApplicationRefresh {
        let expectedSessionToken: UUID?
        let isApplicationEnabled: () -> Bool
        let completion: @MainActor (MemberRefreshOutcome) -> Void
    }
    private struct ActiveApplicationRefreshGuard {
        let operationID: UUID
        let sessionToken: UUID
        let isApplicationEnabled: () -> Bool
    }
    private struct ActiveApplicationRestoreGuard {
        let operationID: UUID
        let isApplicationEnabled: () -> Bool
    }
    private var loginCleanup: LoginCleanup?
    private var activeDiscordOperation: DiscordOperation?
    private var pendingApplicationRefresh: PendingApplicationRefresh?
    private var activeApplicationRefreshGuard: ActiveApplicationRefreshGuard?
    private var activeApplicationRestoreGuard: ActiveApplicationRestoreGuard?
    private let cleanupBlockedSubject: CurrentValueSubject<Bool, Never>
    private(set) var cleanupBlocked: Bool

    private(set) var state: State
    private(set) var isFeatureEnabled: Bool
    private(set) var isDiscordLinkEnabled: Bool
    private(set) var discordLinkState: DiscordLinkState
    private(set) var presentation: Presentation
    private(set) var loginViewModel: LoginViewModel?
    private(set) var onboardingViewModel: OnboardingViewModel?
    var statePublisher: AnyPublisher<State, Never> { stateSubject.eraseToAnyPublisher() }
    var presentationPublisher: AnyPublisher<Presentation, Never> { presentationSubject.eraseToAnyPublisher() }
    var discordLinkStatePublisher: AnyPublisher<DiscordLinkState, Never> { discordLinkStateSubject.eraseToAnyPublisher() }
    var cleanupBlockedPublisher: AnyPublisher<Bool, Never> { cleanupBlockedSubject.eraseToAnyPublisher() }

    var nickname: String? {
        switch state {
        case let .member(nickname), let .logoutFailure(nickname): return nickname
        default: return nil
        }
    }

    var authenticatedMember: Member? {
        switch state {
        case .member, .logoutFailure: return currentMember
        default: return nil
        }
    }

    var canOpenDiscordLinkWeb: Bool {
        guard isFeatureEnabled, isDiscordLinkEnabled, !isBusy, currentMemberSessionToken != nil,
              case .unlinked(_, isBusy: false, _) = discordLinkState else {
            return false
        }
        return true
    }

    var allowsDiscordUnlink: Bool {
        guard isFeatureEnabled, isDiscordLinkEnabled, !isBusy, currentMemberSessionToken != nil,
              case .linked(_, isBusy: false, _) = discordLinkState else {
            return false
        }
        return true
    }

    var discordBusyMessage: String? {
        switch activeDiscordOperation {
        case .refresh:
            return "Discord 연결 상태를 확인하고 있어요…"
        case .unlink:
            return "Discord 연결을 해제하고 있어요…"
        case .none:
            return nil
        }
    }

    convenience init() {
        let repositories = RepositoryFactory.makeMemberRepositories()
        let settings = DevelopmentSettingsStore()
        self.init(
            repository: repositories.auth,
            isFeatureEnabled: settings.isEnabled(FeatureFlag.googleLogin.definition),
            isDiscordLinkEnabled: settings.isEnabled(FeatureFlag.discordLink.definition),
            isMock: repositories.isMock
        )
    }

    init(repository: any AuthRepository, isFeatureEnabled: Bool,
         isDiscordLinkEnabled: Bool = false,
         allowsConsentAndSubmit: Bool = AuthDocuments().allowsConsentAndSubmit,
         isMock: Bool = false, timeZoneCatalog: TimeZoneCatalog = .default, deviceTimeZone: String = TimeZone.current.identifier) {
        self.repository = repository
        #if DEBUG
        self.isMock = isMock
        #else
        self.isMock = false
        #endif
        self.allowsConsentAndSubmit = allowsConsentAndSubmit || self.isMock
        self.timeZoneCatalog = timeZoneCatalog
        self.deviceTimeZone = deviceTimeZone
        self.isFeatureEnabled = isFeatureEnabled
        self.isDiscordLinkEnabled = isDiscordLinkEnabled
        let initial: State = isFeatureEnabled ? .checking : .hidden
        state = initial
        discordLinkState = .hidden
        presentation = .none
        cleanupBlocked = false
        stateSubject = CurrentValueSubject(initial)
        presentationSubject = CurrentValueSubject(.none)
        discordLinkStateSubject = CurrentValueSubject(.hidden)
        cleanupBlockedSubject = CurrentValueSubject(false)
        if isFeatureEnabled {
            beginRestore(droppingPendingWork: false)
        }
    }

    deinit {
        accountTask?.cancel()
        discordTask?.cancel()
    }

    func updateFeatureVisibility(isEnabled: Bool) {
        guard isEnabled != isFeatureEnabled else { return }
        isFeatureEnabled = isEnabled
        if isEnabled {
            setCleanupBlocked(false)
            beginRestore(droppingPendingWork: true)
        } else {
            cancelDiscordOperation()
            currentMember = nil
            currentMemberSessionToken = nil
            discordErrorMessage = nil
            publish(.hidden)
            clearPresentedFlow()
            beginOffCleanup()
        }
    }

    func updateDiscordLinkVisibility(isEnabled: Bool) {
        guard isEnabled != isDiscordLinkEnabled else { return }
        isDiscordLinkEnabled = isEnabled
        if !isEnabled {
            cancelDiscordOperation()
            discordErrorMessage = nil
        }
        publishDiscordState()
    }

    func allows(_ action: Action) -> Bool {
        guard isFeatureEnabled else { return false }
        switch (state, action) {
        case (.guest, .login), (.connectionFailure, .recheck),
             (.member, .logout), (.logoutFailure, .logout): return true
        default: return false
        }
    }

    func invalidate() async throws {
        sharedRecheckRequested = false
        cancelDiscordOperation()
        currentMemberSessionToken = nil
        accountTask?.cancel()
        accountTask = nil
        operationID = nil
        let token = UUID()
        invalidateToken = token
        do {
            try await repository.discardPendingSignup()
        } catch {
            // A newer account operation, or a flag that is now off, owns the screen.
            // Failure still throws so root replacement does not treat this call as success.
            guard invalidateToken == token, isFeatureEnabled else { throw error }
            discardFailed = true
            clearPresentedFlow()
            publish(.connectionFailure)
            throw error
        }
        guard invalidateToken == token, isFeatureEnabled else { return }
        discardFailed = false
        clearPresentedFlow()
    }

    func startLogin() {
        guard allows(.login), presentation == .none, !isBusy else { return }
        loginViewModel = LoginViewModel(isMock: isMock)
        onboardingViewModel = nil
        publishPresentation(.login)
    }

    func signInWithGoogle() {
        signIn { try await $0.signInWithGoogle() }
    }

    func signInWithApple() {
        signIn { try await $0.signInWithApple() }
    }

    private func signIn(_ run: @escaping @MainActor (any AuthRepository) async throws -> SignInOutcome) {
        guard isFeatureEnabled, presentation == .login, loginViewModel?.state == .signingIn, !isBusy else { return }
        begin { [weak self] operation, repository in
            do {
                let outcome = try await run(repository)
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.apply(outcome)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.applySignIn(error)
            }
        }
    }

    func cancelSignIn() {
        guard presentation == .login, loginViewModel?.state == .cancelling else { return }
        loginCleanup = .cancel
        beginLoginCleanup()
    }

    func retryLoginCleanup() {
        guard presentation == .login, loginViewModel?.requestCleanupRetry() == true else { return }
        beginLoginCleanup()
    }

    func closeLogin() {
        guard presentation == .login else { return }
        loginCleanup = .close
        if loginViewModel?.state == .cancelling, isBusy { return }
        loginViewModel?.update(state: .cancelling)
        beginLoginCleanup()
    }

    func submitSignup(_ input: OnboardingViewModel.Input) {
        guard isFeatureEnabled, allowsConsentAndSubmit, presentation == .signup,
              onboardingViewModel?.state == .submitting, !isBusy,
              let acceptedTimeZone = timeZoneCatalog.acceptedIdentifier(for: input.timeZone) else { return }
        let registration = MemberRegistration(
            nickname: input.nickname,
            timeZone: acceptedTimeZone,
            age14Confirmed: input.age14Confirmed,
            termsOfServiceAgreed: input.termsOfServiceAgreed,
            privacyPolicyAgreed: input.privacyPolicyAgreed,
            marketingAgreed: input.marketingAgreed
        )
        begin { [weak self] operation, repository in
            do {
                let member = try await repository.completeSignup(registration)
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.finishMember(member)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.applySignup(error)
            }
        }
    }

    func recheckSignup() {
        guard isFeatureEnabled, presentation == .signup, onboardingViewModel?.state == .checkingStatus, !isBusy else { return }
        begin { [weak self] operation, repository in
            do {
                let outcome = try await repository.checkSignupCompletion()
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                switch outcome {
                case let .member(member):
                    self.finishMember(member)
                case .signupRequired:
                    self.onboardingViewModel?.showEditing(message: "가입이 아직 완료되지 않았어요. 내용을 확인하고 다시 제출해 주세요.")
                }
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                if case .featureUnavailable? = error as? AuthError {
                    self.applyFeatureOff()
                    return
                }
                self.onboardingViewModel?.showUnknownStatus(
                    message: "가입 결과를 확인하지 못했어요. 다시 제출하지 말고 완료 여부를 확인해 주세요."
                )
            }
        }
    }

    func abandonSignup() {
        guard presentation == .signup else { return }
        onboardingViewModel?.beginClose()
        beginAbandonSignup()
    }

    func retryAbandonSignup() {
        guard presentation == .signup, onboardingViewModel?.requestCleanupRetry() == true else { return }
        beginAbandonSignup()
    }

    private func beginAbandonSignup() {
        begin { [weak self] operation, repository in
            do {
                try await repository.discardPendingSignup()
            } catch {
                guard let self, self.isCurrent(operation) else { return }
                self.discardFailed = true
                self.onboardingViewModel?.failClose()
                return
            }
            guard let self, self.isCurrent(operation) else { return }
            self.discardFailed = false
            self.onboardingViewModel?.finishClose()
            self.clearPresentedFlow()
            self.publish(self.isFeatureEnabled ? .guest : .hidden)
        }
    }

    func recheckSession() {
        recheckSession(isApplicationEnabled: nil)
    }

    func recheckSession(isApplicationEnabled: (() -> Bool)?) {
        if let isApplicationEnabled, !isApplicationEnabled() {
            return
        }
        guard allows(.recheck), !isBusy else { return }
        if discardFailed {
            beginRestore(droppingPendingWork: true, isApplicationEnabled: isApplicationEnabled)
            return
        }
        beginRestore(droppingPendingWork: false, isApplicationEnabled: isApplicationEnabled)
    }

    /// A sibling member feature confirmed an authentication failure. Do not cancel an active
    /// logout/signup operation; recheck after that operation settles instead.
    func recheckSharedSession() {
        guard isFeatureEnabled, presentation == .none else { return }
        guard !isBusy else { sharedRecheckRequested = true; return }
        beginRestore(droppingPendingWork: discardFailed)
    }

    /// Retries the hidden cleanup started while the account flag is off.
    func retryHiddenCleanup() {
        guard !isFeatureEnabled, cleanupBlocked, !isBusy else { return }
        beginOffCleanup()
    }

    func logout() {
        guard allows(.logout), !isBusy else { return }
        let nickname = nickname ?? ""
        begin { [weak self] operation, repository in
            do {
                try await repository.logout()
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.currentMember = nil
                self.currentMemberSessionToken = nil
                self.discordErrorMessage = nil
                self.clearPresentedFlow()
                self.publish(.guest)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                if case .featureUnavailable? = error as? AuthError {
                    self.applyFeatureOff()
                    return
                }
                self.publish(.logoutFailure(nickname: nickname))
            }
        }
    }

    func refreshAccount(expectedSessionToken: UUID? = nil) {
        if let expectedSessionToken {
            guard expectedSessionToken == currentMemberSessionToken else { return }
        }
        guard isFeatureEnabled, isDiscordLinkEnabled, case .member = state,
              let sessionToken = currentMemberSessionToken, !isBusy, discordOperationID == nil else {
            return
        }
        discordErrorMessage = nil
        beginDiscordOperation(.refresh) { [weak self] operationID, repository in
            do {
                let refreshed = try await repository.refreshMember()
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken else { return }
                guard self.isFeatureEnabled, self.isDiscordLinkEnabled else { return }
                self.finishDiscordOperation(operationID)
                if let refreshed {
                    self.currentMember = refreshed
                    self.discordErrorMessage = nil
                    if case let .member(existingNickname) = self.state, existingNickname != refreshed.nickname {
                        self.publish(.member(nickname: refreshed.nickname))
                    } else {
                        self.publishDiscordState()
                    }
                } else {
                    self.currentMember = nil
                    self.currentMemberSessionToken = nil
                    self.discordErrorMessage = nil
                    self.clearPresentedFlow()
                    self.publish(.guest)
                }
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken else { return }
                self.finishDiscordOperation(operationID)
                self.applyDiscordError(error, defaultMessage: "Discord 연결 상태를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    func unlinkDiscord() {
        guard allowsDiscordUnlink else { return }
        guard case let .member(nickname) = state, let sessionToken = currentMemberSessionToken else { return }
        discordErrorMessage = nil
        beginDiscordOperation(.unlink) { [weak self] operationID, repository in
            do {
                try await repository.unlinkDiscord()
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken else { return }
                guard self.isFeatureEnabled, self.isDiscordLinkEnabled else { return }
                self.finishDiscordOperation(operationID)
                self.currentMember = Member(nickname: nickname)
                self.discordErrorMessage = nil
                self.publishDiscordState()
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken else { return }
                self.finishDiscordOperation(operationID)
                self.applyDiscordError(error, defaultMessage: "Discord 연결을 해제하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    /// Refreshes the confirmed member profile for Study Application via `restoreSession(shouldContinue:)` (`GET /api/me`),
    /// gated by `auth.google-login` and live `isApplicationEnabled` (rather than `account.discord-link`),
    /// without emitting transient `.checking`.
    func refreshMemberForApplication(
        expectedSessionToken: UUID? = nil,
        isApplicationEnabled: @escaping () -> Bool = {
            DevelopmentSettingsStore().isEnabled(FeatureFlag.studyApplication.definition)
        },
        queueIfBusy: Bool = false,
        completion: @escaping @MainActor (MemberRefreshOutcome) -> Void
    ) {
        guard isApplicationEnabled() else {
            completion(.ignored)
            return
        }
        if let expectedSessionToken {
            guard expectedSessionToken == currentMemberSessionToken else {
                completion(.ignored)
                return
            }
        }
        guard isFeatureEnabled, case .member = state,
              let sessionToken = currentMemberSessionToken, !isBusy else {
            completion(.ignored)
            return
        }
        if discordOperationID != nil {
            if queueIfBusy {
                let replaced = pendingApplicationRefresh
                pendingApplicationRefresh = PendingApplicationRefresh(
                    expectedSessionToken: expectedSessionToken,
                    isApplicationEnabled: isApplicationEnabled,
                    completion: completion
                )
                replaced?.completion(.ignored)
            } else {
                completion(.ignored)
            }
            return
        }
        beginDiscordOperation(.refresh) { [weak self] operationID, repository in
            self?.activeApplicationRefreshGuard = ActiveApplicationRefreshGuard(
                operationID: operationID,
                sessionToken: sessionToken,
                isApplicationEnabled: isApplicationEnabled
            )
            do {
                let refreshed = try await repository.restoreSession { [weak self] in
                    await self?.shouldContinueApplicationRefresh(operationID: operationID) ?? false
                }
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken,
                      isApplicationEnabled() else {
                    completion(.ignored)
                    return
                }
                guard self.isFeatureEnabled else {
                    completion(.guest)
                    return
                }
                self.finishDiscordOperation(operationID)
                if let refreshed {
                    self.currentMember = refreshed
                    self.discordErrorMessage = nil
                    if case let .member(existingNickname) = self.state, existingNickname != refreshed.nickname {
                        self.publish(.member(nickname: refreshed.nickname))
                    } else {
                        self.publishDiscordState()
                    }
                    completion(.member(refreshed))
                } else {
                    self.currentMember = nil
                    self.currentMemberSessionToken = nil
                    self.discordErrorMessage = nil
                    self.clearPresentedFlow()
                    self.publish(.guest)
                    completion(.guest)
                }
            } catch is CancellationError {
                completion(.ignored)
            } catch {
                guard let self, self.isCurrentDiscordOperation(operationID),
                      self.currentMemberSessionToken == sessionToken,
                      isApplicationEnabled() else {
                    completion(.ignored)
                    return
                }
                self.finishDiscordOperation(operationID)
                switch error as? AuthError {
                case .featureUnavailable:
                    self.applyFeatureOff()
                    completion(.guest)
                case .authenticationInvalid:
                    self.currentMember = nil
                    self.currentMemberSessionToken = nil
                    self.discordErrorMessage = nil
                    self.clearPresentedFlow()
                    self.publish(.guest)
                    completion(.guest)
                case .connectionFailure:
                    self.publishDiscordState()
                    completion(.failed("연결을 확인하고 다시 시도해 주세요."))
                default:
                    self.publishDiscordState()
                    completion(.failed("Discord 연동 상태를 확인하지 못했어요. 잠시 후 다시 시도해 주세요."))
                }
            }
        }
    }

    private func shouldContinueApplicationRefresh(operationID: UUID) -> Bool {
        guard isFeatureEnabled,
              let active = activeApplicationRefreshGuard,
              active.operationID == operationID,
              discordOperationID == operationID,
              currentMemberSessionToken == active.sessionToken else {
            return false
        }
        return active.isApplicationEnabled()
    }

    private func drainPendingApplicationRefreshIfNeeded() {
        guard let pending = pendingApplicationRefresh else { return }
        pendingApplicationRefresh = nil
        refreshMemberForApplication(
            expectedSessionToken: pending.expectedSessionToken,
            isApplicationEnabled: pending.isApplicationEnabled,
            queueIfBusy: false,
            completion: pending.completion
        )
    }

    private func clearPendingApplicationRefresh() {
        let pending = pendingApplicationRefresh
        pendingApplicationRefresh = nil
        pending?.completion(.ignored)
    }

    private var isBusy: Bool { accountTask?.isCancelled == false }

    private func beginRestore(droppingPendingWork: Bool, isApplicationEnabled: (() -> Bool)? = nil) {
        guard isFeatureEnabled else { return }
        cancelDiscordOperation()
        currentMember = nil
        currentMemberSessionToken = nil
        discordErrorMessage = nil
        publish(.checking)
        clearPresentedFlow()
        begin { [weak self] operation, repository in
            if let isApplicationEnabled {
                self?.activeApplicationRestoreGuard = ActiveApplicationRestoreGuard(
                    operationID: operation,
                    isApplicationEnabled: isApplicationEnabled
                )
            }
            defer {
                if self?.activeApplicationRestoreGuard?.operationID == operation {
                    self?.activeApplicationRestoreGuard = nil
                }
            }
            if droppingPendingWork {
                do {
                    try await repository.discardPendingSignup()
                } catch {
                    guard let self, self.isCurrent(operation) else { return }
                    self.discardFailed = true
                    self.publish(.connectionFailure)
                    return
                }
                guard self?.isCurrent(operation) == true, self?.isFeatureEnabled == true else { return }
                self?.discardFailed = false
            }
            if let isApplicationEnabled, !isApplicationEnabled() {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                self.publish(.connectionFailure)
                return
            }
            do {
                let member: Member?
                if isApplicationEnabled != nil {
                    member = try await repository.restoreSession { [weak self] in
                        await self?.shouldContinueApplicationRestore(operationID: operation) ?? false
                    }
                } else {
                    member = try await repository.restoreSession()
                }
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                if let isApplicationEnabled, !isApplicationEnabled() {
                    self.publish(.connectionFailure)
                    return
                }
                if let member {
                    self.currentMember = member
                    self.currentMemberSessionToken = UUID()
                    self.discordErrorMessage = nil
                    self.publish(.member(nickname: member.nickname))
                } else {
                    self.currentMember = nil
                    self.currentMemberSessionToken = nil
                    self.discordErrorMessage = nil
                    self.publish(.guest)
                }
            } catch is CancellationError {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                if self.state == .checking {
                    self.publish(.connectionFailure)
                }
                return
            } catch {
                guard let self, self.isCurrent(operation), self.isFeatureEnabled else { return }
                if let isApplicationEnabled, !isApplicationEnabled() {
                    self.publish(.connectionFailure)
                    return
                }
                self.applyRestore(error)
            }
        }
    }

    private func shouldContinueApplicationRestore(operationID: UUID) -> Bool {
        guard isFeatureEnabled,
              let active = activeApplicationRestoreGuard,
              active.operationID == operationID,
              self.operationID == operationID else {
            return false
        }
        return active.isApplicationEnabled()
    }

    /// The repository is captured before the task waits. `self` is read again only after that wait,
    /// so a released owner can deinit and cancel the task instead of staying retained by it.
    private func begin(_ work: @escaping @MainActor (UUID, any AuthRepository) async -> Void) {
        cancelDiscordOperation()
        accountTask?.cancel()
        activeApplicationRestoreGuard = nil
        invalidateToken = nil
        let operationID = UUID()
        self.operationID = operationID
        let repository = repository
        accountTask = Task { @MainActor [weak self] in
            await work(operationID, repository)
            guard let self, self.isCurrent(operationID) else { return }
            self.accountTask = nil
            self.operationID = nil
            if self.sharedRecheckRequested {
                self.sharedRecheckRequested = false
                self.recheckSharedSession()
            }
        }
    }

    private func isCurrent(_ operationID: UUID) -> Bool {
        self.operationID == operationID && !Task.isCancelled
    }

    private func apply(_ outcome: SignInOutcome) {
        switch outcome {
        case let .member(member):
            finishMember(member)
        case let .signupRequired(suggestedNickname):
            if let suggestedNickname {
                onboardingViewModel = OnboardingViewModel(
                    suggestedNickname: suggestedNickname,
                    deviceTimeZone: deviceTimeZone,
                    allowsConsentAndSubmit: allowsConsentAndSubmit,
                    isMock: isMock,
                    timeZoneCatalog: timeZoneCatalog
                )
            } else {
                onboardingViewModel = OnboardingViewModel(
                    deviceTimeZone: deviceTimeZone,
                    allowsConsentAndSubmit: allowsConsentAndSubmit,
                    isMock: isMock,
                    timeZoneCatalog: timeZoneCatalog
                )
            }
            loginViewModel = nil
            publishPresentation(.signup)
        }
    }

    private func applySignIn(_ error: Error) {
        guard let loginViewModel else { return }
        switch error as? AuthError {
        case .configurationMissing:
            loginViewModel.update(state: .unavailable)
        case .userCancelled:
            loginViewModel.update(state: .cancelled)
        case .emailRegisteredWithOtherProvider:
            loginViewModel.update(state: .emailInUse)
        case .featureUnavailable:
            applyFeatureOff()
        default:
            loginViewModel.update(state: .failure)
        }
    }

    private func applySignup(_ error: Error) {
        guard let onboardingViewModel else { return }
        switch error as? AuthError {
        case let .signupRejected(reason):
            switch reason {
            case .nicknameTaken:
                onboardingViewModel.showEditing(nicknameError: "이미 사용 중인 닉네임이에요.")
            case .invalidInput:
                onboardingViewModel.showEditing(message: "가입 정보를 다시 확인해 주세요.")
            case .consentRequired:
                onboardingViewModel.showEditing(message: "필수 항목을 모두 확인해 주세요.")
            }
        case .featureUnavailable:
            applyFeatureOff()
        case .authenticationInvalid:
            onboardingViewModel.showEditing(message: "로그인 정보가 유효하지 않아요. 닫은 뒤 Google 로그인부터 다시 시작해 주세요.")
        default:
            onboardingViewModel.showUnknownStatus(
                message: "가입 결과를 확인하지 못했어요. 다시 제출하지 말고 완료 여부를 확인해 주세요."
            )
        }
    }

    private func applyRestore(_ error: Error) {
        switch error as? AuthError {
        case .featureUnavailable:
            applyFeatureOff()
        case .authenticationInvalid:
            publish(.guest)
        default:
            publish(.connectionFailure)
        }
    }

    private func applyFeatureOff() {
        cancelDiscordOperation()
        currentMember = nil
        currentMemberSessionToken = nil
        discordErrorMessage = nil
        isFeatureEnabled = false
        discardFailed = false
        setCleanupBlocked(false)
        publish(.hidden)
        clearPresentedFlow()
    }

    /// Login stays up until discard succeeds. Failure keeps Google disabled and retries cleanup only.
    private func beginLoginCleanup() {
        begin { [weak self] operation, repository in
            do {
                try await repository.discardPendingSignup()
            } catch {
                guard let self, self.isCurrent(operation) else { return }
                self.discardFailed = true
                self.loginViewModel?.update(state: .cleanupFailed)
                return
            }
            guard let self, self.isCurrent(operation) else { return }
            self.discardFailed = false
            switch self.loginCleanup {
            case .cancel:
                if self.loginViewModel?.state == .cancelling {
                    self.loginViewModel?.update(state: .cancelled)
                }
            case .close, .none:
                self.finishCloseLogin()
            }
        }
    }

    private func finishCloseLogin() {
        clearPresentedFlow()
        if isFeatureEnabled, nickname == nil, state != .connectionFailure {
            publish(.guest)
        }
    }

    /// Retries only the cleanup already started for this attempt. It does not restore or sign in.
    /// Failure keeps the account rows hidden and asks for another cleanup without showing a nickname.
    private func beginOffCleanup() {
        begin { [weak self] operation, repository in
            do {
                try await repository.discardPendingSignup()
            } catch {
                guard let self, self.isCurrent(operation) else { return }
                self.discardFailed = true
                self.publish(.hidden)
                self.clearPresentedFlow()
                self.cleanupBlocked = true
                self.cleanupBlockedSubject.send(true)
                return
            }
            guard let self, self.isCurrent(operation) else { return }
            self.discardFailed = false
            self.setCleanupBlocked(false)
            self.publish(.hidden)
            self.clearPresentedFlow()
        }
    }

    private func setCleanupBlocked(_ blocked: Bool) {
        guard cleanupBlocked != blocked else { return }
        cleanupBlocked = blocked
        cleanupBlockedSubject.send(blocked)
    }

    private func finishMember(_ member: Member) {
        currentMember = member
        currentMemberSessionToken = UUID()
        discordErrorMessage = nil
        clearPresentedFlow()
        publish(.member(nickname: member.nickname))
    }

    private func clearPresentedFlow() {
        loginViewModel = nil
        onboardingViewModel = nil
        publishPresentation(.none)
    }

    private func publish(_ state: State) {
        self.state = state
        stateSubject.send(state)
        publishDiscordState()
    }

    private func publishPresentation(_ presentation: Presentation) {
        guard self.presentation != presentation else { return }
        self.presentation = presentation
        presentationSubject.send(presentation)
    }

    private func beginDiscordOperation(
        _ operation: DiscordOperation,
        _ work: @escaping @MainActor (UUID, any AuthRepository) async -> Void
    ) {
        discordTask?.cancel()
        let operationID = UUID()
        discordOperationID = operationID
        activeDiscordOperation = operation
        publishDiscordState()
        let repository = repository
        discordTask = Task { @MainActor [weak self] in
            await work(operationID, repository)
            guard let self else { return }
            if self.discordOperationID == operationID {
                self.finishDiscordOperation(operationID)
                self.publishDiscordState()
            }
            if !Task.isCancelled, self.discordOperationID == nil {
                self.drainPendingApplicationRefreshIfNeeded()
            }
        }
    }

    private func isCurrentDiscordOperation(_ operationID: UUID) -> Bool {
        discordOperationID == operationID && !Task.isCancelled
    }

    private func finishDiscordOperation(_ operationID: UUID) {
        guard discordOperationID == operationID else { return }
        discordTask = nil
        discordOperationID = nil
        activeDiscordOperation = nil
        activeApplicationRefreshGuard = nil
    }

    private func cancelDiscordOperation() {
        discordTask?.cancel()
        discordTask = nil
        discordOperationID = nil
        activeDiscordOperation = nil
        activeApplicationRefreshGuard = nil
        clearPendingApplicationRefresh()
    }

    private func applyDiscordError(_ error: Error, defaultMessage: String) {
        switch error as? AuthError {
        case .discordUnlinkBlocked:
            discordErrorMessage = "참여 중인 스터디가 있어 Discord 연결을 해제할 수 없어요."
            publishDiscordState()
        case .authenticationInvalid:
            currentMember = nil
            currentMemberSessionToken = nil
            discordErrorMessage = nil
            clearPresentedFlow()
            publish(.guest)
        case .featureUnavailable:
            if isFeatureEnabled {
                isDiscordLinkEnabled = false
                discordErrorMessage = nil
                publishDiscordState()
            } else {
                applyFeatureOff()
            }
        case .connectionFailure:
            discordErrorMessage = "연결을 확인하고 다시 시도해 주세요."
            publishDiscordState()
        default:
            discordErrorMessage = defaultMessage
            publishDiscordState()
        }
    }

    private func publishDiscordState() {
        let next = resolvedDiscordLinkState()
        guard next != discordLinkState else { return }
        discordLinkState = next
        discordLinkStateSubject.send(next)
    }

    private func resolvedDiscordLinkState() -> DiscordLinkState {
        guard isFeatureEnabled, isDiscordLinkEnabled, case let .member(nickname) = state, let member = currentMember else {
            return .hidden
        }
        let isBusy = discordOperationID != nil
        if member.discordLinked {
            return .linked(
                displayName: Self.discordDisplayName(for: member),
                isBusy: isBusy,
                errorMessage: discordErrorMessage
            )
        }
        return .unlinked(
            guidance: "웹에서 현재 계정(\(nickname))으로 로그인한 뒤 Discord를 연결해 주세요.",
            isBusy: isBusy,
            errorMessage: discordErrorMessage
        )
    }

    private static func discordDisplayName(for member: Member) -> String {
        if let handle = member.discordHandle?.trimmingCharacters(in: .whitespacesAndNewlines), !handle.isEmpty {
            return handle.hasPrefix("@") ? handle : "@\(handle)"
        }
        if let nickname = member.discordNickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nickname.isEmpty {
            return nickname
        }
        return "연결됨"
    }
}
