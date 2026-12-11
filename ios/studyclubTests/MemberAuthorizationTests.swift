import XCTest
@testable import studyclub

final class MemberAuthorizationTests: XCTestCase {
    private struct Harness {
        let api = FakeAuthAPI()
        let store: FakeCredentialStore
        let flag = Locked(true)
        let auth: DefaultAuthRepository

        init(tokens: AuthTokens? = AuthFixtures.sessionTokens) {
            let api = api, flag = flag
            let store = FakeCredentialStore(tokens: tokens)
            self.store = store
            auth = DefaultAuthRepository(api: api, google: FakeGoogle(), store: store,
                                         isFeatureEnabled: { flag.read { $0 } })
        }
    }

    func testAuthOffPreservesCredentialsAndDoesNotCallMemberOperation() async {
        let h = Harness()
        h.flag.mutate { $0 = false }
        let calls = Locked(0)
        do {
            _ = try await h.auth.withAuthorization { _ in calls.mutate { $0 += 1 }; return 1 }
            XCTFail("Expected featureUnavailable")
        } catch { XCTAssertEqual(error as? AuthError, .featureUnavailable) }
        XCTAssertEqual(calls.read { $0 }, 0)
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
    }

    func testNoCompletedCredentialsDoesNotCallMemberOperation() async {
        let h = Harness(tokens: nil)
        let calls = Locked(0)
        do {
            _ = try await h.auth.withAuthorization { _ in calls.mutate { $0 += 1 }; return 1 }
            XCTFail("Expected authenticationInvalid")
        } catch { XCTAssertEqual(error as? AuthError, .authenticationInvalid) }
        XCTAssertEqual(calls.read { $0 }, 0)
        XCTAssertTrue(h.api.recordedCalls.isEmpty)
    }

