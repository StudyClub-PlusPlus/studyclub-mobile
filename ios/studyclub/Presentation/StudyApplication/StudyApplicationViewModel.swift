import Combine
import Foundation

@MainActor
final class StudyApplicationViewModel {
    enum State: Equatable {
        case loading
        case loadError(message: String)
        case editing
        case reloadRequired(message: String)
        case submitting
        case verifyingSubmission(message: String)
        case verificationFailed(message: String)
        case submitted
        case unavailable(title: String, message: String)
    }

    private enum CancellationContext {
        case initialLoad
        case conflictReload
        case submit
    }

    struct DiscordPrompt: Equatable {
        let guidance: String
        let sessionToken: UUID?
    }

    private enum UTF16FieldKey: Hashable {
        case discordNickname
        case availableDays
        case scheduleAgreed
        case answers
        case answer([UTF16.CodeUnit])

        init(_ field: ApplicationValidationField) {
            switch field {
            case .discordNickname: self = .discordNickname
            case .availableDays: self = .availableDays
            case .scheduleAgreed: self = .scheduleAgreed
            case .answers: self = .answers
            case let .answer(questionID): self = .answer(Array(questionID.utf16))
            }
        }
    }

    private struct UTF16QuestionKey: Hashable {
        let units: [UTF16.CodeUnit]

        init(_ questionID: String) {
            units = Array(questionID.utf16)
        }
    }

    private struct DraftSnapshot: Equatable {
        let discordNickname: String
        let availableDays: [ApplicationDay]
        let scheduleAgreed: Bool
        let textAnswers: [UTF16QuestionKey: String]
        let radioPresetOptions: [UTF16QuestionKey: String]
        let radioOtherSelected: Set<UTF16QuestionKey>
        let checkboxPresetOptions: [UTF16QuestionKey: [String]]
        let checkboxOtherSelected: Set<UTF16QuestionKey>
        let otherTexts: [UTF16QuestionKey: String]
        let selectOptions: [UTF16QuestionKey: String]
    }

    private static let answersPrefixUTF16 = Array("answers.".utf16)

    let studyID: Study.ID
    let expectedSessionToken: UUID?
    private let repository: any RepositoryProtocol
    private let currentSessionTokenProvider: () -> UUID?
    private let isStudyApplicationEnabledProvider: () -> Bool
    private let onSubmitted: (() -> Void)?
    private let onStatusUncertain: (() -> Void)?
    private let onSubmissionVerificationStateChange: ((Bool) -> Void)?
    private let discordPromptContext: (() -> DiscordPrompt)?
    private var sessionSubscription: AnyCancellable?

    private let stateSubject = CurrentValueSubject<State, Never>(.loading)
    private let scrollToFieldSubject = PassthroughSubject<ApplicationValidationField, Never>()
    private let discordLinkRequiredSubject = PassthroughSubject<DiscordPrompt, Never>()

    var statePublisher: AnyPublisher<State, Never> { stateSubject.eraseToAnyPublisher() }
    var scrollToFieldPublisher: AnyPublisher<ApplicationValidationField, Never> { scrollToFieldSubject.eraseToAnyPublisher() }
    var discordLinkRequiredPublisher: AnyPublisher<DiscordPrompt, Never> { discordLinkRequiredSubject.eraseToAnyPublisher() }
    var currentState: State { stateSubject.value }

    private(set) var form: ApplicationForm?
    private(set) var formRenderRevision = 0
    private(set) var noticeBanner: String?
    private(set) var submitErrorMessage: String?

    private(set) var discordNickname: String
    private var didEditDiscordNickname = false
    private(set) var availableDays: [ApplicationDay] = []
    private(set) var scheduleAgreed = false

    private var textAnswers: [UTF16QuestionKey: String] = [:]
    private var radioPresetOptions: [UTF16QuestionKey: String] = [:]
    private var radioOtherSelected: Set<UTF16QuestionKey> = []
    private var checkboxPresetOptions: [UTF16QuestionKey: [String]] = [:]
    private var checkboxOtherSelected: Set<UTF16QuestionKey> = []
    private var otherTexts: [UTF16QuestionKey: String] = [:]
    private var selectOptions: [UTF16QuestionKey: String] = [:]
    private var fieldErrors: [UTF16FieldKey: String] = [:]
    private let initialSnapshot: DraftSnapshot

    private var isSubmitting = false
    private var loadTask: Task<Void, Never>?
    private var submitTask: Task<Void, Never>?
    private var verificationTask: Task<Void, Never>?

