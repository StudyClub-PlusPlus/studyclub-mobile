import Combine
import SafariServices
import UIKit
import XCTest
@testable import studyclub

@MainActor
final class DetailApplicationTests: XCTestCase {
    func testFlagOFFIsolatesDetailFromStatusRequestAndCTA() async {
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        let viewModel = DetailViewModel(studyID: "1", repository: repo, isStudyApplicationEnabled: { false })
        await waitUntil { viewModel.currentState == .content }

        XCTAssertNil(viewModel.applicationCTA)
        XCTAssertEqual(viewModel.handleApplyTap(), .none)
        let statusCalls = await repo.statusFetchCount
        XCTAssertEqual(statusCalls, 0)

        let window = makeWindow()
        let vc = DetailViewController(viewModel: viewModel)
        window.rootViewController = UINavigationController(rootViewController: vc)
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        let scrollView = try? XCTUnwrap(vc.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
        XCTAssertEqual(scrollView?.contentInset.bottom, 0)
        XCTAssertTrue(allSubviews(of: UIButton.self, in: vc.view).isEmpty)
        window.isHidden = true
        window.rootViewController = nil
    }

    func testCTAStatesAndDeterministicStatusFetchErrorResilience() async {
        let token = UUID()
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.member(Member(nickname: "민수", discordLinked: true)))
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { token }
        )