    func testRejectedAccessRefreshesOnceAndCommitsNewToken() async throws {
        let h = Harness()
        h.api.onRefresh = { _ in "new-access" }
        let seen = Locked<[String]>([])
        let result = try await h.auth.withAuthorization { token in
            seen.mutate { $0.append(token) }
            if token != "new-access" { throw AuthRemoteError.unauthorized }
            return "member-value"
        }
        XCTAssertEqual(result, "member-value")
        XCTAssertEqual(seen.read { $0 }, [AuthFixtures.sessionTokens.accessToken, "new-access"])
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.tokens?.accessToken, "new-access")
    }

    func testRefreshConnectionFailureKeepsCompletedCredentials() async {
        let h = Harness()
        h.api.onRefresh = { _ in throw AuthRemoteError.connection }
        do {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
            XCTFail("Expected connectionFailure")
        } catch { XCTAssertEqual(error as? AuthError, .connectionFailure) }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
    }

    func testOnboardingRequiredDoesNotRefreshOrDeleteCredentials() async {
        let h = Harness()
        do {
            let _: Int = try await h.auth.withAuthorization { _ in throw RepositoryError.onboardingRequired }
            XCTFail("Expected onboardingRequired")
        } catch { XCTAssertEqual(error as? RepositoryError, .onboardingRequired) }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
        XCTAssertEqual(h.api.count(of: "refresh"), 0)
    }

    func testLogoutInvalidatesSuspendedMemberResult() async throws {
        let h = Harness()
        let barrier = Suspension()
        let request = Task {
            try await h.auth.withAuthorization { _ in await barrier.suspend(); return "private-value" }
        }
        await barrier.waitUntilEntered()
        try await h.auth.logout()
        await barrier.open()
        do { _ = try await request.value; XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertNil(h.store.tokens)
    }

    func testCancelledMemberOperationCannotCommitRefreshedCredentials() async {
        let h = Harness()
        let barrier = Suspension()
        h.api.onRefresh = { _ in await barrier.suspend(); return "late-access" }
        let request = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await barrier.waitUntilEntered()
        request.cancel()
        await barrier.open()
        do { try await request.value; XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
    }

    func testLogoutBeforeLateRefreshCannotRestoreDeletedCredentials() async throws {
        let h = Harness()
        let barrier = Suspension()
        h.api.onRefresh = { _ in await barrier.suspend(); return "late-access" }
        let request = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await barrier.waitUntilEntered()
        try await h.auth.logout()
        XCTAssertNil(h.store.tokens)
        await barrier.open()
        do { try await request.value; XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(h.store.saveCount, 0)
    }

    func testListOffStopsBeforeSharedAuthorization() async {
        let h = Harness()
        let repository = Repository(authorization: h.auth, isMyStudiesAPIEnabled: false)
        do { _ = try await repository.fetchMyStudies(); XCTFail("Expected featureUnavailable") }
        catch { XCTAssertEqual(error as? RepositoryError, .featureUnavailable) }
        XCTAssertTrue(h.api.recordedCalls.isEmpty)
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
    }

    func testSessionRejectionInvalidatesOtherConsumersLateRefresh() async throws {
        let h = Harness()
        let barrier = Suspension()
        addTeardownBlock { await barrier.open() }
        h.api.onRefresh = { _ in
            await barrier.suspend()
            return "late-access"
        }
        // Under shared single-flight refresh, a concurrent restoreSession() that hits 401 would
        // join the blocked refresh flight; incompleteAccount exercises server session rejection
        // and deleteStoredSession() while the sibling refresh stays suspended at the barrier.
        h.api.onFetchAccount = { _ in AuthFixtures.incompleteAccount }
        let list = Task {
            try await h.auth.withAuthorization { token in
                if token == "late-access" { return "private-list" }
                throw AuthRemoteError.unauthorized
            }
        }
        await barrier.waitUntilEntered()
        let session = try await h.auth.restoreSession()
        XCTAssertNil(session)
        XCTAssertNil(h.store.tokens)
        await barrier.open()
        do { _ = try await list.value; XCTFail("Invalidated session returned late private content") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(h.store.saveCount, 0)
    }

    func testFailedSessionDeletionStillInvalidatesLateRefreshAndPreservesFailure() async throws {
        let h = Harness()
        let barrier = Suspension()
        addTeardownBlock { await barrier.open() }
        h.store.failDelete(with: .failure(status: -1))
        h.api.onRefresh = { _ in
            await barrier.suspend()
            return "late-access"
        }
        h.api.onFetchAccount = { _ in AuthFixtures.incompleteAccount }
        let list = Task {
            try await h.auth.withAuthorization { token in
                if token == "late-access" { return "private-list" }
                throw AuthRemoteError.unauthorized
            }
        }
        await barrier.waitUntilEntered()
        do { _ = try await h.auth.restoreSession(); XCTFail("Expected failed invalidation") }
        catch { XCTAssertEqual(error as? AuthError, .unavailable) }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
        await barrier.open()
        do { _ = try await list.value; XCTFail("Expected cancellation after invalidation attempt") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
        XCTAssertEqual(h.store.saveCount, 0)
    }

    func testSharedRefreshRejectionOnRetriedRestoreInvalidatesConcurrentRetry() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        let retryBarrier = Suspension()
        addTeardownBlock {
            await refreshGate.open()
            await retryBarrier.open()
        }
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            return "late-access"
        }
        h.api.onFetchAccount = { _ in throw AuthRemoteError.unauthorized }

        let list = Task {
            try await h.auth.withAuthorization { token in
                guard token == "late-access" else { throw AuthRemoteError.unauthorized }
                await retryBarrier.suspend()
                return "private-list"
            }
        }
        let restore = Task {
            try await h.auth.restoreSession()
        }
        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refreshGate.open()
        await retryBarrier.waitUntilEntered()

        let session = try await restore.value
        XCTAssertNil(session)
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(h.api.count(of: "refresh"), 1)

        await retryBarrier.open()
        do { _ = try await list.value; XCTFail("Expected cancellation after session rejection") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testConcurrentUnauthorizedRequestsCoalesceIntoSingleRefresh() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.api.onRefresh = { token in
            XCTAssertEqual(token, AuthFixtures.sessionTokens.refreshToken)
            await refreshGate.suspend()
            return "fresh-access"
        }

        let seenTokens = Locked<[String]>([])
        let tasks = (0..<3).map { index in
            Task {
                try await h.auth.withAuthorization { token in
                    seenTokens.mutate { $0.append(token) }
                    guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                    return index
                }
            }
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(3, on: h.auth)
        await refreshGate.open()

        var results: [Int] = []
        for task in tasks {
            results.append(try await task.value)
        }
        XCTAssertEqual(results, [0, 1, 2])
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.tokens, AuthTokens(accessToken: "fresh-access", refreshToken: AuthFixtures.sessionTokens.refreshToken))
        XCTAssertEqual(h.store.saveCount, 1)
        XCTAssertEqual(seenTokens.read { $0.filter { $0 == "fresh-access" }.count }, 3)
    }

    func testConcurrentWithAuthorizationAndRestoreSessionCoalesceIntoSingleRefresh() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            return "fresh-access"
        }
        h.api.onFetchAccount = { token in
            guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
            return AuthFixtures.completedAccount
        }

        let memberRequest = Task {
            try await h.auth.withAuthorization { token in
                guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                return "member-data"
            }
        }
        let restoreRequest = Task {
            try await h.auth.restoreSession()
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refreshGate.open()

        let memberData = try await memberRequest.value
        let member = try await restoreRequest.value
        XCTAssertEqual(memberData, "member-data")
        XCTAssertEqual(member, Member(nickname: "수연"))
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.tokens?.accessToken, "fresh-access")
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testSequentialStaleTokenUnauthorizedReusesPersistedRefreshedToken() async throws {
        let h = Harness()
        let secondRequestGate = Suspension()
        addTeardownBlock { await secondRequestGate.open() }
        h.api.onRefresh = { _ in "fresh-access" }

        let requestB = Task {
            try await h.auth.withAuthorization { token in
                if token == AuthFixtures.sessionTokens.accessToken {
                    await secondRequestGate.suspend()
                    throw AuthRemoteError.unauthorized
                }
                return token
            }
        }
        await secondRequestGate.waitUntilEntered()

        let resultA = try await h.auth.withAuthorization { token in
            guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(resultA, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.saveCount, 1)

        await secondRequestGate.open()
        let resultB = try await requestB.value
        XCTAssertEqual(resultB, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testSequentialStaleTokenUnauthorizedDuringActiveRetryReusesPersistedRefreshedToken() async throws {
        let h = Harness()
        let requestBGate = Suspension()
        let retryAGate = Suspension()
        addTeardownBlock {
            await requestBGate.open()
            await retryAGate.open()
        }
        h.api.onRefresh = { _ in "fresh-access" }

        let requestB = Task {
            try await h.auth.withAuthorization { token in
                if token == AuthFixtures.sessionTokens.accessToken {
                    await requestBGate.suspend()
                    throw AuthRemoteError.unauthorized
                }
                return token
            }
        }
        await requestBGate.waitUntilEntered()

        let requestA = Task {
            try await h.auth.withAuthorization { token in
                guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                await retryAGate.suspend()
                return token
            }
        }
        await retryAGate.waitUntilEntered()
        // Refresh already committed once before Request A finishes its retry.
        XCTAssertEqual(h.store.saveCount, 1)
        await requestBGate.open()

        let resultB = try await requestB.value
        XCTAssertEqual(resultB, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.saveCount, 1)

        await retryAGate.open()
        let resultA = try await requestA.value
        XCTAssertEqual(resultA, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testLateSuccessFromSupersededRefreshDoesNotOverwriteNewerPersistedSession() async throws {
        let h = Harness()
        let refresh1Gate = Suspension()
        let retryAGate = Suspension()
        addTeardownBlock {
            await refresh1Gate.open()
            await retryAGate.open()
        }
        let refreshCalls = Locked(0)
        h.api.onRefresh = { _ in
            let call = refreshCalls.mutate { $0 += 1; return $0 }
            if call == 1 {
                await refresh1Gate.suspend()
                return "access-1"
            }
            return "access-2"
        }

        let requestA = Task {
            try await h.auth.withAuthorization { token in
                if token == "access-1" {
                    await retryAGate.suspend()
                    return "late-value"
                }
                throw AuthRemoteError.unauthorized
            }
        }
        let requestB = Task {
            try await h.auth.withAuthorization { token in
                guard token == "access-1" else { throw AuthRemoteError.unauthorized }
                return "b-value"
            }
        }

        await refresh1Gate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refresh1Gate.open()
        await retryAGate.waitUntilEntered()

        let resultB = try await requestB.value
        XCTAssertEqual(resultB, "b-value")
        XCTAssertEqual(h.store.tokens?.accessToken, "access-1")
        XCTAssertEqual(h.store.saveCount, 1)

        let resultC = try await h.auth.withAuthorization { token in
            guard token == "access-2" else { throw AuthRemoteError.unauthorized }
            return "c-value"
        }
        XCTAssertEqual(resultC, "c-value")
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")
        XCTAssertEqual(h.store.saveCount, 2)

        await retryAGate.open()
        let resultA = try await requestA.value
        XCTAssertEqual(resultA, "late-value")
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")
        XCTAssertEqual(h.store.saveCount, 2)
    }

    func testLateUnauthorizedFromSupersededRefreshDoesNotDeleteNewerPersistedSession() async throws {
        let h = Harness()
        let refresh1Gate = Suspension()
        let retryAGate = Suspension()
        addTeardownBlock {
            await refresh1Gate.open()
            await retryAGate.open()
        }
        let refreshCalls = Locked(0)
        h.api.onRefresh = { _ in
            let call = refreshCalls.mutate { $0 += 1; return $0 }
            if call == 1 {
                await refresh1Gate.suspend()
                return "access-1"
            }
            return "access-2"
        }

        let requestA = Task {
            let _: String = try await h.auth.withAuthorization { token in
                if token == "access-1" {
                    await retryAGate.suspend()
                }
                throw AuthRemoteError.unauthorized
            }
        }
        let requestB = Task {
            try await h.auth.withAuthorization { token in
                guard token == "access-1" else { throw AuthRemoteError.unauthorized }
                return "b-value"
            }
        }

        await refresh1Gate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refresh1Gate.open()
        await retryAGate.waitUntilEntered()

        let resultB = try await requestB.value
        XCTAssertEqual(resultB, "b-value")

        let resultC = try await h.auth.withAuthorization { token in
            guard token == "access-2" else { throw AuthRemoteError.unauthorized }
            return "c-value"
        }
        XCTAssertEqual(resultC, "c-value")
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")

        await retryAGate.open()
        do {
            try await requestA.value
            XCTFail("Expected superseded retry to cancel rather than wipe newer session")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(h.store.deleteCount, 0)
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")
    }

    func testSubsequentUnauthorizedWithCurrentPersistedTokenTriggersNewRefresh() async throws {
        let h = Harness()
        let refreshCount = Locked(0)
        h.api.onRefresh = { _ in
            let next = refreshCount.mutate { $0 += 1; return $0 }
            return "access-\(next)"
        }

        let first = try await h.auth.withAuthorization { token in
            guard token == "access-1" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(first, "access-1")
        XCTAssertEqual(h.store.tokens?.accessToken, "access-1")

        let second = try await h.auth.withAuthorization { token in
            guard token == "access-2" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(second, "access-2")
        XCTAssertEqual(h.api.count(of: "refresh"), 2)
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")
    }

    func testCancellingOneWaiterDoesNotAbortSharedRefreshForOtherWaiter() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            return "fresh-access"
        }

        let waiter1 = Task {
            try await h.auth.withAuthorization { token in
                guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                return "one"
            }
        }
        let waiter2 = Task {
            try await h.auth.withAuthorization { token in
                guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                return "two"
            }
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)

        waiter1.cancel()
        do {
            _ = try await waiter1.value
            XCTFail("Expected cancellation for cancelled waiter")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        let remaining = await h.auth.activeRefreshWaiterCount
        XCTAssertEqual(remaining, 1)

        await refreshGate.open()
        let result2 = try await waiter2.value
        XCTAssertEqual(result2, "two")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.tokens?.accessToken, "fresh-access")
    }

    func testCancellingSoleWaiterKeepsInFlightRefreshAliveForSubsequentWaiter() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            return "fresh-access"
        }

        let cancelled = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(1, on: h.auth)

        cancelled.cancel()
        do {
            try await cancelled.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        let activeCountAfterCancel = await h.auth.activeRefreshWaiterCount
        XCTAssertEqual(activeCountAfterCancel, 0)
        let activeFlightAfterCancel = await h.auth.activeRefreshFlightCount
        XCTAssertEqual(activeFlightAfterCancel, 1)

        let waiter2 = Task {
            try await h.auth.withAuthorization { token in
                guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
                return token
            }
        }
        await waitForRefreshWaiters(1, on: h.auth)
        XCTAssertEqual(h.api.count(of: "refresh"), 1)

        await refreshGate.open()
        let result2 = try await waiter2.value
        XCTAssertEqual(result2, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.tokens?.accessToken, "fresh-access")
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testCancelledSoleWaiterWithNoSubsequentWaitersDoesNotCommitWhenRefreshCompletes() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        let calls = Locked(0)
        h.api.onRefresh = { _ in
            let call = calls.mutate { $0 += 1; return $0 }
            if call == 1 {
                await refreshGate.suspend()
                return "stale-access"
            }
            return "fresh-access"
        }

        let cancelled = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(1, on: h.auth)

        cancelled.cancel()
        do {
            try await cancelled.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }

        await refreshGate.open()
        await waitForRefreshFlights(0, on: h.auth)
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
        XCTAssertEqual(h.store.saveCount, 0)

        let next = try await h.auth.withAuthorization { token in
            guard token == "fresh-access" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(next, "fresh-access")
        XCTAssertEqual(h.api.count(of: "refresh"), 2)
        XCTAssertEqual(h.store.tokens?.accessToken, "fresh-access")
        XCTAssertEqual(h.store.saveCount, 1)
    }

    func testWaiterCancelledDuringBeforeCommitRollsBackCredentialsAndKeepsGenerationInSync() async throws {
        let h = Harness()
        let gate = CredentialSaveGate()
        addTeardownBlock { gate.open() }
        h.store.beforeCommit = { gate.blockFirstSave() }
        let calls = Locked(0)
        h.api.onRefresh = { _ in
            let call = calls.mutate { $0 += 1; return $0 }
            return call == 1 ? "access-1" : "access-2"
        }

        let cancelled = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await fulfillment(of: [gate.entered], timeout: 5)
        cancelled.cancel()
        gate.open()

        do {
            try await cancelled.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)

        let next = try await h.auth.withAuthorization { token in
            guard token == "access-2" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(next, "access-2")
        XCTAssertEqual(h.api.count(of: "refresh"), 2)
        XCTAssertEqual(h.store.tokens?.accessToken, "access-2")
    }

    func testWaiterCancelledAfterCommitBeforeCompletionStillAdvancesGenerationAtomically() async throws {
        let api = FakeAuthAPI()
        let store = FakeCredentialStore(tokens: AuthFixtures.sessionTokens)
        let clock = ObservedAuthInvalidationClock()
        let auth = DefaultAuthRepository(
            api: api,
            google: FakeGoogle(),
            store: store,
            isFeatureEnabled: { true },
            invalidation: clock
        )
        let gate = CredentialSaveGate()
        addTeardownBlock { gate.open() }
        clock.beforeComplete.mutate { $0 = { gate.blockFirstSave() } }
        let refreshCalls = Locked(0)
        api.onRefresh = { _ in
            let call = refreshCalls.mutate { $0 += 1; return $0 }
            return "access-\(call)"
        }

        let staleGate = Suspension()
        addTeardownBlock { await staleGate.open() }
        let oldTokenRequest = Task {
            try await auth.withAuthorization { token in
                if token == AuthFixtures.sessionTokens.accessToken {
                    await staleGate.suspend()
                    throw AuthRemoteError.unauthorized
                }
                return token
            }
        }
        await staleGate.waitUntilEntered()

        let cancelled = Task {
            let _: Int = try await auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        await fulfillment(of: [gate.entered], timeout: 5)
        cancelled.cancel()
        gate.open()

        do {
            try await cancelled.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        // Commit already succeeded before complete; generation must advance with Keychain.
        XCTAssertEqual(store.tokens?.accessToken, "access-1")

        let next = try await auth.withAuthorization { token in
            guard token == "access-2" else { throw AuthRemoteError.unauthorized }
            return token
        }
        XCTAssertEqual(next, "access-2")
        XCTAssertEqual(api.count(of: "refresh"), 2)
        XCTAssertEqual(store.tokens?.accessToken, "access-2")

        // Stale caller that saw generation 0 reuses access-2 at generation 2 without extra refresh.
        await staleGate.open()
        let reused = try await oldTokenRequest.value
        XCTAssertEqual(reused, "access-2")
        XCTAssertEqual(api.count(of: "refresh"), 2)
        XCTAssertEqual(store.deleteCount, 0)
    }

    func testRefreshUnauthorizedFailsAllWaitersAndWipesSessionOnce() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            throw AuthRemoteError.unauthorized
        }

        let waiter1 = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        let waiter2 = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refreshGate.open()

        for waiter in [waiter1, waiter2] {
            do {
                try await waiter.value
                XCTFail("Expected authenticationInvalid")
            } catch {
                XCTAssertEqual(error as? AuthError, .authenticationInvalid)
            }
        }
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.deleteCount, 1)
        XCTAssertNil(h.store.tokens)
    }

    func testRefreshUnauthorizedDeleteFailureFailsAllWaitersOnceAndKeepsSession() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        h.store.failDelete(with: .failure(status: -1))
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            throw AuthRemoteError.unauthorized
        }

        let waiter1 = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }
        let waiter2 = Task {
            let _: Int = try await h.auth.withAuthorization { _ in throw AuthRemoteError.unauthorized }
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)
        await refreshGate.open()

        for waiter in [waiter1, waiter2] {
            do {
                try await waiter.value
                XCTFail("Expected unavailable")
            } catch {
                XCTAssertEqual(error as? AuthError, .unavailable)
            }
        }
        XCTAssertEqual(h.api.count(of: "refresh"), 1)
        XCTAssertEqual(h.store.deleteCount, 1)
        XCTAssertEqual(h.store.tokens, AuthFixtures.sessionTokens)
    }

    func testLogoutMidRefreshCancelsAllWaitersRevokesTokenAndPreventsStalePersistence() async throws {
        let h = Harness()
        let refreshGate = Suspension()
        addTeardownBlock { await refreshGate.open() }
        let revoked = Locked<[String]>([])
        h.api.onRefresh = { _ in
            await refreshGate.suspend()
            return "late-access"
        }
        h.api.onLogout = { token in
            revoked.mutate { $0.append(token) }
        }

        let waiter1 = Task {
            try await h.auth.withAuthorization { token in
                guard token == "late-access" else { throw AuthRemoteError.unauthorized }
                return 1
            }
        }
        let waiter2 = Task {
            try await h.auth.withAuthorization { token in
                guard token == "late-access" else { throw AuthRemoteError.unauthorized }
                return 2
            }
        }

        await refreshGate.waitUntilEntered()
        await waitForRefreshWaiters(2, on: h.auth)

        try await h.auth.logout()
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(revoked.read { $0 }, [AuthFixtures.sessionTokens.refreshToken])

        for waiter in [waiter1, waiter2] {
            do {
                _ = try await waiter.value
                XCTFail("Expected cancellation")
            } catch {
                XCTAssertTrue(error is CancellationError)
            }
        }

        await refreshGate.open()
        XCTAssertNil(h.store.tokens)
        XCTAssertEqual(h.store.saveCount, 0)
    }

    private func waitForRefreshWaiters(
        _ expected: Int,
        on auth: DefaultAuthRepository,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        for _ in 0..<500 {
            if await auth.activeRefreshWaiterCount == expected { return }
            await Task.yield()
        }
        let actual = await auth.activeRefreshWaiterCount
        XCTFail("Expected \(expected) refresh waiters, got \(actual)", file: file, line: line)
    }

    private func waitForRefreshFlights(
        _ expected: Int,
        on auth: DefaultAuthRepository,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        for _ in 0..<500 {
            if await auth.activeRefreshFlightCount == expected { return }
            await Task.yield()
        }
        let actual = await auth.activeRefreshFlightCount
        XCTFail("Expected \(expected) refresh flights, got \(actual)", file: file, line: line)
    }
}