    convenience init(
        studyID: Study.ID,
        initialDiscordNickname: String?,
        expectedSessionToken: UUID? = nil,
        onSubmitted: (() -> Void)? = nil,
        discordPromptContext: (() -> DiscordPrompt)? = nil
    ) {
        self.init(
            studyID: studyID,
            repository: RepositoryFactory.makeDetailRepository(),
            initialDiscordNickname: initialDiscordNickname,
            expectedSessionToken: expectedSessionToken,
            onSubmitted: onSubmitted,
            discordPromptContext: discordPromptContext
        )
    }

    init(
        studyID: Study.ID,
        repository: any RepositoryProtocol,
        initialDiscordNickname: String?,
        expectedSessionToken: UUID? = nil,
        currentSessionToken: (() -> UUID?)? = nil,
        sessionStatusPublisher: AnyPublisher<DetailViewModel.SessionStatus, Never>? = nil,
        isStudyApplicationEnabled: @escaping () -> Bool = { true },
        startWithSubmissionVerification: Bool = false,
        onSubmitted: (() -> Void)? = nil,
        onStatusUncertain: (() -> Void)? = nil,
        onSubmissionVerificationStateChange: ((Bool) -> Void)? = nil,
        discordPromptContext: (() -> DiscordPrompt)? = nil
    ) {
        self.studyID = studyID
        self.repository = repository
        self.expectedSessionToken = expectedSessionToken
        self.currentSessionTokenProvider = currentSessionToken ?? { expectedSessionToken }
        self.isStudyApplicationEnabledProvider = isStudyApplicationEnabled
        self.onSubmitted = onSubmitted
        self.onStatusUncertain = onStatusUncertain
        self.onSubmissionVerificationStateChange = onSubmissionVerificationStateChange
        self.discordPromptContext = discordPromptContext
        if let initialDiscordNickname, !initialDiscordNickname.javaIsBlank {
            self.discordNickname = initialDiscordNickname
        } else {
            self.discordNickname = ""
        }
        self.initialSnapshot = DraftSnapshot(
            discordNickname: self.discordNickname,
            availableDays: [],
            scheduleAgreed: false,
            textAnswers: [:],
            radioPresetOptions: [:],
            radioOtherSelected: [],
            checkboxPresetOptions: [:],
            checkboxOtherSelected: [],
            otherTexts: [:],
            selectOptions: [:]
        )
        if let sessionStatusPublisher {
            sessionSubscription = sessionStatusPublisher.sink { [weak self] status in
                self?.handleSessionStatusChange(status)
            }
        }
        if startWithSubmissionVerification {
            startSubmissionVerification()
        } else {
            loadForm()
        }
    }

    deinit {
        loadTask?.cancel()
        submitTask?.cancel()
        verificationTask?.cancel()
    }

    var isSessionValid: Bool {
        currentSessionTokenProvider() == expectedSessionToken
    }

    var isApplicationFeatureEnabled: Bool {
        isStudyApplicationEnabledProvider()
    }

    var isFormUsable: Bool {
        isSessionValid && isApplicationFeatureEnabled
    }

    var hasUnsavedChanges: Bool {
        switch currentState {
        case .editing, .submitting, .reloadRequired:
            return currentSnapshot() != initialSnapshot
        case .loading, .loadError, .verifyingSubmission, .verificationFailed, .submitted, .unavailable:
            return false
        }
    }

    var generalAnswersError: String? {
        fieldErrors[.answers]
    }

    func refreshApplicationFlag() {
        guard currentState != .submitted else { return }
        if !isApplicationFeatureEnabled {
            // Keep an already in-flight POST alive so a committed 201 is not discarded.
            guard submitTask == nil else { return }
            expireForDisabledFeature()
        }
    }

    func reloadForm() {
        guard !isSubmitting else { return }
        if case .reloadRequired = currentState {
            retryConflictReload()
            return
        }
        if case .verificationFailed = currentState {
            retrySubmissionVerification()
            return
        }
        loadForm()
    }

    func retrySubmissionVerification() {
        guard !isSubmitting else { return }
        startSubmissionVerification()
    }

