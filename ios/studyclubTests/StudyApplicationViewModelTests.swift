import Combine
import Foundation
import XCTest
@testable import studyclub

@MainActor
final class StudyApplicationViewModelTests: XCTestCase {
    func testInitialLoadTransitionsToEditingAndRetryRecoversFromError() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.failure(StudyApplicationError.unavailable))

        let viewModel = StudyApplicationViewModel(
            studyID: "10",
            repository: repo,
            initialDiscordNickname: "홍길동/iOS"
        )
        XCTAssertEqual(viewModel.currentState, .loading)
        await waitUntil { if case .loadError = viewModel.currentState { true } else { false } }
        XCTAssertFalse(viewModel.hasUnsavedChanges)
        XCTAssertEqual(viewModel.discordNickname, "홍길동/iOS")

        let form = Self.sampleForm(studyID: "10", schedule: "매주 목 20:00", questionVersion: "v1")
        await repo.setFetchFormResult(.success(form))
        viewModel.reloadForm()
        await waitUntil { viewModel.currentState == .editing }
        XCTAssertEqual(viewModel.form, form)
        XCTAssertFalse(viewModel.hasUnsavedChanges)
    }

    func testLegacyLockedFormStillAllowsEditingAndSubmitting() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(ApplicationForm(
            studyID: "10",
            title: "기존 신청",
            category: "SOFTWARE",
            summary: "요약",
            locked: true,
            lockReason: "captain-edit-lock"
        )))

        let viewModel = StudyApplicationViewModel(
            studyID: "10",
            repository: repo,
            initialDiscordNickname: "길동"
        )
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.submit()
        await waitUntil { viewModel.currentState == .submitted }
        let submitCount = await repo.submitCount
        XCTAssertEqual(submitCount, 1)
    }

    func testDiscordNicknamePrefillsNonBlankPerJavaIsBlankAndIsAlwaysEditable() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))

        let nbspVM = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "\u{00A0}")
        await waitUntil { nbspVM.currentState == .editing }
        XCTAssertEqual(nbspVM.discordNickname, "\u{00A0}")
        XCTAssertFalse(nbspVM.hasUnsavedChanges)
        nbspVM.updateDiscordNickname("변경됨")
        XCTAssertTrue(nbspVM.hasUnsavedChanges)
        XCTAssertEqual(nbspVM.discordNickname, "변경됨")
        nbspVM.updateDiscordNickname("\u{00A0}")
        XCTAssertFalse(nbspVM.hasUnsavedChanges)

        nbspVM.updateDiscordNickname("")
        nbspVM.toggleDay(.mon)
        nbspVM.submit()
        XCTAssertEqual(nbspVM.errorMessage(for: .discordNickname), "Discord 닉네임을 입력해 주세요.")

        let ideographicBlankVM = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "\u{3000}")
        XCTAssertEqual(ideographicBlankVM.discordNickname, "")

        let nilVM = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: nil)
        XCTAssertEqual(nilVM.discordNickname, "")
    }

    func testValidationSetsInlineErrorsAndEmitsFirstInvalidFieldInOrder() async {
        let repo = ApplicationFormRepositoryDouble()
        let form = Self.sampleForm(studyID: "1", schedule: "매주 목 20:00", questionVersion: "v1")
        await repo.setFetchFormResult(.success(form))

        let viewModel = StudyApplicationViewModel(
            studyID: "1",
            repository: repo,
            initialDiscordNickname: nil
        )
        await waitUntil { viewModel.currentState == .editing }

        var scrollTargets: [ApplicationValidationField] = []
        let sub = viewModel.scrollToFieldPublisher.sink { scrollTargets.append($0) }

        viewModel.submit()
        XCTAssertEqual(scrollTargets, [.discordNickname])
        XCTAssertNotNil(viewModel.errorMessage(for: .discordNickname))
        XCTAssertNotNil(viewModel.errorMessage(for: .availableDays))
        XCTAssertNotNil(viewModel.errorMessage(for: .scheduleAgreed))
        XCTAssertNotNil(viewModel.errorMessage(for: .answer(questionID: "goal")))

        viewModel.updateDiscordNickname("신규닉네임")
        XCTAssertTrue(viewModel.hasUnsavedChanges)
        XCTAssertNil(viewModel.errorMessage(for: .discordNickname))

        viewModel.toggleDay(.thu)
        viewModel.toggleDay(.mon)
        XCTAssertEqual(viewModel.availableDays, [.mon, .thu])
        viewModel.submit()
        XCTAssertEqual(scrollTargets.last, .scheduleAgreed)

        viewModel.updateScheduleAgreed(true)
        viewModel.selectRadioOther(for: "level")
        viewModel.submit()
        XCTAssertEqual(scrollTargets.last, .answer(questionID: "goal"))

        viewModel.updateTextAnswer("목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.submit()
        XCTAssertEqual(scrollTargets.last, .answer(questionID: "level"))
        XCTAssertEqual(viewModel.errorMessage(for: .answer(questionID: "level")), "기타 내용을 입력해 주세요.")

        let submitCount = await repo.submitCount
        XCTAssertEqual(submitCount, 0)
        withExtendedLifetime(sub) {}
    }

    func testDirtyFlagRevertsCleanlyWhenUserUndoesChanges() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: nil)))

        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "nick")
        await waitUntil { viewModel.currentState == .editing }
        XCTAssertFalse(viewModel.hasUnsavedChanges)

        viewModel.toggleDay(.mon)
        XCTAssertTrue(viewModel.hasUnsavedChanges)
        viewModel.toggleDay(.mon)
        XCTAssertFalse(viewModel.hasUnsavedChanges)

        let submission = viewModel.buildSubmission(for: viewModel.form!)
        XCTAssertNil(submission.scheduleAgreed)
        XCTAssertNil(submission.questionVersion)
    }

    func testFormChangedRefetchesAndPreservesOnlyUnchangedAnswersAndBindsNewVersion() async {
        let repo = ApplicationFormRepositoryDouble()
        let v1 = ApplicationForm(
            studyID: "1",
            title: "신청 v1",
            schedule: "매주 목 20:00",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true),
                ApplicationQuestion(id: "level", label: "수준", type: .radio, required: true, options: ["입문", "중급"], allowOther: true),
                ApplicationQuestion(id: "track", label: "트랙", type: .select, required: false, options: ["A", "B"])
            ],
            questionVersion: "v1"
        )
        let v2 = ApplicationForm(
            studyID: "1",
            title: "신청 v2",
            schedule: "매주 목 20:00",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true, description: "추가 안내", showInRoster: true),
                ApplicationQuestion(id: "level", label: "현재 수준", type: .radio, required: true, options: ["입문", "중급"], allowOther: true),
                ApplicationQuestion(id: "newQ", label: "새 질문", type: .text, required: false)
            ],
            questionVersion: "v2"
        )
        await repo.setFetchFormResult(.success(v1))
        await repo.setSubmitBehavior(.fail(StudyApplicationError.formChanged))

        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }

        viewModel.toggleDay(.mon)
        viewModel.updateScheduleAgreed(true)
        viewModel.updateTextAnswer("완주하기", for: "goal")
        viewModel.selectRadioOther(for: "level")
        viewModel.updateOtherText("시니어", for: "level")
        viewModel.selectDropdownOption("A", for: "track")

        await repo.setFetchFormResult(.success(v2))
        viewModel.submit()
        await waitUntil { viewModel.currentState == .editing && viewModel.form?.questionVersion == "v2" }

        XCTAssertEqual(viewModel.noticeBanner, "신청 폼이 변경되었어요. 변경된 질문을 확인한 뒤 다시 제출해 주세요.")
        XCTAssertEqual(viewModel.textAnswer(for: "goal"), "완주하기")
        XCTAssertFalse(viewModel.isRadioOtherSelected(for: "level"))
        XCTAssertEqual(viewModel.otherText(for: "level"), "")
        XCTAssertNil(viewModel.selectedSelectOption(for: "track"))
        XCTAssertTrue(viewModel.hasUnsavedChanges)

        await repo.setSubmitBehavior(.succeed)
        viewModel.selectRadioOption("중급", for: "level")
        viewModel.submit()
        await waitUntil { viewModel.currentState == .submitted }

        let submitted = await repo.submittedSubmissions
        XCTAssertEqual(submitted.last?.questionVersion, "v2")
    }

    func testConflictReloadFailureAndMismatchedStudyIDBlockStaleResubmitUntilReloadSucceeds() async {
        let repo = ApplicationFormRepositoryDouble()
        let v1 = Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")
        let wrongStudyV2 = Self.sampleForm(studyID: "999", schedule: nil, questionVersion: "v2")
        let v2 = Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v2")

        await repo.setFetchFormResult(.success(v1))
        await repo.setSubmitBehavior(.fail(StudyApplicationError.formChanged))

        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("보존할 목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.selectRadioOption("입문", for: "level")
        viewModel.selectDropdownOption("발제 참여", for: "track")

        // First reload after 409 fails.
        await repo.setFetchFormResult(.failure(StudyApplicationError.unavailable))
        viewModel.submit()
        await waitUntil { if case .reloadRequired = viewModel.currentState { true } else { false } }
        XCTAssertTrue(viewModel.hasUnsavedChanges)

        // Calling submit() while reloadRequired must NOT POST the rejected stale version.
        viewModel.submit()
        let countAfterBlockedSubmit = await repo.submitCount
        XCTAssertEqual(countAfterBlockedSubmit, 1)

        // Mismatched studyID must also keep .reloadRequired.
        await repo.setFetchFormResult(.success(wrongStudyV2))
        viewModel.retryConflictReload()
        await repo.waitUntilFetchCount(3)
        await waitUntil {
            if case .reloadRequired = viewModel.currentState { return true }
            return false
        }
        let fetchCountAfterWrong = await repo.fetchFormCount
        XCTAssertGreaterThanOrEqual(fetchCountAfterWrong, 3)
        let countAfterWrongReload = await repo.submitCount
        XCTAssertEqual(countAfterWrongReload, 1)

        // Valid v2 reload restores .editing with preserved draft and binds v2 on submit.
        await repo.setFetchFormResult(.success(v2))
        viewModel.retryConflictReload()
        await waitUntil { viewModel.currentState == .editing && viewModel.form?.questionVersion == "v2" }
        XCTAssertEqual(viewModel.textAnswer(for: "goal"), "보존할 목표")
        XCTAssertEqual(viewModel.selectedSelectOption(for: "track"), "발제 참여")

        await repo.setSubmitBehavior(.succeed)
        viewModel.submit()
        await waitUntil { viewModel.currentState == .submitted }
        let submissions = await repo.submittedSubmissions
        XCTAssertEqual(submissions.count, 2)
        XCTAssertEqual(submissions.last?.questionVersion, "v2")
    }

    func testDiscordLinkRequiredKeepsAllFormInputsAndUsesPinnedSessionToken() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: "매주 목 20:00", questionVersion: "v1")))
        await repo.setSubmitBehavior(.fail(StudyApplicationError.discordLinkRequired))

        let pinnedToken = UUID()
        let wrongContextToken = UUID()
        let liveToken: UUID? = pinnedToken
        let viewModel = StudyApplicationViewModel(
            studyID: "1",
            repository: repo,
            initialDiscordNickname: nil,
            expectedSessionToken: pinnedToken,
            currentSessionToken: { liveToken },
            discordPromptContext: {
                .init(guidance: "웹에서 현재 계정(민수)으로 연결", sessionToken: wrongContextToken)
            }
        )
        await waitUntil { viewModel.currentState == .editing }

        var prompts: [StudyApplicationViewModel.DiscordPrompt] = []
        let sub = viewModel.discordLinkRequiredPublisher.sink { prompts.append($0) }

        viewModel.updateDiscordNickname("민수#1234")
        viewModel.toggleDay(.fri)
        viewModel.updateScheduleAgreed(true)
        viewModel.updateTextAnswer("목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.selectRadioOption("입문", for: "level")
        viewModel.toggleCheckboxOption("테스트", for: "interests")
        viewModel.toggleCheckboxOther(for: "interests")
        viewModel.updateOtherText("성능", for: "interests")
        viewModel.selectDropdownOption("발제 참여", for: "track")

        // Ensure prompt uses pinnedToken even though discordPromptContext returns a different token.
        XCTAssertNotEqual(wrongContextToken, pinnedToken)
        viewModel.submit()

        await waitUntil { !prompts.isEmpty }
        XCTAssertEqual(viewModel.currentState, .editing)
        XCTAssertEqual(prompts.first?.sessionToken, pinnedToken)
        XCTAssertEqual(viewModel.discordNickname, "민수#1234")
        XCTAssertEqual(viewModel.availableDays, [.fri])
        XCTAssertTrue(viewModel.scheduleAgreed)
        XCTAssertEqual(viewModel.textAnswer(for: "goal"), "목표")
        XCTAssertEqual(viewModel.textAnswer(for: "motivation"), "동기")
        XCTAssertEqual(viewModel.selectedRadioOption(for: "level"), "입문")
        XCTAssertEqual(viewModel.selectedCheckboxOptions(for: "interests"), ["테스트"])
        XCTAssertTrue(viewModel.isCheckboxOtherSelected(for: "interests"))
        XCTAssertEqual(viewModel.otherText(for: "interests"), "성능")
        XCTAssertEqual(viewModel.selectedSelectOption(for: "track"), "발제 참여")
        withExtendedLifetime(sub) {}
    }

    func testPinnedSessionChangeInvalidatesInFlightSubmitAndBlocksCallback() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
        await repo.setSuspendSubmit(true)

        let pinnedToken = UUID()
        var liveToken: UUID? = pinnedToken
        let statusSubject = CurrentValueSubject<DetailViewModel.SessionStatus, Never>(.member(Member(nickname: "A", discordLinked: true)))
        var didSubmit = false

        let viewModel = StudyApplicationViewModel(
            studyID: "1",
            repository: repo,
            initialDiscordNickname: "길동",
            expectedSessionToken: pinnedToken,
            currentSessionToken: { liveToken },
            sessionStatusPublisher: statusSubject.eraseToAnyPublisher(),
            onSubmitted: { didSubmit = true }
        )
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.selectRadioOption("입문", for: "level")
        viewModel.selectDropdownOption("발제 참여", for: "track")

        viewModel.submit()
        await repo.waitUntilSubmitStarted()

        // Switch session token mid-flight.
        liveToken = UUID()
        statusSubject.send(.member(Member(nickname: "B", discordLinked: true)))
        await repo.resumeSuspendedSubmit(with: .success(()))

        await waitUntil { if case .unavailable = viewModel.currentState { true } else { false } }
        XCTAssertFalse(didSubmit)
        XCTAssertFalse(viewModel.hasUnsavedChanges)
    }

    func testConflictReloadCancellationKeepsReloadRequiredAndFiltersChangedQuestions() async {
        let repo = ApplicationFormRepositoryDouble()
        let v1 = ApplicationForm(
            studyID: "1",
            title: "신청 v1",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true),
                ApplicationQuestion(id: "level", label: "수준", type: .text, required: false)
            ],
            questionVersion: "v1"
        )
        let v2 = ApplicationForm(
            studyID: "1",
            title: "신청 v2",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true),
                ApplicationQuestion(id: "level", label: "현재 수준", type: .text, required: false)
            ],
            questionVersion: "v2"
        )
        await repo.setFetchFormResult(.success(v1))
        await repo.setSubmitBehavior(.fail(StudyApplicationError.formChanged))

        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("유지될 목표", for: "goal")
        viewModel.updateTextAnswer("사라질 수준", for: "level")

        // First reload after 409 throws CancellationError -> must enter .reloadRequired and keep dirty draft.
        await repo.setFetchFormResult(.failure(CancellationError()))
        viewModel.submit()
        await waitUntil { if case .reloadRequired = viewModel.currentState { true } else { false } }
        XCTAssertTrue(viewModel.hasUnsavedChanges)

        // Calling submit() while .reloadRequired must not re-POST.
        viewModel.submit()
        let blockedCount = await repo.submitCount
        XCTAssertEqual(blockedCount, 1)

        // Next GET reload returns v2 with changed label for "level" -> must preserve only "goal".
        await repo.setFetchFormResult(.success(v2))
        viewModel.reloadForm()
        await waitUntil { viewModel.currentState == .editing && viewModel.form?.questionVersion == "v2" }
        XCTAssertEqual(viewModel.textAnswer(for: "goal"), "유지될 목표")
        XCTAssertEqual(viewModel.textAnswer(for: "level"), "")
        XCTAssertTrue(viewModel.hasUnsavedChanges)
    }

    func testCancelledSubmitVerifiesStatusWithoutRePostingAndHandlesAllOutcomes() async {
        // 1) Failure -> retry GET only -> .applied -> .submitted + onSubmitted once.
        do {
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
            await repo.setSuspendSubmit(true)
            await repo.setSuspendStatus(true)

            var uncertainCount = 0
            var submittedCount = 0
            let viewModel = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                onSubmitted: { submittedCount += 1 },
                onStatusUncertain: { uncertainCount += 1 }
            )
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("목표", for: "goal")
            viewModel.updateTextAnswer("동기", for: "motivation")
            viewModel.selectRadioOption("입문", for: "level")
            viewModel.selectDropdownOption("발제 참여", for: "track")

            viewModel.submit()
            await repo.waitUntilSubmitStarted()
            await repo.resumeSuspendedSubmit(with: .failure(CancellationError()))
            await repo.waitUntilStatusCount(1)
            if case .verifyingSubmission = viewModel.currentState {
                XCTAssertFalse(viewModel.hasUnsavedChanges)
            } else {
                XCTFail("Expected verifyingSubmission after cancelled POST")
            }
            XCTAssertEqual(uncertainCount, 1)

            // Re-POST must be blocked while verifying.
            viewModel.submit()
            let countWhileVerifying = await repo.submitCount
            XCTAssertEqual(countWhileVerifying, 1)

            // Verification GET failure -> .verificationFailed; submit still blocked.
            await repo.resumeSuspendedStatus(at: 0, with: .failure(StudyApplicationError.unavailable))
            await waitUntil { if case .verificationFailed = viewModel.currentState { true } else { false } }
            viewModel.submit()
            let countWhileFailed = await repo.submitCount
            XCTAssertEqual(countWhileFailed, 1)

            // Retry performs GET only and resolves .applied -> .submitted.
            viewModel.retrySubmissionVerification()
            await repo.waitUntilStatusCount(2)
            await repo.resumeSuspendedStatus(
                at: 1,
                with: .success(MyApplicationStatus(applied: true, applicationID: "12", submittedAt: nil, withdrawn: false))
            )
            await waitUntil { viewModel.currentState == .submitted }
            XCTAssertEqual(submittedCount, 1)
            let finalSubmitCount = await repo.submitCount
            XCTAssertEqual(finalSubmitCount, 1)
        }

        // 2) Verification GET returns .none -> returns to .editing with draft intact.
        do {
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
            await repo.setSuspendSubmit(true)
            await repo.setSuspendStatus(true)

            var submittedCount = 0
            let viewModel = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                onSubmitted: { submittedCount += 1 }
            )
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("목표", for: "goal")
            viewModel.updateTextAnswer("동기", for: "motivation")
            viewModel.selectRadioOption("입문", for: "level")
            viewModel.selectDropdownOption("발제 참여", for: "track")

            viewModel.submit()
            await repo.waitUntilSubmitStarted()
            await repo.resumeSuspendedSubmit(with: .failure(CancellationError()))
            await repo.waitUntilStatusCount(1)
            await repo.resumeSuspendedStatus(
                at: 0,
                with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false))
            )
            await waitUntil { viewModel.currentState == .editing }
            XCTAssertEqual(submittedCount, 0)
            XCTAssertTrue(viewModel.hasUnsavedChanges)
            XCTAssertNotNil(viewModel.submitErrorMessage)
        }

        // 3) Verification GET returns .withdrawn -> .unavailable + onStatusUncertain.
        do {
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
            await repo.setSuspendSubmit(true)
            await repo.setSuspendStatus(true)

            var uncertainCount = 0
            let viewModel = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                onStatusUncertain: { uncertainCount += 1 }
            )
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("목표", for: "goal")
            viewModel.updateTextAnswer("동기", for: "motivation")
            viewModel.selectRadioOption("입문", for: "level")
            viewModel.selectDropdownOption("발제 참여", for: "track")

            viewModel.submit()
            await repo.waitUntilSubmitStarted()
            await repo.resumeSuspendedSubmit(with: .failure(CancellationError()))
            await repo.waitUntilStatusCount(1)
            await repo.resumeSuspendedStatus(
                at: 0,
                with: .success(MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: true))
            )
            await waitUntil {
                if case let .unavailable(title, _) = viewModel.currentState {
                    return title == "참여 중단된 스터디예요"
                }
                return false
            }
            XCTAssertEqual(uncertainCount, 2)
        }
    }

    func testCommittedSubmitStillSucceedsAfterFlagOFFNotificationWhileInFlight() async {
        // Success path: 201 after OFF notification must still finish `.submitted` and call `onSubmitted` once.
        do {
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
            await repo.setSuspendSubmit(true)

            var flagEnabled = true
            var submittedCount = 0
            let viewModel = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                isStudyApplicationEnabled: { flagEnabled },
                onSubmitted: { submittedCount += 1 }
            )
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("목표", for: "goal")
            viewModel.updateTextAnswer("동기", for: "motivation")
            viewModel.selectRadioOption("입문", for: "level")
            viewModel.selectDropdownOption("발제 참여", for: "track")

            viewModel.submit()
            await repo.waitUntilSubmitStarted()

            // Flip flag OFF and fire the real notification handler while POST is suspended.
            flagEnabled = false
            viewModel.refreshApplicationFlag()
            XCTAssertEqual(viewModel.currentState, .submitting)

            await repo.resumeSuspendedSubmit(with: .success(()))
            await waitUntil { viewModel.currentState == .submitted }
            XCTAssertEqual(submittedCount, 1)
        }

        // Failure path: non-201 failure after OFF notification must transition to `.unavailable`.
        do {
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
            await repo.setSuspendSubmit(true)

            var flagEnabled = true
            var submittedCount = 0
            let viewModel = StudyApplicationViewModel(
                studyID: "1",
                repository: repo,
                initialDiscordNickname: "길동",
                isStudyApplicationEnabled: { flagEnabled },
                onSubmitted: { submittedCount += 1 }
            )
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("목표", for: "goal")
            viewModel.updateTextAnswer("동기", for: "motivation")
            viewModel.selectRadioOption("입문", for: "level")
            viewModel.selectDropdownOption("발제 참여", for: "track")

            viewModel.submit()
            await repo.waitUntilSubmitStarted()
            flagEnabled = false
            viewModel.refreshApplicationFlag()
            await repo.resumeSuspendedSubmit(with: .failure(StudyApplicationError.unavailable))
            await waitUntil { if case .unavailable = viewModel.currentState { true } else { false } }
            XCTAssertEqual(submittedCount, 0)
        }
    }

    func testFlagTurnedOFFWhileEditingExpiresFormImmediately() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
        var flagEnabled = true
        let viewModel = StudyApplicationViewModel(
            studyID: "1",
            repository: repo,
            initialDiscordNickname: "길동",
            isStudyApplicationEnabled: { flagEnabled }
        )
        await waitUntil { viewModel.currentState == .editing }

        flagEnabled = false
        viewModel.refreshApplicationFlag()
        if case .unavailable = viewModel.currentState {
            XCTAssertFalse(viewModel.hasUnsavedChanges)
        } else {
            XCTFail("Expected unavailable state after flag OFF")
        }
        viewModel.submit()
        let countWhenOff = await repo.submitCount
        XCTAssertEqual(countWhenOff, 0)
    }

    func testSingleFlightSubmitPreventsDuplicateRequestsAndFiresCallbackOnSuccess() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
        await repo.setSuspendSubmit(true)

        var didSubmitCallback = false
        let viewModel = StudyApplicationViewModel(
            studyID: "1",
            repository: repo,
            initialDiscordNickname: "길동",
            onSubmitted: { didSubmitCallback = true }
        )
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.selectRadioOption("입문", for: "level")
        viewModel.selectDropdownOption("실습 중심", for: "track")

        viewModel.submit()
        await waitUntil { viewModel.currentState == .submitting }
        await repo.waitUntilSubmitStarted()
        viewModel.submit()
        let singleSubmitCount = await repo.submitCount
        XCTAssertEqual(singleSubmitCount, 1)

        await repo.resumeSuspendedSubmit(with: .success(()))
        await waitUntil { viewModel.currentState == .submitted }
        XCTAssertTrue(didSubmitCallback)
        XCTAssertFalse(viewModel.hasUnsavedChanges)
    }

    func testTrailingSpaceAndCombiningCharacterQuestionIDsFromMapperBindInlineErrorsExactly() async {
        for specialID in ["track: extra ", "\u{0301}track "] {
            let form = ApplicationForm(
                studyID: "1",
                title: "특수 ID 폼",
                category: "SOFTWARE",
                summary: "요약",
                questions: [
                    ApplicationQuestion(id: specialID, label: "특수 질문", type: .text, required: true)
                ]
            )
            let mappedError = StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data("{\"errorCode\":\"INVALID_INPUT\",\"errorMessage\":\"answers.\(specialID): max\"}".utf8)
            )
            let repo = ApplicationFormRepositoryDouble()
            await repo.setFetchFormResult(.success(form))
            await repo.setSubmitBehavior(.fail(mappedError))

            let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
            await waitUntil { viewModel.currentState == .editing }

            var scrollTargets: [ApplicationValidationField] = []
            let sub = viewModel.scrollToFieldPublisher.sink { scrollTargets.append($0) }

            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("값", for: specialID)
            viewModel.submit()

            await waitUntil { viewModel.currentState == .editing && viewModel.errorMessage(for: .answer(questionID: specialID)) != nil }
            XCTAssertEqual(viewModel.errorMessage(for: .answer(questionID: specialID)), "200자 이하로 입력해 주세요.")
            XCTAssertNil(viewModel.errorMessage(for: .answer(questionID: String(specialID.dropLast()))))
            XCTAssertEqual(scrollTargets, [.answer(questionID: specialID)])
            withExtendedLifetime(sub) {}
        }
    }

    func testCanonicallyEquivalentQuestionIDsStayDistinctInErrorsAndAnswers() async {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let form = ApplicationForm(
            studyID: "1",
            title: "유니코드 ID",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: composed, label: "NFC", type: .text, required: true),
                ApplicationQuestion(id: decomposed, label: "NFD", type: .text, required: true)
            ]
        )
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(form))

        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }

        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("nfc-only", for: composed)
        viewModel.submit()

        XCTAssertNil(viewModel.errorMessage(for: .answer(questionID: composed)))
        XCTAssertEqual(viewModel.errorMessage(for: .answer(questionID: decomposed)), "필수 항목을 입력하거나 선택해 주세요.")
        XCTAssertEqual(viewModel.textAnswer(for: composed), "nfc-only")
        XCTAssertEqual(viewModel.textAnswer(for: decomposed), "")
    }

    func testMapsAllRemainingServerErrorsToUserFriendlyKoreanCopy() async {
        let cases: [(StudyApplicationError, String)] = [
            (.studyWithdrawn, "참여 중단된 스터디는 다시 신청할 수 없어요."),
            (.conflict(.alreadyApplied), "이미 신청한 스터디예요."),
            (.conflict(.alreadyParticipating), "이미 참여 중인 스터디예요."),
            (.conflict(.capacityFull), "정원이 가득 차 신청할 수 없어요."),
            (.conflict(.recruitmentClosed), "모집이 마감되어 신청할 수 없어요."),
            (.conflict(.unknown("raw backend text")), "신청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요."),
            (.unauthorized, "로그인이 필요해요. 다시 로그인한 뒤 시도해 주세요."),
            (.notFound, "스터디를 찾을 수 없어요."),
            (.featureUnavailable, "스터디 신청 기능은 아직 준비 중이에요."),
            (.invalidData, "신청 정보를 처리하지 못했어요. 다시 시도해 주세요."),
            (.unavailable, "네트워크 연결을 확인하고 잠시 후 다시 시도해 주세요.")
        ]

        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))
        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)
        viewModel.updateTextAnswer("목표", for: "goal")
        viewModel.updateTextAnswer("동기", for: "motivation")
        viewModel.selectRadioOption("입문", for: "level")
        viewModel.selectDropdownOption("발제 참여", for: "track")

        for (error, expectedMessage) in cases {
            await repo.setSubmitBehavior(.fail(error))
            viewModel.submit()
            await waitUntil { viewModel.currentState == .editing && viewModel.submitErrorMessage != nil }
            XCTAssertEqual(viewModel.submitErrorMessage, expectedMessage)
        }
    }

    func testApplyRefreshedMemberUpdatesOnlyUneditedBlankNickname() async {
        let repo = ApplicationFormRepositoryDouble()
        await repo.setFetchFormResult(.success(Self.sampleForm(studyID: "1", schedule: nil, questionVersion: "v1")))

        let unedited = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: nil)
        unedited.applyRefreshedMember(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_dc"))
        XCTAssertEqual(unedited.discordNickname, "minsu_dc")

        let edited = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: nil)
        await waitUntil { edited.currentState == .editing }
        edited.updateDiscordNickname("직접입력")
        edited.applyRefreshedMember(Member(nickname: "민수", discordLinked: true, discordNickname: "minsu_dc"))
        XCTAssertEqual(edited.discordNickname, "직접입력")
    }

    private static func sampleForm(studyID: Study.ID, schedule: String?, questionVersion: String?) -> ApplicationForm {
        ApplicationForm(
            studyID: studyID,
            title: "스터디 신청",
            description: "설명",
            schedule: schedule,
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true, showInRoster: true),
                ApplicationQuestion(id: "motivation", label: "동기", type: .textarea, required: true),
                ApplicationQuestion(id: "level", label: "수준", type: .radio, required: true, options: ["입문", "중급"], allowOther: true),
                ApplicationQuestion(id: "interests", label: "관심사", type: .checkbox, required: false, options: ["아키텍처", "테스트"], allowOther: true),
                ApplicationQuestion(id: "track", label: "참여 방식", type: .select, required: true, options: ["발제 참여", "실습 중심"], allowOther: false)
            ],
            questionVersion: questionVersion
        )
    }

    private func waitUntil(_ condition: @escaping () -> Bool) async {
        for _ in 0..<400 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for condition")
    }
}