        // Suspend status fetch and confirm failure AFTER resuming still leaves detail .content and CTA .apply.
        let errorRepo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .closed))
        await errorRepo.setSuspendStatus(true)
        let errorVM = DetailViewModel(studyID: "1", repository: errorRepo, isStudyApplicationEnabled: { true }, applicationSession: session)
        await errorRepo.waitUntilStatusStarted(count: 1)
        await waitUntil { errorVM.currentState == .content }
        await errorRepo.resumeStatus(with: .failure(StudyApplicationError.unavailable))
        await waitUntil { errorVM.applicationCTA == .apply }
        XCTAssertEqual(errorVM.title, "신청 테스트 스터디")

        // Applied -> disabled "신청 완료"
        let appliedRepo = DetailAppRepositoryDouble(
            detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting),
            statusResult: .success(MyApplicationStatus(applied: true, applicationID: "9", submittedAt: nil, withdrawn: false))
        )
        let appliedVM = DetailViewModel(studyID: "1", repository: appliedRepo, isStudyApplicationEnabled: { true }, applicationSession: session)
        await waitUntil { appliedVM.applicationCTA == .applied }
        XCTAssertEqual(appliedVM.applicationCTA?.title, "신청 완료")
        XCTAssertFalse(appliedVM.applicationCTA?.isEnabled ?? true)

        // Dropped takes precedence even if applied == true
        let droppedRepo = DetailAppRepositoryDouble(
            detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting),
            statusResult: .success(MyApplicationStatus(applied: true, applicationID: "9", submittedAt: nil, withdrawn: true))
        )
        let droppedVM = DetailViewModel(studyID: "1", repository: droppedRepo, isStudyApplicationEnabled: { true }, applicationSession: session)
        await waitUntil { droppedVM.applicationCTA == .dropped }
        XCTAssertEqual(droppedVM.applicationCTA?.title, "참여 중단됨")
        XCTAssertFalse(droppedVM.applicationCTA?.isEnabled ?? true)

        // Closed fallback when canApply is nil and recruitStatus != .recruiting
        let closedRepo = DetailAppRepositoryDouble(
            detail: Self.makeDetail(canApply: nil, recruitStatus: .closed),
            statusResult: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false))
        )
        let closedVM = DetailViewModel(studyID: "1", repository: closedRepo, isStudyApplicationEnabled: { true }, applicationSession: session)
        await waitUntil { closedVM.applicationCTA == .closed }
        XCTAssertEqual(closedVM.applicationCTA?.title, "모집 마감")
    }

    func testRuntimeFlagOFFClearsOpenDetailCTAAndIgnoresLateStatusResponse() async {
        let token = UUID()
        var flagEnabled = true
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.member(Member(nickname: "민수", discordLinked: true)))
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { token }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        await repo.setSuspendStatus(true)

        let viewModel = DetailViewModel(
            studyID: "1",
            repository: repo,
            isStudyApplicationEnabled: { flagEnabled },
            applicationSession: session
        )
        let vc = DetailViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        let window = makeWindow()
        window.rootViewController = UINavigationController(rootViewController: vc)
        await repo.waitUntilStatusStarted(count: 1)
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        let scrollView = try? XCTUnwrap(vc.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
        XCTAssertGreaterThan(scrollView?.contentInset.bottom ?? 0, AppTheme.Layout.controlHeight)

        // Flip flag OFF while status GET is suspended, then resume with applied=true.
        flagEnabled = false
        vc.refreshApplicationFlag()
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()
        XCTAssertNil(viewModel.applicationCTA)
        XCTAssertEqual(scrollView?.contentInset.bottom, 0)
        XCTAssertEqual(viewModel.handleApplyTap(), .none)

        let settledBefore = viewModel.settledStatusTaskCount
        await repo.resumeStatus(with: .success(MyApplicationStatus(applied: true, applicationID: "9", submittedAt: nil, withdrawn: false)))
        await waitUntil { viewModel.settledStatusTaskCount == settledBefore + 1 }
        XCTAssertNil(viewModel.applicationCTA)
        XCTAssertEqual(scrollView?.contentInset.bottom, 0)

        window.isHidden = true
        window.rootViewController = nil
    }

    func testLateInitialDetailFailureDoesNotOverwriteNewerAccountChangeDetailSuccess() async {
        var liveToken: UUID? = nil
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.guest)
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { liveToken }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        await repo.setSuspendDetail(true)

        let viewModel = DetailViewModel(
            studyID: "1",
            repository: repo,
            isStudyApplicationEnabled: { true },
            applicationSession: session
        )
        await repo.waitUntilDetailStarted(count: 1)

        // Switch to member session -> triggers second detail fetch.
        liveToken = UUID()
        subject.send(.member(Member(nickname: "민수", discordLinked: true)))
        await repo.waitUntilDetailStarted(count: 2)

        // Let the second request succeed first, then fail the stale first request.
        await repo.resumeDetail(at: 1, with: .success(Self.makeDetail(canApply: true, recruitStatus: .recruiting)))
        await waitUntil { viewModel.currentState == .content && !viewModel.isFetchingDetail }
        let settledBefore = viewModel.settledDetailTaskCount
        await repo.resumeDetail(at: 0, with: .failure(RepositoryError.unavailable))
        await waitUntil { viewModel.settledDetailTaskCount == settledBefore + 1 }
        XCTAssertEqual(viewModel.currentState, .content)
    }

    func testSessionUnconfirmedAndDidSubmitKeepAppliedAcrossFollowUpGetFailure() async {
        var liveToken: UUID? = UUID()
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.member(Member(nickname: "민수", discordLinked: true)))
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { liveToken }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        await repo.setSuspendStatus(true)

        let viewModel = DetailViewModel(
            studyID: "1",
            repository: repo,
            isStudyApplicationEnabled: { true },
            applicationSession: session
        )
        await repo.waitUntilStatusStarted(count: 1)
        await repo.resumeStatus(at: 0, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)))
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }

        // Confirm submission -> triggers follow-up GET; failing that GET must keep .applied!
        viewModel.didSubmitApplication(forSessionToken: liveToken)
        XCTAssertEqual(viewModel.applicationCTA, .applied)
        await repo.waitUntilStatusStarted(count: 2)
        await repo.resumeStatus(at: 1, with: .failure(StudyApplicationError.unavailable))
        await waitUntil { !viewModel.isFetchingApplicationStatus }
        XCTAssertEqual(viewModel.applicationCTA, .applied)

        // Switching to .checking clears confirmed personal state immediately.
        liveToken = nil
        subject.send(.checking)
        XCTAssertEqual(viewModel.applicationCTA, .apply)
    }

    func testTapRoutingAcrossGuestUnavailableConnectionFailureUnlinkedAndLinkedMember() async {
        let token = UUID()
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.guest)
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { token }
        )
        let repo = DetailAppRepositoryDouble(
            detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting),
            statusResult: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false))
        )
        let viewModel = DetailViewModel(studyID: "1", repository: repo, isStudyApplicationEnabled: { true }, applicationSession: session)
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }
        let guestStatusCalls = await repo.statusFetchCount
        XCTAssertEqual(guestStatusCalls, 0)
        XCTAssertEqual(viewModel.handleApplyTap(), .requestLogin)

        subject.send(.unavailable)
        XCTAssertEqual(viewModel.handleApplyTap(), .authUnavailable)

        subject.send(.connectionFailure)
        XCTAssertEqual(viewModel.handleApplyTap(), .recheckSession)

        subject.send(.member(Member(nickname: "민수", discordLinked: false)))
        await waitUntil { viewModel.currentState == .content }
        if case let .discordLinkRequired(guidance, returnedToken) = viewModel.handleApplyTap() {
            XCTAssertTrue(guidance.contains("민수"))
            XCTAssertEqual(returnedToken, token)
        } else {
            XCTFail("Expected discordLinkRequired")
        }

        subject.send(.member(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_dc")))
        XCTAssertEqual(viewModel.handleApplyTap(), .openForm(initialDiscordNickname: "minsu_dc"))

        viewModel.didSubmitApplication(forSessionToken: token)
        XCTAssertEqual(viewModel.applicationCTA, .applied)
    }

    func testRefreshMemberForApplicationChecksFlagAndTokenInFlight() async {
        let authRepo = SuspendedAppAuthDouble()
        let accountVM = SettingAccountViewModel(
            repository: authRepo,
            isFeatureEnabled: true,
            isDiscordLinkEnabled: false
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .success(Member(nickname: "민수", discordLinked: false)))
        await waitUntil { accountVM.state == .member(nickname: "민수") }
        let validToken = try! XCTUnwrap(accountVM.currentMemberSessionToken)

        // Flag flips OFF while restore is suspended -> outcome must be .ignored.
        var flagEnabled = true
        var offOutcome: SettingAccountViewModel.MemberRefreshOutcome?
        accountVM.refreshMemberForApplication(
            expectedSessionToken: validToken,
            isApplicationEnabled: { flagEnabled }
        ) { offOutcome = $0 }
        await authRepo.waitUntilRestoreStarted(count: 2)
        flagEnabled = false
        await authRepo.resumeRestore(at: 1, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_ok")))
        await waitUntil { offOutcome != nil }
        XCTAssertEqual(offOutcome, .ignored)
        XCTAssertEqual(accountVM.authenticatedMember?.discordLinked, false)

        // Flag ON -> returns refreshed member with Discord linked.
        var linkedOutcome: SettingAccountViewModel.MemberRefreshOutcome?
        accountVM.refreshMemberForApplication(
            expectedSessionToken: validToken,
            isApplicationEnabled: { true }
        ) { linkedOutcome = $0 }
        await authRepo.waitUntilRestoreStarted(count: 3)
        await authRepo.resumeRestore(at: 2, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_ok")))
        await waitUntil { linkedOutcome != nil }
        XCTAssertEqual(linkedOutcome, .member(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_ok")))
        XCTAssertEqual(accountVM.authenticatedMember?.discordLinked, true)
    }

    func testMyStudiesListRunsPendingRefreshAfterInFlightRefreshCompletes() async {
        let repo = SuspendedMyStudiesDouble()
        let listVM = MyStudiesListViewModel(repository: repo, isFeatureEnabled: true, member: Member(nickname: "민수"))
        await repo.waitUntilFetchStarted(count: 1)
        await repo.resumeFetch(at: 0, with: .success([]))
        await waitUntil { listVM.state == .empty }

        listVM.refresh()
        await repo.waitUntilFetchStarted(count: 2)
        // Trigger application-submission refresh mid-flight with queueIfBusy: true.
        listVM.refresh(queueIfBusy: true)
        await repo.resumeFetch(at: 1, with: .success([]))
        await repo.waitUntilFetchStarted(count: 3)
        await repo.resumeFetch(at: 2, with: .success([
            MyStudy(
                id: "77",
                title: "신청한 스터디",
                category: .software,
                studyKind: .study,
                startAt: nil,
                endAt: nil,
                relation: .upcoming,
                participantStatus: .active,
                participantRole: .member,
                captain: false,
                discordChannelUrl: nil,
                driveUrl: nil,
                attendanceRate: nil,
                meetings: []
            )
        ]))
        await waitUntil { listVM.state == .content && listVM.items.map(\.id) == ["77"] }
    }

    func testFlagOFFDoesNotRefetchPublicDetailWhenSessionRestores() async {
        var liveToken: UUID? = nil
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.checking)
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { liveToken }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        let viewModel = DetailViewModel(
            studyID: "1",
            repository: repo,
            isStudyApplicationEnabled: { false },
            applicationSession: session
        )
        await waitUntil { viewModel.currentState == .content && !viewModel.isFetchingDetail }

        liveToken = UUID()
        subject.send(.member(Member(nickname: "민수", discordLinked: true)))
        XCTAssertFalse(viewModel.isFetchingDetail)
        XCTAssertFalse(viewModel.isFetchingApplicationStatus)
        await Task.yield()

        let detailCalls = await repo.detailFetchCount
        let statusCalls = await repo.statusFetchCount
        XCTAssertEqual(detailCalls, 1)
        XCTAssertEqual(statusCalls, 0)
        XCTAssertNil(viewModel.applicationCTA)
    }

    func testRecheckSessionWithApplicationFlagAbortsInFlightRestoreAndRestoresConnectionFailure() async {
        let authRepo = SuspendedAppAuthDouble()
        let accountVM = SettingAccountViewModel(
            repository: authRepo,
            isFeatureEnabled: true,
            isDiscordLinkEnabled: false
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .failure(AuthError.connectionFailure))
        await waitUntil { accountVM.state == .connectionFailure }

        var flagEnabled = true
        accountVM.recheckSession(isApplicationEnabled: { flagEnabled })
        await authRepo.waitUntilRestoreStarted(count: 2)
        XCTAssertEqual(accountVM.state, .checking)

        flagEnabled = false
        await authRepo.resumeRestore(at: 1, with: .failure(AuthError.authenticationInvalid))
        await waitUntil { accountVM.state == .connectionFailure }
        XCTAssertNil(accountVM.authenticatedMember)
    }

    func testConfirmRecheckSessionIgnoresTapAfterFlagTurnsOFF() async {
        var flagEnabled = true
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        let viewModel = DetailViewModel(studyID: "1", repository: repo, isStudyApplicationEnabled: { flagEnabled })
        let vc = DetailViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        var recheckCount = 0
        vc.onRecheckSession = { recheckCount += 1 }
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }

        flagEnabled = false
        vc.confirmRecheckSession()
        XCTAssertEqual(recheckCount, 0)
        XCTAssertNil(viewModel.applicationCTA)

        flagEnabled = true
        vc.confirmRecheckSession()
        XCTAssertEqual(recheckCount, 1)
    }

    func testDidSubmitKeepsAppliedAcrossFlagOFFThenONAndTransientNoneResponse() async {
        let token = UUID()
        var flagEnabled = true
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.member(Member(nickname: "민수", discordLinked: true)))
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { token }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        await repo.setSuspendStatus(true)

        let viewModel = DetailViewModel(
            studyID: "1",
            repository: repo,
            isStudyApplicationEnabled: { flagEnabled },
            applicationSession: session
        )
        await repo.waitUntilStatusStarted(count: 1)
        await repo.resumeStatus(at: 0, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)))
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }

        viewModel.didSubmitApplication(forSessionToken: token)
        XCTAssertEqual(viewModel.applicationCTA, .applied)

        // Follow-up `.none` response right after 201 must keep `.applied`.
        await repo.waitUntilStatusStarted(count: 2)
        await repo.resumeStatus(at: 1, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)))
        await waitUntil { !viewModel.isFetchingApplicationStatus }
        XCTAssertEqual(viewModel.applicationCTA, .applied)

        // OFF -> ON on the same session must hide CTA while OFF and restore `.applied` across transient `.none`.
        flagEnabled = false
        viewModel.refreshApplicationFlag()
        XCTAssertNil(viewModel.applicationCTA)

        flagEnabled = true
        viewModel.refreshApplicationFlag()
        XCTAssertEqual(viewModel.applicationCTA, .applied)
        await repo.waitUntilStatusStarted(count: 3)
        await repo.resumeStatus(at: 2, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)))
        await waitUntil { !viewModel.isFetchingApplicationStatus }
        XCTAssertEqual(viewModel.applicationCTA, .applied)

        // Explicit `.withdrawn` must override `.applied`.
        viewModel.recheckApplicationStatusAfterUncertainty(expectedSessionToken: token)
        await repo.waitUntilStatusStarted(count: 4)
        await repo.resumeStatus(at: 3, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: true)))
        await waitUntil { viewModel.applicationCTA == .dropped }
    }

    func testPendingSubmissionVerificationPersistsAcrossFormReopenUntilConfirmed() async {
        let authRepo = SuspendedAppAuthDouble()
        let form = ApplicationForm(studyID: "1", title: "폼", category: "SOFTWARE", summary: "요약")
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting), form: form)
        await repo.setSuspendSubmit(true)
        await repo.setSuspendStatus(true)

        let memberArea = MemberAreaViewModel(
            authRepository: authRepo,
            studiesRepository: repo,
            isAuthEnabled: true,
            isListEnabled: false,
            isMyPageEnabled: true
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu")))
        await waitUntil { memberArea.account.state == .member(nickname: "민수") }
        let token = try! XCTUnwrap(memberArea.account.currentMemberSessionToken)

        let firstVM = memberArea.makeApplicationViewModel(
            studyID: "1",
            initialDiscordNickname: "minsu",
            expectedSessionToken: token,
            isStudyApplicationEnabled: { true }
        )
        await waitUntil { firstVM.currentState == .editing }
        firstVM.toggleDay(.mon)
        firstVM.submit()
        await repo.waitUntilSubmitStarted(count: 1)
        await repo.resumeSubmit(at: 0, with: .failure(CancellationError()))
        await repo.waitUntilStatusStarted(count: 1)
        await repo.resumeStatus(at: 0, with: .failure(StudyApplicationError.unavailable))
        await waitUntil { if case .verificationFailed = firstVM.currentState { true } else { false } }
        XCTAssertTrue(memberArea.needsSubmissionVerification(studyID: "1", sessionToken: token))

        // Reopen a fresh ViewModel for the same (sessionToken, studyID) -> must verify first and block re-POST.
        let reopenedVM = memberArea.makeApplicationViewModel(
            studyID: "1",
            initialDiscordNickname: "minsu",
            expectedSessionToken: token,
            isStudyApplicationEnabled: { true }
        )
        await repo.waitUntilStatusStarted(count: 2)
        if case .verifyingSubmission = reopenedVM.currentState {
            // expected
        } else {
            XCTFail("Expected reopened form to start in verifyingSubmission")
        }
        reopenedVM.submit()
        let formCountWhileVerifying = await repo.formFetchCount
        let submitCountWhileVerifying = await repo.submitCount
        XCTAssertEqual(formCountWhileVerifying, 1)
        XCTAssertEqual(submitCountWhileVerifying, 1)

        // Confirm `.none` clears the pending flag and loads the form into `.editing`.
        await repo.resumeStatus(at: 1, with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)))
        await waitUntil { reopenedVM.currentState == .editing }
        XCTAssertFalse(memberArea.needsSubmissionVerification(studyID: "1", sessionToken: token))
        let formCountAfterNone = await repo.formFetchCount
        XCTAssertEqual(formCountAfterNone, 2)
    }

    func testCancelledSubmitWhileFlagOFFStillRecordsPendingVerificationForReopen() async {
        let authRepo = SuspendedAppAuthDouble()
        let form = ApplicationForm(studyID: "1", title: "폼", category: "SOFTWARE", summary: "요약")
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting), form: form)
        await repo.setSuspendSubmit(true)
        await repo.setSuspendStatus(true)

        let memberArea = MemberAreaViewModel(
            authRepository: authRepo,
            studiesRepository: repo,
            isAuthEnabled: true,
            isListEnabled: false,
            isMyPageEnabled: true
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu")))
        await waitUntil { memberArea.account.state == .member(nickname: "민수") }
        let token = try! XCTUnwrap(memberArea.account.currentMemberSessionToken)

        var flagEnabled = true
        let firstVM = memberArea.makeApplicationViewModel(
            studyID: "1",
            initialDiscordNickname: "minsu",
            expectedSessionToken: token,
            isStudyApplicationEnabled: { flagEnabled }
        )
        await waitUntil { firstVM.currentState == .editing }
        firstVM.toggleDay(.mon)
        firstVM.submit()
        await repo.waitUntilSubmitStarted(count: 1)

        // Flag flips OFF before cancelled POST returns -> must expire without GET while still recording pending key.
        flagEnabled = false
        await repo.resumeSubmit(at: 0, with: .failure(CancellationError()))
        await waitUntil { if case .unavailable = firstVM.currentState { true } else { false } }
        let statusCallsWhileOff = await repo.statusFetchCount
        XCTAssertEqual(statusCallsWhileOff, 0)
        XCTAssertTrue(memberArea.needsSubmissionVerification(studyID: "1", sessionToken: token))

        // Turning flag ON and reopening must enter `.verifyingSubmission` instead of `.editing`.
        flagEnabled = true
        let reopenedVM = memberArea.makeApplicationViewModel(
            studyID: "1",
            initialDiscordNickname: "minsu",
            expectedSessionToken: token,
            isStudyApplicationEnabled: { flagEnabled }
        )
        await repo.waitUntilStatusStarted(count: 1)
        if case .verifyingSubmission = reopenedVM.currentState {
            // expected
        } else {
            XCTFail("Expected reopened form after OFF->ON to enter verifyingSubmission")
        }
        reopenedVM.submit()
        let submitCount = await repo.submitCount
        XCTAssertEqual(submitCount, 1)
        await repo.resumeStatus(at: 0, with: .success(MyApplicationStatus(applied: true, applicationID: "99", submittedAt: nil, withdrawn: false)))
        await waitUntil { reopenedVM.currentState == .submitted }
        XCTAssertFalse(memberArea.needsSubmissionVerification(studyID: "1", sessionToken: token))
    }

    func testRecheckSessionCancellationFollowedByFlagBackOnRecoversToConnectionFailure() async {
        let authRepo = SuspendedAppAuthDouble()
        let accountVM = SettingAccountViewModel(
            repository: authRepo,
            isFeatureEnabled: true,
            isDiscordLinkEnabled: false
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .failure(AuthError.connectionFailure))
        await waitUntil { accountVM.state == .connectionFailure }

        var flagEnabled = true
        accountVM.recheckSession(isApplicationEnabled: { flagEnabled })
        await authRepo.waitUntilRestoreStarted(count: 2)
        XCTAssertEqual(accountVM.state, .checking)

        // Simulate cancellation raised while OFF, then flag flipping back ON before MainActor handles catch.
        flagEnabled = true
        await authRepo.resumeRestore(at: 1, with: .failure(CancellationError()))
        await waitUntil { accountVM.state == .connectionFailure }
    }

    func testDiscordLinkRequiredPresenterGuardsInstanceDismissalAndFiresOnce() async {
        let presenter = DiscordLinkRequiredPresenter()
        let host = UIViewController()
        let window = makeWindow()
        window.rootViewController = host
        window.layoutIfNeeded()

        let pinnedToken = UUID()
        var recheckTokens: [UUID?] = []
        presenter.present(guidance: "연동 필요", sessionToken: pinnedToken, from: host, animated: false) { recheckTokens.append($0) }
        host.presentedViewController?.dismiss(animated: false)
        await waitUntil { host.presentedViewController == nil }

        let activeSafari = SFSafariViewController(url: AuthDocuments.discordLinkWebURL)
        let otherSafari = SFSafariViewController(url: AuthDocuments.discordLinkWebURL)
        presenter.openSafari(activeSafari, sessionToken: pinnedToken, animated: false)
        await waitUntil { activeSafari.presentingViewController != nil }

        // Ignore callbacks from an unrelated Safari instance.
        presenter.safariViewControllerDidFinish(otherSafari)
        XCTAssertTrue(recheckTokens.isEmpty)

        // Do not fire while `activeSafari.presentingViewController != nil`.
        presenter.safariViewControllerDidFinish(activeSafari)
        XCTAssertTrue(recheckTokens.isEmpty)

        // Once dismissed, duplicate finish/adaptive-dismiss callbacks still fire exactly once.
        activeSafari.dismiss(animated: false)
        await waitUntil { activeSafari.presentingViewController == nil }
        presenter.safariViewControllerDidFinish(activeSafari)
        if let presentationController = activeSafari.presentationController {
            presenter.presentationControllerDidDismiss(presentationController)
        }
        await waitUntil { recheckTokens.count == 1 }
        XCTAssertEqual(recheckTokens, [pinnedToken])

        window.isHidden = true
        window.rootViewController = nil
    }

    func testRefreshMemberForApplicationQueuesOneFollowUpWhenDiscordRefreshIsInFlight() async {
        let authRepo = SuspendedAppAuthDouble()
        let accountVM = SettingAccountViewModel(
            repository: authRepo,
            isFeatureEnabled: true,
            isDiscordLinkEnabled: true
        )
        await authRepo.waitUntilRestoreStarted(count: 1)
        await authRepo.resumeRestore(at: 0, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "old_nick")))
        await waitUntil { accountVM.state == .member(nickname: "민수") }
        let token = try! XCTUnwrap(accountVM.currentMemberSessionToken)

        // Start first refresh (e.g., pre-POST Discord check).
        var firstOutcome: SettingAccountViewModel.MemberRefreshOutcome?
        accountVM.refreshMemberForApplication(
            expectedSessionToken: token,
            isApplicationEnabled: { true }
        ) { firstOutcome = $0 }
        await authRepo.waitUntilRestoreStarted(count: 2)

        // Trigger post-201 queued refresh while first is suspended.
        var queuedOutcome: SettingAccountViewModel.MemberRefreshOutcome?
        accountVM.refreshMemberForApplication(
            expectedSessionToken: token,
            isApplicationEnabled: { true },
            queueIfBusy: true
        ) { queuedOutcome = $0 }

        await authRepo.resumeRestore(at: 1, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "old_nick")))
        await waitUntil { firstOutcome != nil }
        await authRepo.waitUntilRestoreStarted(count: 3)
        await authRepo.resumeRestore(at: 2, with: .success(Member(nickname: "민수", discordLinked: true, discordNickname: "new_nick")))
        await waitUntil { queuedOutcome != nil }
        XCTAssertEqual(accountVM.authenticatedMember?.discordNickname, "new_nick")
    }

    func testNotifyOpenApplicationScreensFindsModalsPresentedOnDetailNavAndTabBar() async {
        let form = ApplicationForm(studyID: "1", title: "폼", category: "SOFTWARE", summary: "요약")
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting), form: form)

        for placement in ["detail", "nav", "tabBar"] {
            var flagEnabled = true
            let tabBar = MainTabBarController()
            let detailVM = DetailViewModel(studyID: "1", repository: repo, isStudyApplicationEnabled: { flagEnabled })
            let detailVC = DetailViewController(viewModel: detailVM, isDesignSystemEnabled: true)
            let nav = UINavigationController(rootViewController: detailVC)
            tabBar.viewControllers = [nav]

            let appVM = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                isStudyApplicationEnabled: { flagEnabled }
            )
            await waitUntil { appVM.currentState == .editing }
            let appVC = StudyApplicationViewController(viewModel: appVM, isDesignSystemEnabled: true)
            let modalNav = UINavigationController(rootViewController: appVC)

            let window = makeWindow()
            window.rootViewController = tabBar
            window.layoutIfNeeded()
            switch placement {
            case "detail": detailVC.present(modalNav, animated: false)
            case "nav": nav.present(modalNav, animated: false)
            default: tabBar.present(modalNav, animated: false)
            }

            flagEnabled = false
            tabBar.notifyOpenApplicationScreens()

            XCTAssertNil(detailVM.applicationCTA, "detail CTA should clear for placement=\(placement)")
            if case .unavailable = appVM.currentState {
                // expected
            } else {
                XCTFail("Expected application form to expire for placement=\(placement)")
            }
            modalNav.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    func testDetailControllerStickyCTABarAdjustsScrollBottomInset() async throws {
        let subject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.guest)
        let session = DetailViewModel.ApplicationSession(
            statusPublisher: subject.eraseToAnyPublisher(),
            currentStatus: { subject.value },
            currentSessionToken: { nil }
        )
        let repo = DetailAppRepositoryDouble(detail: Self.makeDetail(canApply: true, recruitStatus: .recruiting))
        let viewModel = DetailViewModel(studyID: "1", repository: repo, isStudyApplicationEnabled: { true }, applicationSession: session)
        let vc = DetailViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        let window = makeWindow()
        window.rootViewController = UINavigationController(rootViewController: vc)
        await waitUntil { viewModel.currentState == .content && viewModel.applicationCTA == .apply }
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        let scrollView = try XCTUnwrap(vc.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
        let buttons = allSubviews(of: UIButton.self, in: vc.view)
        let ctaButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "신청하기" })
        XCTAssertTrue(ctaButton.isEnabled)
        XCTAssertGreaterThanOrEqual(ctaButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThan(scrollView.contentInset.bottom, AppTheme.Layout.controlHeight)

        window.isHidden = true
        window.rootViewController = nil
    }

    private static func makeDetail(canApply: Bool?, recruitStatus: RecruitStatus?) -> StudyDetail {
        StudyDetail(
            id: "1",
            title: "신청 테스트 스터디",
            description: "본문",
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: recruitStatus,
            curriculum: "커리큘럼",
            capacity: 10,
            recruitDeadlineAt: nil,
            startAt: nil,
            endAt: nil,
            canApply: canApply
        )
    }

    private func makeWindow() -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.makeKeyAndVisible()
        return window
    }

    private func allSubviews<T: UIView>(of type: T.Type, in root: UIView) -> [T] {
        var result: [T] = []
        for subview in root.subviews {
            if let match = subview as? T { result.append(match) }
            result.append(contentsOf: allSubviews(of: type, in: subview))
        }
        return result
    }

    private func waitUntil(_ condition: @escaping () -> Bool) async {
        for _ in 0..<400 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for condition")
    }
}