    func retryConflictReload() {
        guard !isSubmitting else { return }
        guard validateGuardOrExpire() else { return }
        isSubmitting = true
        loadTask?.cancel()
        let repository = repository
        let studyID = studyID
        loadTask = Task { [weak self] in
            defer {
                if let self {
                    self.loadTask = nil
                    self.isSubmitting = false
                }
            }
            do {
                let reloadedForm = try await repository.fetchApplicationForm(studyID: studyID)
                guard !Task.isCancelled, let self else { return }
                guard self.validateGuardOrExpire() else { return }
                guard reloadedForm.studyID == studyID else {
                    self.stateSubject.send(
                        .reloadRequired(message: "신청 폼이 변경되었지만 최신 질문을 불러오지 못했어요. 다시 불러온 뒤 제출해 주세요.")
                    )
                    return
                }
                self.noticeBanner = "신청 폼이 변경되었어요. 변경된 질문을 확인한 뒤 다시 제출해 주세요."
                self.applyLoadedForm(reloadedForm, preserveAnswers: true)
            } catch is CancellationError {
                guard let self else { return }
                self.handleCancellationIfNeeded(context: .conflictReload)
            } catch {
                guard !Task.isCancelled, let self else { return }
                guard self.validateGuardOrExpire() else { return }
                self.stateSubject.send(
                    .reloadRequired(message: "신청 폼이 변경되었지만 최신 질문을 불러오지 못했어요. 다시 불러온 뒤 제출해 주세요.")
                )
            }
        }
    }

    private func handleSessionStatusChange(_ status: DetailViewModel.SessionStatus) {
        guard currentState != .submitted else { return }
        if !isSessionValid {
            expireForSessionChange()
            return
        }
        switch status {
        case .guest, .unavailable:
            expireForSessionChange()
        case .checking, .connectionFailure, .member:
            break
        }
    }

    private func validateGuardOrExpire() -> Bool {
        if !isSessionValid {
            expireForSessionChange()
            return false
        }
        if !isApplicationFeatureEnabled {
            expireForDisabledFeature()
            return false
        }
        return true
    }

    private func expireForSessionChange() {
        loadTask?.cancel()
        loadTask = nil
        submitTask?.cancel()
        submitTask = nil
        verificationTask?.cancel()
        verificationTask = nil
        isSubmitting = false
        stateSubject.send(
            .unavailable(
                title: "계정 세션이 변경되었어요",
                message: "작성하던 신청 폼이 종료되었어요. 상세 화면에서 다시 열어 주세요."
            )
        )
    }

    private func expireForDisabledFeature() {
        loadTask?.cancel()
        loadTask = nil
        submitTask?.cancel()
        submitTask = nil
        verificationTask?.cancel()
        verificationTask = nil
        isSubmitting = false
        stateSubject.send(
            .unavailable(
                title: "신청 기능이 꺼져 있어요",
                message: "스터디 신청 기능이 비활성화되어 더 이상 진행할 수 없어요."
            )
        )
    }

    private func handleCancellationIfNeeded(context: CancellationContext) {
        isSubmitting = false
        // Record uncertain submission before flag expiration so OFF->ON reopen still verifies via GET first.
        if context == .submit, isSessionValid {
            onSubmissionVerificationStateChange?(true)
        }
        guard validateGuardOrExpire() else { return }
        switch context {
        case .submit:
            onStatusUncertain?()
            startSubmissionVerification()
        case .conflictReload:
            stateSubject.send(
                .reloadRequired(message: "신청 폼이 변경되었지만 최신 질문을 불러오지 못했어요. 다시 불러온 뒤 제출해 주세요.")
            )
        case .initialLoad:
            if case .reloadRequired = currentState {
                return
            }
            stateSubject.send(.loadError(message: "신청 폼을 불러오지 못했어요. 잠시 후 다시 시도해 주세요."))
        }
    }