private actor ApplicationFormRepositoryDouble: RepositoryProtocol {
    enum SubmitBehavior {
        case succeed
        case fail(any Error)
    }

    private var fetchFormResult: Result<ApplicationForm, any Error> = .failure(StudyApplicationError.unavailable)
    private var submitBehavior: SubmitBehavior = .succeed
    private var suspendSubmit = false
    private var suspendStatus = false
    private var submitContinuation: CheckedContinuation<Void, any Error>?
    private var statusContinuations: [CheckedContinuation<MyApplicationStatus, any Error>] = []
    private var submitStartedWaiters: [CheckedContinuation<Void, Never>] = []
    private var statusWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var fetchWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var fetchFormCount = 0
    private(set) var submitCount = 0
    private(set) var statusFetchCount = 0
    private(set) var submittedSubmissions: [ApplicationSubmission] = []

    func waitUntilFetchCount(_ target: Int) async {
        if fetchFormCount >= target { return }
        await withCheckedContinuation { fetchWaiters.append((target, $0)) }
    }

    func waitUntilStatusCount(_ target: Int) async {
        if statusFetchCount >= target { return }
        await withCheckedContinuation { statusWaiters.append((target, $0)) }
    }

    func setFetchFormResult(_ result: Result<ApplicationForm, any Error>) {
        fetchFormResult = result
    }

    func setSubmitBehavior(_ behavior: SubmitBehavior) {
        submitBehavior = behavior
    }

    func setSuspendSubmit(_ suspend: Bool) {
        suspendSubmit = suspend
    }

    func setSuspendStatus(_ suspend: Bool) {
        suspendStatus = suspend
    }

    func waitUntilSubmitStarted() async {
        if submitCount > 0 { return }
        await withCheckedContinuation { continuation in
            submitStartedWaiters.append(continuation)
        }
    }

    func resumeSuspendedSubmit(with result: Result<Void, any Error>) {
        submitContinuation?.resume(with: result)
        submitContinuation = nil
    }

    func resumeSuspendedStatus(at index: Int, with result: Result<MyApplicationStatus, any Error>) {
        statusContinuations[index].resume(with: result)
    }

    func fetchStudies(offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func fetchStudy(id: Study.ID) async throws -> StudyDetail { throw RepositoryError.notFound }
    func fetchMyStudies() async throws -> [MyStudy] { [] }

    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        statusFetchCount += 1
        let remaining = statusWaiters.filter { $0.0 > statusFetchCount }
        statusWaiters.filter { $0.0 <= statusFetchCount }.forEach { $0.1.resume() }
        statusWaiters = remaining
        if suspendStatus {
            return try await withCheckedThrowingContinuation { statusContinuations.append($0) }
        }
        return MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        fetchFormCount += 1
        let remaining = fetchWaiters.filter { $0.0 > fetchFormCount }
        fetchWaiters.filter { $0.0 <= fetchFormCount }.forEach { $0.1.resume() }
        fetchWaiters = remaining
        return try fetchFormResult.get()
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        submitCount += 1
        submittedSubmissions.append(submission)
        let waiters = submitStartedWaiters
        submitStartedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if suspendSubmit {
            try await withCheckedThrowingContinuation { continuation in
                submitContinuation = continuation
            }
            return
        }
        switch submitBehavior {
        case .succeed:
            return
        case let .fail(error):
            throw error
        }
    }
}