private actor DetailAppRepositoryDouble: RepositoryProtocol {
    let detail: StudyDetail
    let form: ApplicationForm
    let statusResult: Result<MyApplicationStatus, any Error>
    private var suspendStatus = false
    private var suspendDetail = false
    private var suspendSubmit = false
    private var statusContinuations: [CheckedContinuation<MyApplicationStatus, any Error>] = []
    private var detailContinuations: [CheckedContinuation<StudyDetail, any Error>] = []
    private var submitContinuations: [CheckedContinuation<Void, any Error>] = []
    private var statusWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var detailWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var submitWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var statusFetchCount = 0
    private(set) var detailFetchCount = 0
    private(set) var formFetchCount = 0
    private(set) var submitCount = 0

    init(
        detail: StudyDetail,
        form: ApplicationForm = ApplicationForm(studyID: "1", title: "폼", category: "SOFTWARE", summary: "요약"),
        statusResult: Result<MyApplicationStatus, any Error> = .success(
            MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)
        )
    ) {
        self.detail = detail
        self.form = form
        self.statusResult = statusResult
    }

    func setSuspendStatus(_ suspend: Bool) { suspendStatus = suspend }
    func setSuspendDetail(_ suspend: Bool) { suspendDetail = suspend }
    func setSuspendSubmit(_ suspend: Bool) { suspendSubmit = suspend }

    func waitUntilStatusStarted(count: Int) async {
        if statusFetchCount >= count { return }
        await withCheckedContinuation { statusWaiters.append((count, $0)) }
    }

    func waitUntilDetailStarted(count: Int) async {
        if detailFetchCount >= count { return }
        await withCheckedContinuation { detailWaiters.append((count, $0)) }
    }

    func waitUntilSubmitStarted(count: Int) async {
        if submitCount >= count { return }
        await withCheckedContinuation { submitWaiters.append((count, $0)) }
    }

    func resumeStatus(at index: Int = 0, with result: Result<MyApplicationStatus, any Error>) {
        statusContinuations[index].resume(with: result)
    }

    func resumeDetail(at index: Int, with result: Result<StudyDetail, any Error>) {
        detailContinuations[index].resume(with: result)
    }

    func resumeSubmit(at index: Int, with result: Result<Void, any Error>) {
        submitContinuations[index].resume(with: result)
    }

    func fetchStudies(offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }

    func fetchStudy(id: Study.ID) async throws -> StudyDetail {
        detailFetchCount += 1
        let remaining = detailWaiters.filter { $0.0 > detailFetchCount }
        detailWaiters.filter { $0.0 <= detailFetchCount }.forEach { $0.1.resume() }
        detailWaiters = remaining
        if suspendDetail {
            return try await withCheckedThrowingContinuation { detailContinuations.append($0) }
        }
        return detail
    }

    func fetchMyStudies() async throws -> [MyStudy] { [] }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        formFetchCount += 1
        return form
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        submitCount += 1
        let remaining = submitWaiters.filter { $0.0 > submitCount }
        submitWaiters.filter { $0.0 <= submitCount }.forEach { $0.1.resume() }
        submitWaiters = remaining
        if suspendSubmit {
            try await withCheckedThrowingContinuation { submitContinuations.append($0) }
        }
    }

    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        statusFetchCount += 1
        let remaining = statusWaiters.filter { $0.0 > statusFetchCount }
        statusWaiters.filter { $0.0 <= statusFetchCount }.forEach { $0.1.resume() }
        statusWaiters = remaining
        if suspendStatus {
            return try await withCheckedThrowingContinuation { statusContinuations.append($0) }
        }
        return try statusResult.get()
    }
}