    private func startSubmissionVerification() {
        guard validateGuardOrExpire() else { return }
        verificationTask?.cancel()
        isSubmitting = false
        submitErrorMessage = nil
        stateSubject.send(
            .verifyingSubmission(message: "이전 요청이 중단되어 접수 여부를 확인하고 있어요.\n확인 전에는 다시 제출할 수 없어요.")
        )
        let repository = repository
        let studyID = studyID
        verificationTask = Task { [weak self] in
            do {
                let status = try await repository.fetchMyApplicationStatus(studyID: studyID)
                guard !Task.isCancelled, let self else { return }
                self.verificationTask = nil
                guard self.validateGuardOrExpire() else { return }
                if status.withdrawn {
                    self.onSubmissionVerificationStateChange?(false)
                    self.onStatusUncertain?()
                    self.stateSubject.send(
                        .unavailable(
                            title: "참여 중단된 스터디예요",
                            message: "참여 중단된 스터디는 다시 신청할 수 없어요."
                        )
                    )
                } else if status.applied {
                    self.onSubmissionVerificationStateChange?(false)
                    self.noticeBanner = nil
                    self.stateSubject.send(.submitted)
                    self.onSubmitted?()
                } else {
                    self.onSubmissionVerificationStateChange?(false)
                    if self.form != nil {
                        self.submitErrorMessage = "이전 요청이 접수되지 않았어요. 내용을 확인한 뒤 다시 제출해 주세요."
                        self.stateSubject.send(.editing)
                    } else {
                        self.loadForm()
                    }
                }
            } catch is CancellationError {
                guard let self else { return }
                self.verificationTask = nil
                guard self.validateGuardOrExpire() else { return }
                self.stateSubject.send(
                    .verificationFailed(message: "중복 신청을 막기 위해 다시 제출하지 말고 접수 상태를 확인해 주세요.")
                )
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.verificationTask = nil
                guard self.validateGuardOrExpire() else { return }
                self.stateSubject.send(
                    .verificationFailed(message: "중복 신청을 막기 위해 다시 제출하지 말고 접수 상태를 확인해 주세요.")
                )
            }
        }
    }

    private func loadForm() {
        guard validateGuardOrExpire() else { return }
        loadTask?.cancel()
        submitErrorMessage = nil
        noticeBanner = nil
        fieldErrors = [:]
        stateSubject.send(.loading)
        let repository = repository
        let studyID = studyID
        loadTask = Task { [weak self] in
            do {
                let loadedForm = try await repository.fetchApplicationForm(studyID: studyID)
                guard !Task.isCancelled, let self else { return }
                self.loadTask = nil
                guard self.validateGuardOrExpire() else { return }
                guard loadedForm.studyID == studyID else {
                    self.stateSubject.send(.loadError(message: "신청 폼 정보를 불러오지 못했어요. 다시 시도해 주세요."))
                    return
                }
                self.applyLoadedForm(loadedForm, preserveAnswers: false)
            } catch is CancellationError {
                guard let self else { return }
                self.loadTask = nil
                self.handleCancellationIfNeeded(context: .initialLoad)
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.loadTask = nil
                guard self.validateGuardOrExpire() else { return }
                self.stateSubject.send(.loadError(message: Self.loadErrorMessage(for: error)))
            }
        }
    }

    private func applyLoadedForm(_ loadedForm: ApplicationForm, preserveAnswers: Bool) {
        if preserveAnswers, let previousForm = form {
            let previousAnswers = buildAnswerMap(for: previousForm)
            let preserved = loadedForm.preservedAnswers(
                from: previousAnswers,
                previousQuestions: previousForm.questions
            )
            rebuildDraftAnswers(from: preserved, for: loadedForm)
        }
        form = loadedForm
        formRenderRevision += 1
        fieldErrors = [:]
        submitErrorMessage = nil
        // `locked` is captain form-edit locking (`PUT /application-form`) and must not block applicant submissions.
        stateSubject.send(.editing)
    }

    // MARK: - Read Accessors

    func textAnswer(for questionID: String) -> String {
        textAnswers[UTF16QuestionKey(questionID)] ?? ""
    }

    func selectedRadioOption(for questionID: String) -> String? {
        radioPresetOptions[UTF16QuestionKey(questionID)]
    }

    func isRadioOtherSelected(for questionID: String) -> Bool {
        radioOtherSelected.contains(UTF16QuestionKey(questionID))
    }

    func selectedCheckboxOptions(for questionID: String) -> [String] {
        checkboxPresetOptions[UTF16QuestionKey(questionID)] ?? []
    }

    func isCheckboxOtherSelected(for questionID: String) -> Bool {
        checkboxOtherSelected.contains(UTF16QuestionKey(questionID))
    }

    func otherText(for questionID: String) -> String {
        otherTexts[UTF16QuestionKey(questionID)] ?? ""
    }

    func selectedSelectOption(for questionID: String) -> String? {
        selectOptions[UTF16QuestionKey(questionID)]
    }

    func errorMessage(for field: ApplicationValidationField) -> String? {
        fieldErrors[UTF16FieldKey(field)]
    }

    func applyRefreshedMember(_ member: Member) {
        guard !didEditDiscordNickname,
              let nick = member.discordNickname,
              !nick.javaIsBlank else {
            return
        }
        discordNickname = nick
        clearFieldError(.discordNickname)
        if currentState == .editing {
            stateSubject.send(.editing)
        }
    }

    // MARK: - Draft Mutators

