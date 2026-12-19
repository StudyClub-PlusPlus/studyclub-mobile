import Foundation

/// Owns Google authentication, the completed-member session and its credentials.
///
/// `epoch` is an invalidation counter, not a request generation counter for Presentation.
/// Requests recheck epoch, cancellation and the flag after suspension and synchronous writes.
/// Each credential write has an identity and preserves its previous completed session. A late
/// cancellation/OFF compensates only that write. Explicit invalidation waits on this actor and
/// reports compensation failure rather than claiming the feature has finished cancelling.
actor DefaultAuthRepository: AuthRepository {
    private enum Phase {
        case editing, submitting, uncertain, checking
    }

    /// In-memory only. Process termination, discard and logout clear it.
    private struct PendingSignup {
        var tokens: AuthTokens
        let accountID: Int64
        let suggestedNickname: String?
        var phase: Phase
    }

    private enum SessionRejection: Error {
        case unauthorized
    }

    private enum LogoutTokenCapture {
        case token(String)
        case absent
        case readFailed
    }

    private struct RefreshKey: Hashable {
        let epoch: Int
        let refreshToken: String
    }

    private final class FlightCancellationState: @unchecked Sendable {
        private let lock = NSLock()
        private var activeWaiters: Set<UUID> = []
        private var cancelledWaiters: Set<UUID> = []

        var hasActiveWaiters: Bool {
            lock.lock()
            defer { lock.unlock() }
            return !activeWaiters.isEmpty
        }

        func add(_ waiterID: UUID) {
            lock.lock()
            activeWaiters.insert(waiterID)
            lock.unlock()
        }

        func cancel(_ waiterID: UUID) {
            lock.lock()
            activeWaiters.remove(waiterID)
            cancelledWaiters.insert(waiterID)
            lock.unlock()
        }

        func isActive(_ waiterID: UUID) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return !cancelledWaiters.contains(waiterID) && activeWaiters.contains(waiterID)
        }
    }

    private final class WaiterCancellationSignal: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        private var flightState: FlightCancellationState?
        private let id: UUID

        init(id: UUID) { self.id = id }

        func attach(to state: FlightCancellationState) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !cancelled else { return false }
            flightState = state
            state.add(id)
            return true
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let state = flightState
            lock.unlock()
            state?.cancel(id)
        }
    }

    private struct RefreshFlight {
        let id: UUID
        let epoch: Int
        let refreshToken: String
        let isStoredSession: Bool
        let task: Task<Void, Never>
        let cancellationState: FlightCancellationState
        var waiters: [UUID: CheckedContinuation<(accessToken: String, generation: Int), Error>] = [:]
        var waiterShouldContinue: [UUID: @Sendable () async -> Bool] = [:]
    }

    private let api: any AuthRemoteAPI
    private let google: any GoogleAuthorizationProviding
    private let apple: any AppleAuthorizationProviding
    private let store: any CredentialStore
    private let isFeatureEnabled: @Sendable () -> Bool
    private let isDiscordLinkEnabled: @Sendable () -> Bool
    private nonisolated let invalidation: AuthInvalidationClock
    private var epoch: Int { invalidation.current }
    private var pending: PendingSignup?
    private var credentialRecovery: (write: PendingCredentialWrite, epoch: Int)?
    private var inFlightRefreshes: [RefreshKey: RefreshFlight] = [:]
    private var accessGeneration = 0

    /// Exposed internally for deterministic single-flight concurrency tests.
    var activeRefreshWaiterCount: Int {
        inFlightRefreshes.values.reduce(0) { $0 + $1.waiters.count }
    }

    /// Exposed internally for deterministic single-flight concurrency tests.
    var activeRefreshFlightCount: Int { inFlightRefreshes.count }

    init() {
        self.init(
            api: AuthAPIClient(),
            google: GoogleSignInProvider(),
            apple: AppleSignInProvider(),
            store: KeychainCredentialStore(),
            isFeatureEnabled: { DevelopmentSettingsStore().isEnabled(FeatureFlag.googleLogin.definition) },
            isDiscordLinkEnabled: { DevelopmentSettingsStore().isEnabled(FeatureFlag.discordLink.definition) }
        )
    }

    init(
        api: any AuthRemoteAPI,
        google: any GoogleAuthorizationProviding,
        apple: any AppleAuthorizationProviding = AppleSignInProvider(),
        store: any CredentialStore,
        isFeatureEnabled: @escaping @Sendable () -> Bool,
        isDiscordLinkEnabled: @escaping @Sendable () -> Bool = { false }
    ) {
        self.init(api: api, google: google, apple: apple, store: store,
                  isFeatureEnabled: isFeatureEnabled,
                  isDiscordLinkEnabled: isDiscordLinkEnabled,
                  invalidation: AuthInvalidationClock())
    }

    init(
        api: any AuthRemoteAPI,
        google: any GoogleAuthorizationProviding,
        apple: any AppleAuthorizationProviding = AppleSignInProvider(),
        store: any CredentialStore,
        isFeatureEnabled: @escaping @Sendable () -> Bool,
        isDiscordLinkEnabled: @escaping @Sendable () -> Bool = { false },
        invalidation: AuthInvalidationClock
    ) {
        self.api = api
        self.google = google
        self.apple = apple
        self.store = store
        self.isFeatureEnabled = isFeatureEnabled
        self.isDiscordLinkEnabled = isDiscordLinkEnabled
        self.invalidation = invalidation
    }

    // MARK: - AuthRepository

    /// Data-only authorization seam for member repositories. Tokens never enter Domain or UI.
    /// Shares the same invalidation clock, refresh and transactional storage as authentication.
    func withAuthorization<Value: Sendable>(
        _ request: @Sendable (String) async throws -> Value
    ) async throws -> Value {
        let epoch = try begin()
        let initialGeneration = accessGeneration
        let tokens: AuthTokens
        do {
            guard let stored = try store.load() else { throw AuthError.authenticationInvalid }
            tokens = stored
            try tokens.validate()
        } catch let error as AuthError {
            throw error
        } catch {
            throw AuthError.unavailable
        }
        do {
            let result = try await authorized(
                tokens,
                epoch: epoch,
                initialGeneration: initialGeneration,
                allowsStoredReuse: true,
                request
            )
            try ensureCurrent(epoch)
            return result.value
        } catch SessionRejection.unauthorized {
            throw AuthError.authenticationInvalid
        } catch AuthRemoteError.unauthorized {
            try ensureCurrent(epoch)
            try deleteStoredSession()
            throw AuthError.authenticationInvalid
        } catch AuthRemoteError.connection {
            throw AuthError.connectionFailure
        }
    }

    func restoreSession() async throws -> Member? {
        try await restoreSession(shouldContinue: nil)
    }

    func restoreSession(shouldContinue: (@Sendable () async -> Bool)?) async throws -> Member? {
        try Task.checkCancellation()
        if let shouldContinue, !(await shouldContinue()) {
            throw CancellationError()
        }
        let epoch = try begin()
        let initialGeneration = accessGeneration
        let stored: AuthTokens
        do {
            guard let tokens = try store.load() else { return nil }
            stored = tokens
        } catch CredentialStoreError.corrupted {
            // Unreadable data cannot represent a completed member. A failed delete is not anonymity.
            try deleteStoredSession()
            return nil
        } catch {
            throw AuthError.unavailable
        }

        do {
            try stored.validate()
            let result = try await authorized(
                stored,
                epoch: epoch,
                initialGeneration: initialGeneration,
                allowsStoredReuse: true,
                shouldContinue: shouldContinue
            ) {
                try await self.api.fetchAccount(accessToken: $0)
            }
            if let shouldContinue, !(await shouldContinue()) {
                throw CancellationError()
            }
            guard let member = try result.value.toMember() else {
                // The server says this account never completed signup, so nothing may persist.
                try deleteStoredSession()
                return nil
            }
            return member
        } catch SessionRejection.unauthorized {
            return nil
        } catch let error as AuthRemoteError {
            switch error {
            case .unauthorized:
                if let shouldContinue, !(await shouldContinue()) {
                    throw CancellationError()
                }
                // Confirmed invalid: become anonymous without opening any screen.
                // If deletion fails, the credentials are still stored, so this is not anonymity.
                try deleteStoredSession()
                return nil
            case .connection:
                throw AuthError.connectionFailure
            case .badRequest, .conflict, .discordUnlinkBlocked, .server:
                throw AuthError.unavailable
            }
        }
    }

    func refreshMember() async throws -> Member? {
        guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
        do {
            let account = try await withAuthorization { [api, isDiscordLinkEnabled] accessToken in
                guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
                return try await api.fetchAccount(accessToken: accessToken)
            }
            guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
            guard let member = try account.toMember() else {
                try deleteStoredSession()
                return nil
            }
            return member
        } catch let error as AuthRemoteError {
            switch error {
            case .connection:
                throw AuthError.connectionFailure
            case .unauthorized:
                throw AuthError.authenticationInvalid
            case .badRequest, .conflict, .discordUnlinkBlocked, .server:
                throw AuthError.unavailable
            }
        }
    }

    func unlinkDiscord() async throws {
        guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
        do {
            try await withAuthorization { [api, isDiscordLinkEnabled] accessToken in
                guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
                try await api.unlinkDiscord(accessToken: accessToken)
            }
            guard isDiscordLinkEnabled() else { throw AuthError.featureUnavailable }
        } catch let error as AuthRemoteError {
            switch error {
            case .discordUnlinkBlocked:
                throw AuthError.discordUnlinkBlocked
            case .connection:
                throw AuthError.connectionFailure
            case .unauthorized:
                throw AuthError.authenticationInvalid
            case .badRequest, .conflict, .server:
                throw AuthError.unavailable
            }
        }
    }

    func signInWithGoogle() async throws -> SignInOutcome {
        try await signIn { [google] in
            SocialAuthorization(provider: .google, code: try await google.authorizationCode())
        }
    }

    func signInWithApple() async throws -> SignInOutcome {
        try await signIn { [apple] in try await apple.authorization() }
    }

    /// Provider authorization, then the shared server exchange and session publication.
    private func signIn(
        _ authorize: @escaping @Sendable () async throws -> SocialAuthorization
    ) async throws -> SignInOutcome {
        _ = try begin()
        let epoch = invalidate()
        let authorization = try await guarded(epoch) { try await authorize() }
        do {
            let session = try await guarded(epoch) { try await api.socialLogin(authorization) }
            let tokens = try session.validatedTokens()
            if let member = try session.account.toMember() {
                try commit(tokens, epoch: epoch)
                return .member(member)
            }
            let suggested = Self.normalized(session.suggestedNickname)
            pending = PendingSignup(tokens: tokens, accountID: session.account.id, suggestedNickname: suggested, phase: .editing)
            return .signupRequired(suggestedNickname: suggested)
        } catch let error as AuthRemoteError {
            switch error {
            // 409 ACCOUNT_LINK_REQUIRED: same email, different provider.
            case .conflict: throw AuthError.emailRegisteredWithOtherProvider
            case .unauthorized, .badRequest: throw AuthError.authenticationInvalid
            case .connection: throw AuthError.connectionFailure
            case .discordUnlinkBlocked, .server: throw AuthError.unavailable
            }
        }
    }

    func completeSignup(_ registration: MemberRegistration) async throws -> Member {
        let epoch = try begin()
        guard registration.hasRequiredConsents else { throw AuthError.signupRejected(.consentRequired) }
        guard registration.hasNickname else { throw AuthError.signupRejected(.invalidInput) }
        guard let signup = pending, signup.phase == .editing else { throw AuthError.noPendingSignup }

        pending?.phase = .submitting
        do {
            let result = try await authorized(signup.tokens, epoch: epoch, initialGeneration: accessGeneration) {
                try await self.api.completeOnboarding(accessToken: $0, registration: registration)
            }
            guard let member = try result.value.toMember(expectedID: signup.accountID) else {
                // A success response that is not complete is not trusted: confirm instead.
                pending?.phase = .uncertain
                throw AuthError.signupStatusUnknown
            }
            try commit(result.tokens, epoch: epoch)
            return member
        } catch let error as AuthRemoteError {
            switch error {
            case .badRequest:
                pending?.phase = .editing
                throw AuthError.signupRejected(.invalidInput)
            case .conflict:
                pending?.phase = .editing
                throw AuthError.signupRejected(.nicknameTaken)
            case .unauthorized:
                pending = nil
                throw AuthError.authenticationInvalid
            case .connection, .discordUnlinkBlocked, .server:
                // The server may have completed the signup. Never submit again blindly.
                pending?.phase = .uncertain
                throw AuthError.signupStatusUnknown
            }
        } catch is CancellationError {
            // A cancelled submission may still have reached the server.
            if epoch == self.epoch, pending != nil { pending?.phase = .uncertain }
            throw CancellationError()
        }
    }

    func checkSignupCompletion() async throws -> SignInOutcome {
        let epoch = try begin()
        guard let signup = pending, signup.phase == .uncertain else { throw AuthError.noPendingSignup }

        pending?.phase = .checking
        do {
            let result = try await authorized(signup.tokens, epoch: epoch, initialGeneration: accessGeneration) {
                try await self.api.fetchAccount(accessToken: $0)
            }
            if let member = try result.value.toMember(expectedID: signup.accountID) {
                try commit(result.tokens, epoch: epoch)
                return .member(member)
            }
            pending?.tokens = result.tokens
            pending?.phase = .editing
            return .signupRequired(suggestedNickname: signup.suggestedNickname)
        } catch let error as AuthRemoteError {
            if error == .unauthorized {
                pending = nil
                throw AuthError.authenticationInvalid
            }
            pending?.phase = .uncertain
            throw error == .connection ? AuthError.connectionFailure : AuthError.unavailable
        } catch is CancellationError {
            if epoch == self.epoch, pending != nil { pending?.phase = .uncertain }
            throw CancellationError()
        }
    }

    nonisolated func discardPendingSignup() async throws {
        // Signal before waiting for the actor: OFF -> ON or a close during a slow commit
        // must invalidate that commit even when the actor cannot yet process the request.
        let epoch = invalidation.advance()
        try await finishInvalidation(epoch)
    }

    private func finishInvalidation(_ epoch: Int) throws {
        cancelStaleRefreshIfNeeded()
        if epoch == self.epoch { pending = nil }
        if let recovery = credentialRecovery, recovery.epoch < epoch { try recoverCredentials() }
    }

    func logout() async throws {
        _ = try begin()
        let capture: LogoutTokenCapture
        do {
            if let stored = try store.load() {
                if let token = Self.normalized(stored.refreshToken) {
                    capture = .token(token)
                } else {
                    capture = .absent
                }
            } else if let pendingToken = Self.normalized(pending?.tokens.refreshToken) {
                capture = .token(pendingToken)
            } else {
                capture = .absent
            }
        } catch {
            // Keychain read failed (e.g. corrupted or locked): never fall back to pending,
            // skip remote revocation, and still proceed with local invalidation and deletion.
            capture = .readFailed
        }
        // No suspension point from here on: invalidation and deletion happen together.
        invalidate()
        do {
            try store.delete()
        } catch {
            throw AuthError.logoutFailed
        }
        if case let .token(refreshToken) = capture {
            // Local deletion already succeeded; server revocation is best-effort.
            try? await api.logout(refreshToken: refreshToken)
        }
    }

    // MARK: - Guards

    private func begin() throws -> Int {
        try Task.checkCancellation()
        guard isFeatureEnabled() else {
            invalidate()
            throw AuthError.featureUnavailable
        }
        try recoverCredentials()
        return epoch
    }

    @discardableResult
    private func invalidate() -> Int {
        let epoch = invalidation.advance()
        pending = nil
        accessGeneration += 1
        cancelStaleRefreshIfNeeded()
        return epoch
    }

    private func cancelStaleRefreshIfNeeded() {
        let staleKeys = inFlightRefreshes.keys.filter { $0.epoch != epoch }
        for key in staleKeys {
            guard let flight = inFlightRefreshes.removeValue(forKey: key) else { continue }
            flight.task.cancel()
            for continuation in flight.waiters.values {
                continuation.resume(throwing: CancellationError())
            }
        }
    }

    private func ensureCurrent(_ epoch: Int) throws {
        try Task.checkCancellation()
        guard epoch == self.epoch else { throw CancellationError() }
        guard isFeatureEnabled() else {
            invalidate()
            throw AuthError.featureUnavailable
        }
    }

    /// Runs suspended work. A stale epoch or a disabled flag replaces the suspended result.
    /// Check before starting as well as after finishing; a slow synchronous load may have
    /// been cancelled or disabled before the next network request.
    private func guarded<T>(_ epoch: Int, _ work: () async throws -> T) async throws -> T {
        try ensureCurrent(epoch)
        let value: T
        do {
            value = try await work()
        } catch {
            try ensureCurrent(epoch)
            throw error
        }
        try ensureCurrent(epoch)
        return value
    }

    /// Calls the server with the access token. A 401 means the request had no effect, so it
    /// refreshes the access token once and repeats the call. Concurrent 401s for the same epoch
    /// and refresh token coalesce onto a single in-flight refresh request, persisted once per
    /// refresh generation so superseded retries cannot overwrite or delete newer credentials.
    private func authorized<T>(
        _ tokens: AuthTokens,
        epoch: Int,
        initialGeneration: Int,
        allowsStoredReuse: Bool = false,
        shouldContinue: (@Sendable () async -> Bool)? = nil,
        _ request: (String) async throws -> T
    ) async throws -> (value: T, tokens: AuthTokens) {
        if let shouldContinue, !(await shouldContinue()) {
            throw CancellationError()
        }
        do {
            let value = try await guarded(epoch) { try await request(tokens.accessToken) }
            return (value, tokens)
        } catch AuthRemoteError.unauthorized {
            if let shouldContinue, !(await shouldContinue()) {
                throw CancellationError()
            }
            let refresh = try await refreshAccessToken(
                for: tokens,
                epoch: epoch,
                attemptGeneration: initialGeneration,
                allowsStoredReuse: allowsStoredReuse,
                shouldContinue: shouldContinue
            )
            if let shouldContinue, !(await shouldContinue()) {
                throw CancellationError()
            }
            let refreshed = AuthTokens(accessToken: refresh.accessToken, refreshToken: tokens.refreshToken)
            try refreshed.validate()
            do {
                let value = try await guarded(epoch) { try await request(refresh.accessToken) }
                return (value, refreshed)
            } catch AuthRemoteError.unauthorized {
                if let shouldContinue, !(await shouldContinue()) {
                    throw CancellationError()
                }
                if allowsStoredReuse {
                    try ensureCurrent(epoch)
                    // Only reject the session if no newer access token generation superseded this retry.
                    guard refresh.generation == accessGeneration else {
                        throw CancellationError()
                    }
                }
                throw AuthRemoteError.unauthorized
            }
        }
    }

    private func refreshAccessToken(
        for tokens: AuthTokens,
        epoch: Int,
        attemptGeneration: Int,
        allowsStoredReuse: Bool,
        shouldContinue: (@Sendable () async -> Bool)? = nil
    ) async throws -> (accessToken: String, generation: Int) {
        try ensureCurrent(epoch)
        if let reused = reuseStoredToken(
            for: tokens,
            attemptGeneration: attemptGeneration,
            allowsStoredReuse: allowsStoredReuse
        ) {
            return reused
        }

        let waiterID = UUID()
        let key = RefreshKey(epoch: epoch, refreshToken: tokens.refreshToken)
        let signal = WaiterCancellationSignal(id: waiterID)
        let outcome: (accessToken: String, generation: Int)
        do {
            outcome = try await withTaskCancellationHandler {
                try await startOrJoinRefresh(
                    waiterID: waiterID,
                    signal: signal,
                    key: key,
                    tokens: tokens,
                    attemptGeneration: attemptGeneration,
                    allowsStoredReuse: allowsStoredReuse,
                    shouldContinue: shouldContinue
                )
            } onCancel: {
                signal.cancel()
                Task { [weak self] in await self?.cancelRefreshWaiter(waiterID, key: key) }
            }
        } catch is SessionRejection {
            throw SessionRejection.unauthorized
        } catch let error as AuthError where error == .unavailable || error == .featureUnavailable {
            throw error
        } catch {
            try ensureCurrent(epoch)
            throw error
        }

        try ensureCurrent(epoch)
        return outcome
    }

    private func reuseStoredToken(
        for tokens: AuthTokens,
        attemptGeneration: Int,
        allowsStoredReuse: Bool
    ) -> (accessToken: String, generation: Int)? {
        guard allowsStoredReuse, attemptGeneration != accessGeneration else { return nil }
        guard let stored = try? store.load(),
              stored.refreshToken == tokens.refreshToken,
              stored.accessToken != tokens.accessToken,
              (try? stored.validate()) != nil else {
            return nil
        }
        return (stored.accessToken, accessGeneration)
    }

    private func startOrJoinRefresh(
        waiterID: UUID,
        signal: WaiterCancellationSignal,
        key: RefreshKey,
        tokens: AuthTokens,
        attemptGeneration: Int,
        allowsStoredReuse: Bool,
        shouldContinue: (@Sendable () async -> Bool)? = nil
    ) async throws -> (accessToken: String, generation: Int) {
        try await withCheckedThrowingContinuation { continuation in
            do {
                try ensureCurrent(key.epoch)
            } catch {
                continuation.resume(throwing: error)
                return
            }
            if let reused = reuseStoredToken(
                for: tokens,
                attemptGeneration: attemptGeneration,
                allowsStoredReuse: allowsStoredReuse
            ) {
                continuation.resume(returning: reused)
                return
            }
            if var existing = inFlightRefreshes[key] {
                guard signal.attach(to: existing.cancellationState) else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                existing.waiters[waiterID] = continuation
                if let shouldContinue {
                    existing.waiterShouldContinue[waiterID] = shouldContinue
                }
                inFlightRefreshes[key] = existing
                return
            }

            let cancellationState = FlightCancellationState()
            guard signal.attach(to: cancellationState) else {
                continuation.resume(throwing: CancellationError())
                return
            }

            let flightID = UUID()
            let refreshToken = key.refreshToken
            let task = Task<Void, Never> { [weak self, api] in
                let result: Result<String, Error>
                do {
                    try Task.checkCancellation()
                    let accessToken = try await api.refresh(refreshToken: refreshToken)
                    result = .success(accessToken)
                } catch {
                    result = .failure(error)
                }
                await self?.finishRefreshFlight(key: key, id: flightID, result: result)
            }
            var waiterShouldContinue: [UUID: @Sendable () async -> Bool] = [:]
            if let shouldContinue {
                waiterShouldContinue[waiterID] = shouldContinue
            }
            inFlightRefreshes[key] = RefreshFlight(
                id: flightID,
                epoch: key.epoch,
                refreshToken: refreshToken,
                isStoredSession: allowsStoredReuse,
                task: task,
                cancellationState: cancellationState,
                waiters: [waiterID: continuation],
                waiterShouldContinue: waiterShouldContinue
            )
        }
    }

    private func cancelRefreshWaiter(_ waiterID: UUID, key: RefreshKey) {
        guard var flight = inFlightRefreshes[key],
              let continuation = flight.waiters.removeValue(forKey: waiterID) else { return }
        flight.waiterShouldContinue.removeValue(forKey: waiterID)
        // Keep the underlying refresh task alive until completion so a newly arriving
        // request for the same (epoch, refreshToken) still coalesces instead of duplicating.
        inFlightRefreshes[key] = flight
        continuation.resume(throwing: CancellationError())
    }

    private func finishRefreshFlight(key: RefreshKey, id flightID: UUID, result: Result<String, Error>) async {
        guard let flight = inFlightRefreshes[key], flight.id == flightID else { return }
        inFlightRefreshes[key] = nil
        let waiters = flight.waiters
        guard !waiters.isEmpty else { return }
        let failAll: (Error) -> Void = { error in waiters.values.forEach { $0.resume(throwing: error) } }

        guard flight.epoch == epoch else {
            failAll(CancellationError())
            return
        }
        guard isFeatureEnabled() else {
            invalidate()
            failAll(AuthError.featureUnavailable)
            return
        }
        guard flight.cancellationState.hasActiveWaiters else {
            failAll(CancellationError())
            return
        }

        // Only add suspension hops when at least one waiter supplied `shouldContinue`.
        var eligibleWaiterIDs = Set<UUID>()
        if flight.waiterShouldContinue.isEmpty {
            for waiterID in waiters.keys where flight.cancellationState.isActive(waiterID) {
                eligibleWaiterIDs.insert(waiterID)
            }
        } else {
            for waiterID in waiters.keys where flight.cancellationState.isActive(waiterID) {
                if let shouldContinue = flight.waiterShouldContinue[waiterID] {
                    if await shouldContinue() {
                        eligibleWaiterIDs.insert(waiterID)
                    } else {
                        flight.cancellationState.cancel(waiterID)
                    }
                } else {
                    eligibleWaiterIDs.insert(waiterID)
                }
            }
            guard flight.epoch == epoch else {
                failAll(CancellationError())
                return
            }
            guard isFeatureEnabled() else {
                invalidate()
                failAll(AuthError.featureUnavailable)
                return
            }
        }

        // Re-filter after awaiting `shouldContinue` so a waiter cancelled mid-await cannot trigger deletion.
        eligibleWaiterIDs = eligibleWaiterIDs.filter { flight.cancellationState.isActive($0) }
        guard !eligibleWaiterIDs.isEmpty else {
            failAll(CancellationError())
            return
        }

        switch result {
        case let .success(accessToken):
            let refreshed = AuthTokens(accessToken: accessToken, refreshToken: flight.refreshToken)
            do {
                try refreshed.validate()
                if flight.isStoredSession {
                    try saveCredentials(
                        refreshed,
                        epoch: flight.epoch,
                        isStillActive: { flight.cancellationState.hasActiveWaiters }
                    )
                }
            } catch {
                failAll(error)
                return
            }
            let generation = accessGeneration
            for (waiterID, continuation) in waiters {
                if eligibleWaiterIDs.contains(waiterID), flight.cancellationState.isActive(waiterID) {
                    continuation.resume(returning: (accessToken: accessToken, generation: generation))
                } else {
                    continuation.resume(throwing: CancellationError())
                }
            }
        case let .failure(error):
            if flight.isStoredSession, let remoteError = error as? AuthRemoteError, remoteError == .unauthorized {
                do {
                    try deleteStoredSession()
                    for (waiterID, continuation) in waiters {
                        if eligibleWaiterIDs.contains(waiterID), flight.cancellationState.isActive(waiterID) {
                            continuation.resume(throwing: SessionRejection.unauthorized)
                        } else {
                            continuation.resume(throwing: CancellationError())
                        }
                    }
                } catch {
                    failAll(error)
                }
                return
            }
            for (waiterID, continuation) in waiters {
                if eligibleWaiterIDs.contains(waiterID), flight.cancellationState.isActive(waiterID) {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(throwing: CancellationError())
                }
            }
        }
    }

    /// Stores credentials for a confirmed complete member and ends the pending signup.
    private func commit(_ tokens: AuthTokens, epoch: Int) throws {
        do {
            try saveCredentials(tokens, epoch: epoch)
        } catch AuthError.unavailable {
            if pending != nil {
                pending?.tokens = tokens
                pending?.phase = .uncertain
                throw AuthError.signupStatusUnknown
            }
            throw AuthError.unavailable
        }
        pending = nil
    }

    private func saveCredentials(
        _ tokens: AuthTokens,
        epoch: Int,
        isStillActive: () -> Bool = { true }
    ) throws {
        try ensureCurrent(epoch)
        guard isStillActive() else { throw CancellationError() }
        let write: PendingCredentialWrite
        do { write = try store.save(tokens) }
        catch { throw AuthError.unavailable }
        credentialRecovery = (write, epoch)
        do {
            try ensureCurrent(epoch)
            guard isStillActive() else { throw CancellationError() }
            do { try store.commit(write) }
            catch { throw AuthError.unavailable }
            try ensureCurrent(epoch)
            // Roll back only if waiter cancellation was observed before cleanup/finalization;
            // once `discard` succeeds, commit credentials and `accessGeneration` atomically.
            guard isStillActive() else { throw CancellationError() }
            // Cleanup is not the commit: a failed cleanup does not revoke a valid session.
            try? store.discard(write)
            try invalidation.complete(epoch) {
                try Task.checkCancellation()
                guard isFeatureEnabled() else { throw AuthError.featureUnavailable }
                credentialRecovery = nil
                accessGeneration += 1
            }
        } catch {
            if error as? AuthError == .featureUnavailable { invalidate() }
            // This is explicit cancellation cleanup even if the feature has just become OFF.
            // On failure keep the write identity so awaited invalidation can retry it.
            try recoverCredentials()
            throw error
        }
    }

    private func recoverCredentials() throws {
        guard let recovery = credentialRecovery else { return }
        do { try store.rollback(recovery.write) }
        catch { throw AuthError.unavailable }
        credentialRecovery = nil
    }

    /// Deletes completed-member credentials. Failure stays a failure and leaves them in place.
    private func deleteStoredSession() throws {
        // Rejection supersedes all concurrent consumers before synchronous storage work.
        // A failed deletion still throws; it never becomes successful anonymous state.
        invalidate()
        do {
            try store.delete()
        } catch {
            throw AuthError.unavailable
        }
    }

    private static func normalized(_ nickname: String?) -> String? {
        guard let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