private actor SuspendedAppAuthDouble: AuthRepository {
    private var continuations: [CheckedContinuation<Member?, any Error>] = []
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var restoreCount = 0

    func waitUntilRestoreStarted(count: Int) async {
        if restoreCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func resumeRestore(at index: Int, with result: Result<Member?, any Error>) {
        continuations[index].resume(with: result)
    }

    func restoreSession() async throws -> Member? {
        restoreCount += 1
        let remaining = waiters.filter { $0.0 > restoreCount }
        waiters.filter { $0.0 <= restoreCount }.forEach { $0.1.resume() }
        waiters = remaining
        return try await withCheckedThrowingContinuation { continuations.append($0) }
    }

    func signInWithGoogle() async throws -> SignInOutcome { throw AuthError.configurationMissing }
    func completeSignup(_ registration: MemberRegistration) async throws -> Member { throw AuthError.unavailable }
    func checkSignupCompletion() async throws -> SignInOutcome { throw AuthError.unavailable }
    func discardPendingSignup() async throws {}
    func logout() async throws {}
    func refreshMember() async throws -> Member? { throw AuthError.featureUnavailable }
    func unlinkDiscord() async throws { throw AuthError.featureUnavailable }
}

private actor SuspendedMyStudiesDouble: RepositoryProtocol {
    private var continuations: [CheckedContinuation<[MyStudy], any Error>] = []
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var fetchCount = 0

    func waitUntilFetchStarted(count: Int) async {
        if fetchCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func resumeFetch(at index: Int, with result: Result<[MyStudy], any Error>) {
        continuations[index].resume(with: result)
    }

    func fetchStudies(offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func fetchStudy(id: Study.ID) async throws -> StudyDetail { throw RepositoryError.notFound }

    func fetchMyStudies() async throws -> [MyStudy] {
        fetchCount += 1
        let remaining = waiters.filter { $0.0 > fetchCount }
        waiters.filter { $0.0 <= fetchCount }.forEach { $0.1.resume() }
        waiters = remaining
        return try await withCheckedThrowingContinuation { continuations.append($0) }
    }
}