    func updateDiscordNickname(_ value: String) {
        guard currentState == .editing else { return }
        discordNickname = value
        didEditDiscordNickname = true
        clearFieldError(.discordNickname)
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func toggleDay(_ day: ApplicationDay) {
        guard currentState == .editing else { return }
        if availableDays.contains(day) {
            availableDays.removeAll { $0 == day }
        } else {
            var set = Set(availableDays)
            set.insert(day)
            availableDays = ApplicationDay.allCases.filter { set.contains($0) }
        }
        clearFieldError(.availableDays)
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func updateScheduleAgreed(_ agreed: Bool) {
        guard currentState == .editing else { return }
        scheduleAgreed = agreed
        clearFieldError(.scheduleAgreed)
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func updateTextAnswer(_ value: String, for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        textAnswers[key] = value.isEmpty ? nil : value
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func selectRadioOption(_ option: String, for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        radioPresetOptions[key] = option
        radioOtherSelected.remove(key)
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func selectRadioOther(for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        radioPresetOptions.removeValue(forKey: key)
        radioOtherSelected.insert(key)
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func toggleCheckboxOption(_ option: String, for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        var current = checkboxPresetOptions[key] ?? []
        if let index = current.firstIndex(where: { $0.utf16Equals(option) }) {
            current.remove(at: index)
        } else {
            current.append(option)
        }
        checkboxPresetOptions[key] = current.isEmpty ? nil : current
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func toggleCheckboxOther(for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        if checkboxOtherSelected.contains(key) {
            checkboxOtherSelected.remove(key)
        } else {
            checkboxOtherSelected.insert(key)
        }
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func updateOtherText(_ value: String, for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        otherTexts[key] = value.isEmpty ? nil : value
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    func selectDropdownOption(_ option: String?, for questionID: String) {
        guard currentState == .editing else { return }
        let key = UTF16QuestionKey(questionID)
        selectOptions[key] = option
        clearFieldError(.answer(questionID: questionID))
        submitErrorMessage = nil
        stateSubject.send(.editing)
    }

    // MARK: - Submission

    func submit() {
        guard currentState == .editing, !isSubmitting, let form else { return }
        guard validateGuardOrExpire() else { return }
        let submission = buildSubmission(for: form)
        var issues = submission.validate(against: form)
        issues = prioritizeBlankSelectedOtherIssues(for: form, in: issues)
        if !issues.isEmpty {
            applyValidationIssues(issues, for: form)
            return
        }

        isSubmitting = true
        submitErrorMessage = nil
        fieldErrors = [:]
        stateSubject.send(.submitting)
        let repository = repository
        let studyID = form.studyID
        submitTask = Task { [weak self] in
            do {
                try await repository.submitApplication(studyID: studyID, submission: submission)
                guard !Task.isCancelled, let self else { return }
                self.submitTask = nil
                self.isSubmitting = false
                // Always verify the pinned session token; allow an already-committed 201 to finish even if the flag flipped OFF.
                guard self.isSessionValid else {
                    self.expireForSessionChange()
                    return
                }
                self.noticeBanner = nil
                self.stateSubject.send(.submitted)
                self.onSubmitted?()
            } catch is CancellationError {
                guard let self else { return }
                self.submitTask = nil
                self.handleCancellationIfNeeded(context: .submit)
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.submitTask = nil
                guard self.validateGuardOrExpire() else { return }
                await self.handleSubmitError(error, currentForm: form)
            }
        }
    }

    private func handleSubmitError(_ error: any Error, currentForm: ApplicationForm) async {
        guard let appError = error as? StudyApplicationError else {
            isSubmitting = false
            submitErrorMessage = "네트워크 연결을 확인하고 잠시 후 다시 시도해 주세요."
            stateSubject.send(.editing)
            return
        }

        switch appError {
        case .formChanged:
            await reloadFormAfterConflict()
        case .discordLinkRequired:
            isSubmitting = false
            stateSubject.send(.editing)
            // Always pin the prompt to the session token captured when this form opened.
            let baseGuidance = discordPromptContext?().guidance
                ?? "웹에서 현재 계정으로 로그인한 뒤 Discord를 연결해 주세요.\n연결을 마친 뒤 다시 확인해 주세요."
            discordLinkRequiredSubject.send(
                DiscordPrompt(guidance: baseGuidance, sessionToken: expectedSessionToken)
            )
        case let .invalidInput(field, reason):
            isSubmitting = false
            applyServerInvalidInput(field: field, reason: reason, for: currentForm)
        default:
            isSubmitting = false
            submitErrorMessage = Self.submitErrorMessage(for: appError)
            stateSubject.send(.editing)
        }
    }

    private func reloadFormAfterConflict() async {
        guard validateGuardOrExpire() else { return }
        do {
            let reloadedForm = try await repository.fetchApplicationForm(studyID: studyID)
            guard !Task.isCancelled else {
                handleCancellationIfNeeded(context: .conflictReload)
                return
            }
            guard validateGuardOrExpire() else { return }
            isSubmitting = false
            guard reloadedForm.studyID == studyID else {
                // Never return to editing with the rejected stale form version.
                stateSubject.send(
                    .reloadRequired(message: "신청 폼이 변경되었지만 최신 질문을 불러오지 못했어요. 다시 불러온 뒤 제출해 주세요.")
                )
                return
            }
            noticeBanner = "신청 폼이 변경되었어요. 변경된 질문을 확인한 뒤 다시 제출해 주세요."
            applyLoadedForm(reloadedForm, preserveAnswers: true)
        } catch is CancellationError {
            handleCancellationIfNeeded(context: .conflictReload)
        } catch {
            guard !Task.isCancelled else {
                handleCancellationIfNeeded(context: .conflictReload)
                return
            }
            guard validateGuardOrExpire() else { return }
            isSubmitting = false
            // Never return to editing with the rejected stale form version.
            stateSubject.send(
                .reloadRequired(message: "신청 폼이 변경되었지만 최신 질문을 불러오지 못했어요. 다시 불러온 뒤 제출해 주세요.")
            )
        }
    }

    private func applyValidationIssues(_ issues: [ApplicationValidationIssue], for form: ApplicationForm) {
        var nextErrors: [UTF16FieldKey: String] = [:]
        for issue in issues {
            let key = UTF16FieldKey(issue.field)
            if nextErrors[key] == nil {
                nextErrors[key] = Self.validationMessage(for: issue, in: form)
            }
        }
        fieldErrors = nextErrors
        submitErrorMessage = nil
        stateSubject.send(.editing)
        if let first = firstInvalidFieldInOrder(from: issues, for: form) {
            scrollToFieldSubject.send(first)
        }
    }

    private func applyServerInvalidInput(field rawField: String?, reason rawReason: String?, for form: ApplicationForm) {
        guard let rawField, let field = Self.parseValidationField(rawField) else {
            submitErrorMessage = "입력한 내용을 다시 확인해 주세요."
            stateSubject.send(.editing)
            return
        }
        let reason = rawReason.flatMap(ApplicationValidationReason.init(rawValue:)) ?? .unexpected
        let issue = ApplicationValidationIssue(field: field, reason: reason)
        fieldErrors = [UTF16FieldKey(field): Self.validationMessage(for: issue, in: form)]
        submitErrorMessage = nil
        stateSubject.send(.editing)
        scrollToFieldSubject.send(field)
    }

    private func firstInvalidFieldInOrder(
        from issues: [ApplicationValidationIssue],
        for form: ApplicationForm
    ) -> ApplicationValidationField? {
        let keys = Set(issues.map { UTF16FieldKey($0.field) })
        var ordered: [ApplicationValidationField] = [.discordNickname, .availableDays]
        if form.hasSchedule {
            ordered.append(.scheduleAgreed)
        }
        ordered.append(.answers)
        ordered.append(contentsOf: form.questions.map { .answer(questionID: $0.id) })
        return ordered.first { keys.contains(UTF16FieldKey($0)) } ?? issues.first?.field
    }

    // MARK: - Submission Building & Preservation

    func buildSubmission(for form: ApplicationForm) -> ApplicationSubmission {
        ApplicationSubmission(
            discordNickname: discordNickname,
            availableDays: availableDays,
            scheduleAgreed: form.hasSchedule ? scheduleAgreed : nil,
            answers: buildAnswerMap(for: form),
            questionVersion: form.questionVersion
        )
    }

    private func buildAnswerMap(for form: ApplicationForm) -> ApplicationAnswerMap {
        var map = ApplicationAnswerMap()
        for question in form.questions {
            let key = UTF16QuestionKey(question.id)
            switch question.type {
            case .text, .textarea:
                if let value = textAnswers[key], !value.isEmpty {
                    map[question.id] = .text(value)
                }
            case .radio:
                if radioOtherSelected.contains(key), question.type.supportsOther, question.allowOther {
                    let other = otherTexts[key] ?? ""
                    if !other.isEmpty {
                        map[question.id] = .text(other)
                    }
                } else if let option = radioPresetOptions[key] {
                    map[question.id] = .text(option)
                }
            case .checkbox:
                var values = checkboxPresetOptions[key] ?? []
                if checkboxOtherSelected.contains(key), question.type.supportsOther, question.allowOther {
                    values.append(otherTexts[key] ?? "")
                }
                if !values.isEmpty {
                    map[question.id] = .choices(values)
                }
            case .select:
                if let option = selectOptions[key] {
                    map[question.id] = .text(option)
                }
            }
        }
        return map
    }

    private func prioritizeBlankSelectedOtherIssues(
        for form: ApplicationForm,
        in existing: [ApplicationValidationIssue]
    ) -> [ApplicationValidationIssue] {
        var result = existing
        for question in form.questions where question.type == .radio && question.allowOther {
            let key = UTF16QuestionKey(question.id)
            guard radioOtherSelected.contains(key) else { continue }
            let raw = (otherTexts[key] ?? "").javaTrimmed()
            guard raw.isEmpty else { continue }
            let fieldKey = UTF16FieldKey(.answer(questionID: question.id))
            if let index = result.firstIndex(where: { UTF16FieldKey($0.field) == fieldKey }) {
                if result[index].reason == .empty {
                    result[index] = ApplicationValidationIssue(field: .answer(questionID: question.id), reason: .otherEmpty)
                }
            } else {
                result.append(ApplicationValidationIssue(field: .answer(questionID: question.id), reason: .otherEmpty))
            }
        }
        return result
    }

    private func rebuildDraftAnswers(from preserved: ApplicationAnswerMap, for form: ApplicationForm) {
        var nextText: [UTF16QuestionKey: String] = [:]
        var nextRadioPreset: [UTF16QuestionKey: String] = [:]
        var nextRadioOther: Set<UTF16QuestionKey> = []
        var nextCheckboxPreset: [UTF16QuestionKey: [String]] = [:]
        var nextCheckboxOther: Set<UTF16QuestionKey> = []
        var nextOtherTexts: [UTF16QuestionKey: String] = [:]
        var nextSelect: [UTF16QuestionKey: String] = [:]

        for question in form.questions {
            guard let answer = preserved[question.id] else { continue }
            let key = UTF16QuestionKey(question.id)
            switch (question.type, answer) {
            case let (.text, .text(value)), let (.textarea, .text(value)):
                nextText[key] = value
            case let (.radio, .text(value)):
                if let matchingOption = question.options.first(where: { $0.utf16Equals(value) }) {
                    nextRadioPreset[key] = matchingOption
                } else if question.allowOther {
                    nextRadioOther.insert(key)
                    nextOtherTexts[key] = value
                }
            case let (.checkbox, .choices(values)):
                var presetValues: [String] = []
                for value in values {
                    if let matchingOption = question.options.first(where: { $0.utf16Equals(value) }) {
                        presetValues.append(matchingOption)
                    } else if question.allowOther {
                        nextCheckboxOther.insert(key)
                        nextOtherTexts[key] = value
                    }
                }
                if !presetValues.isEmpty {
                    nextCheckboxPreset[key] = presetValues
                }
            case let (.select, .text(value)):
                if let matchingOption = question.options.first(where: { $0.utf16Equals(value) }) {
                    nextSelect[key] = matchingOption
                }
            default:
                break
            }
        }

        textAnswers = nextText
        radioPresetOptions = nextRadioPreset
        radioOtherSelected = nextRadioOther
        checkboxPresetOptions = nextCheckboxPreset
        checkboxOtherSelected = nextCheckboxOther
        otherTexts = nextOtherTexts
        selectOptions = nextSelect
    }

    private func currentSnapshot() -> DraftSnapshot {
        DraftSnapshot(
            discordNickname: discordNickname,
            availableDays: availableDays,
            scheduleAgreed: scheduleAgreed,
            textAnswers: textAnswers,
            radioPresetOptions: radioPresetOptions,
            radioOtherSelected: radioOtherSelected,
            checkboxPresetOptions: checkboxPresetOptions,
            checkboxOtherSelected: checkboxOtherSelected,
            otherTexts: otherTexts,
            selectOptions: selectOptions
        )
    }

    private func clearFieldError(_ field: ApplicationValidationField) {
        fieldErrors.removeValue(forKey: UTF16FieldKey(field))
    }

    // MARK: - Formatting & Error Messages

    static func parseValidationField(_ rawField: String) -> ApplicationValidationField? {
        switch rawField {
        case "discordNickname": return .discordNickname
        case "availableDays": return .availableDays
        case "scheduleAgreed": return .scheduleAgreed
        case "answers": return .answers
        default:
            // Compare and slice by UTF-16 code units so IDs starting with combining scalars stay intact.
            let units = Array(rawField.utf16)
            guard units.starts(with: answersPrefixUTF16), units.count > answersPrefixUTF16.count else {
                return nil
            }
            let questionID = String(decoding: units.dropFirst(answersPrefixUTF16.count), as: UTF16.self)
            return .answer(questionID: questionID)
        }
    }

    static func validationMessage(
        for issue: ApplicationValidationIssue,
        in form: ApplicationForm
    ) -> String {
        switch issue.field {
        case .discordNickname:
            return switch issue.reason {
            case .empty: "Discord 닉네임을 입력해 주세요."
            case .max: "Discord 닉네임은 100자 이하로 입력해 주세요."
            default: "Discord 닉네임을 다시 확인해 주세요."
            }
        case .availableDays:
            return switch issue.reason {
            case .empty: "참여 가능한 요일을 하나 이상 선택해 주세요."
            default: "참여 가능한 요일을 다시 확인해 주세요."
            }
        case .scheduleAgreed:
            return switch issue.reason {
            case .empty: "정규 일정 참여에 동의해 주세요."
            default: "일정 동의 항목을 다시 확인해 주세요."
            }
        case .answers:
            return "변경된 질문이 있어요. 새로고침 후 다시 확인해 주세요."
        case let .answer(questionID):
            let question = form.questions.first { $0.id.utf16Equals(questionID) }
            return switch issue.reason {
            case .empty: "필수 항목을 입력하거나 선택해 주세요."
            case .max: question?.type == .textarea ? "2,000자 이하로 입력해 주세요." : "200자 이하로 입력해 주세요."
            case .invalidChoice: "선택지를 다시 확인해 주세요."
            case .otherEmpty: "기타 내용을 입력해 주세요."
            case .otherMax: "기타 내용은 100자 이하로 입력해 주세요."
            case .typeMismatch: "답변 형식을 다시 확인해 주세요."
            case .unexpected: "입력 항목을 다시 확인해 주세요."
            case .unknownQuestion: "변경된 질문이에요. 다시 확인해 주세요."
            }
        }
    }

    static func loadErrorMessage(for error: any Error) -> String {
        guard let appError = error as? StudyApplicationError else {
            return "네트워크 연결을 확인하고 잠시 후 다시 시도해 주세요."
        }
        return switch appError {
        case .notFound: "스터디 신청 폼을 찾을 수 없어요."
        case .featureUnavailable: "스터디 신청 기능은 아직 준비 중이에요."
        case .unauthorized: "로그인이 필요해요. 다시 로그인한 뒤 시도해 주세요."
        case .invalidData: "신청 폼 정보를 읽지 못했어요. 다시 시도해 주세요."
        default: "신청 폼을 불러오지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }

    static func submitErrorMessage(for error: StudyApplicationError) -> String {
        switch error {
        case .studyWithdrawn:
            return "참여 중단된 스터디는 다시 신청할 수 없어요."
        case let .conflict(reason):
            return switch reason {
            case .alreadyApplied: "이미 신청한 스터디예요."
            case .alreadyParticipating: "이미 참여 중인 스터디예요."
            case .capacityFull: "정원이 가득 차 신청할 수 없어요."
            case .recruitmentClosed: "모집이 마감되어 신청할 수 없어요."
            case .unknown: "신청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요."
            }
        case .unauthorized:
            return "로그인이 필요해요. 다시 로그인한 뒤 시도해 주세요."
        case .notFound:
            return "스터디를 찾을 수 없어요."
        case .featureUnavailable:
            return "스터디 신청 기능은 아직 준비 중이에요."
        case .invalidData:
            return "신청 정보를 처리하지 못했어요. 다시 시도해 주세요."
        case .formChanged:
            return "신청 폼이 변경되었어요. 변경된 질문을 확인한 뒤 다시 제출해 주세요."
        case .discordLinkRequired:
            return "Discord 계정을 연결한 뒤 신청할 수 있어요."
        case .invalidInput:
            return "입력한 내용을 다시 확인해 주세요."
        case .unavailable:
            return "네트워크 연결을 확인하고 잠시 후 다시 시도해 주세요."
        }
    }
}
