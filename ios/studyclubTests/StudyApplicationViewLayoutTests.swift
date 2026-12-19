import UIKit
import XCTest
@testable import studyclub

@MainActor
final class StudyApplicationViewLayoutTests: XCTestCase {
    func testEditingFormAtAXLWithoutScheduleHidesScheduleCardAndFitsLongPlaceholder() async throws {
        let longPlaceholder = "매우 긴 한국어 안내 문구가 접근성 특대 글씨와 좁은 화면 폭에서도 잘리지 않고 입력 컨테이너 높이에 자연스럽게 반영되는지 검증합니다."
        let form = ApplicationForm(
            studyID: "1",
            title: "접근성 특대 글씨 신청 폼 레이아웃 테스트",
            description: "긴 설명 문구가 자연스럽게 줄바꿈되는지 확인합니다.",
            schedule: "   ",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "goal", label: "목표", type: .text, required: true, placeholder: "예: 완주", showInRoster: true),
                ApplicationQuestion(id: "bio", label: "소개", type: .textarea, required: false, placeholder: longPlaceholder),
                ApplicationQuestion(id: "level", label: "학습 수준", type: .radio, required: true, options: ["입문", "중급"], allowOther: true),
                ApplicationQuestion(id: "topics", label: "관심 주제", type: .checkbox, required: false, options: ["아키텍처", "테스트"], allowOther: true),
                ApplicationQuestion(id: "track", label: "참여 방식", type: .select, required: true, options: ["발제", "실습"], allowOther: true)
            ],
            questionVersion: "v1"
        )
        let repo = LayoutFormRepositoryDouble(form: form)
        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "studyclub_dev")
        await waitUntil { viewModel.currentState == .editing }

        let vc = StudyApplicationViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        let window = makeWindow(width: 375, height: 812)
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        window.rootViewController = UINavigationController(rootViewController: vc)
        vc.loadViewIfNeeded()
        vc.updateTraitsIfNeeded()
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: vc.view)
        let buttons = allSubviews(of: UIButton.self, in: vc.view)

        // Schedule agreement hidden when schedule is blank.
        let scheduleAgreeLabel = try XCTUnwrap(labels.first { $0.text == "정규 스터디 일정에 참여할 수 있어요" })
        XCTAssertTrue(scheduleAgreeLabel.superview?.superview?.isHidden ?? false)

        // Long TEXTAREA placeholder must stay completely inside its container without vertical clipping.
        let placeholderLabel = try XCTUnwrap(labels.first { $0.text == longPlaceholder })
        let textareaContainer = try XCTUnwrap(placeholderLabel.superview)
        XCTAssertLessThanOrEqual(placeholderLabel.frame.maxY, textareaContainer.bounds.height + 0.5)
        XCTAssertLessThanOrEqual(placeholderLabel.frame.maxX, textareaContainer.bounds.width + 0.5)

        // showInRoster privacy caption visible for goal question.
        XCTAssertTrue(labels.contains { $0.text == "스터디 명단에 공개되는 항목이에요" && !$0.isHidden })

        // Select must NOT expose "기타 (직접 입력)" (only radio + checkbox = 2 occurrences).
        let otherRows = labels.filter { $0.text == "기타 (직접 입력)" }
        XCTAssertEqual(otherRows.count, 2)

        // All visible day chips and submit button meet HIG tap targets and expose selection accessibility.
        for day in ["월", "화", "수", "목", "금", "토", "일"] {
            let chip = try XCTUnwrap(buttons.first { $0.configuration?.title == day })
            XCTAssertGreaterThanOrEqual(chip.bounds.height, AppTheme.Layout.compactControlHeight)
            XCTAssertGreaterThanOrEqual(chip.bounds.width, AppTheme.Layout.compactControlHeight)
            XCTAssertEqual(chip.accessibilityLabel, "\(day)요일")
            XCTAssertEqual(chip.accessibilityValue, "선택 안 됨")
            XCTAssertFalse(chip.accessibilityTraits.contains(.selected))
        }
        viewModel.toggleDay(.mon)
        let monChip = try XCTUnwrap(buttons.first { $0.configuration?.title == "월" })
        XCTAssertEqual(monChip.accessibilityValue, "선택됨")
        XCTAssertTrue(monChip.accessibilityTraits.contains(.selected))

        let submitButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "신청 제출" })
        XCTAssertGreaterThanOrEqual(submitButton.bounds.height, AppTheme.Layout.controlHeight)

        // Selecting radio "기타" reveals its text field with >= 48pt height and updates accessibility state.
        viewModel.selectRadioOther(for: "level")
        window.layoutIfNeeded()
        let otherButtons = buttons.filter { $0.accessibilityLabel == "기타 (직접 입력)" }
        XCTAssertEqual(otherButtons.count, 2)
        XCTAssertTrue(otherButtons.contains { $0.accessibilityTraits.contains(.selected) && $0.accessibilityValue == "선택됨" })

        let visibleFields = allSubviews(of: UITextField.self, in: vc.view).filter { !$0.isHidden }
        XCTAssertGreaterThanOrEqual(visibleFields.count, 3) // editable prefilled discord + goal + radio other
        XCTAssertTrue(visibleFields.contains { $0.text == "studyclub_dev" && $0.isEnabled })
        for field in visibleFields {
            XCTAssertGreaterThanOrEqual(field.bounds.height, AppTheme.Layout.controlHeight)
        }

        window.isHidden = true
        window.rootViewController = nil
    }

    func testLoadingStateTransitionsWithoutIconConstraintConflictsAndLegacyLockedIsEditable() async throws {
        let form = ApplicationForm(
            studyID: "1",
            title: "레거시 잠금 폼",
            category: "SOFTWARE",
            summary: "요약",
            locked: true,
            lockReason: "captain-edit-lock"
        )
        let repo = LayoutFormRepositoryDouble(form: form, suspendFetch: true)
        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        let vc = StudyApplicationViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        let window = makeWindow(width: 390, height: 844)
        window.rootViewController = UINavigationController(rootViewController: vc)
        vc.loadViewIfNeeded()
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        XCTAssertEqual(viewModel.currentState, .loading)
        await repo.waitUntilFetchStarted()
        await repo.resumeFetch(with: .success(form))
        await waitUntil { viewModel.currentState == .editing }
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        // Legacy `locked: true` must still expose editable form & submit button.
        let submitButton = try XCTUnwrap(allSubviews(of: UIButton.self, in: vc.view).first { $0.configuration?.title == "신청 제출" })
        XCTAssertFalse(submitButton.isHidden)

        window.isHidden = true
        window.rootViewController = nil
    }

    func testSubmissionVerificationAndFailureStatesRenderWithoutConstraintConflicts() async throws {
        let form = ApplicationForm(
            studyID: "1",
            title: "접수 확인 테스트",
            category: "SOFTWARE",
            summary: "요약"
        )
        let repo = LayoutFormRepositoryDouble(form: form, suspendSubmit: true, suspendStatus: true)
        let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
        await waitUntil { viewModel.currentState == .editing }
        viewModel.toggleDay(.mon)

        let vc = StudyApplicationViewController(viewModel: viewModel, isDesignSystemEnabled: true)
        let window = makeWindow(width: 390, height: 844)
        window.rootViewController = UINavigationController(rootViewController: vc)
        vc.loadViewIfNeeded()
        window.layoutIfNeeded()

        viewModel.submit()
        await repo.waitUntilSubmitStarted()
        await repo.resumeSubmit(with: .failure(CancellationError()))
        await repo.waitUntilStatusStarted(count: 1)
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        XCTAssertTrue(allSubviews(of: UILabel.self, in: vc.view).contains { $0.text == "접수 여부를 확인하고 있어요" && !$0.isHidden })

        await repo.resumeStatus(at: 0, with: .failure(StudyApplicationError.unavailable))
        await waitUntil { if case .verificationFailed = viewModel.currentState { true } else { false } }
        window.layoutIfNeeded()
        vc.view.layoutIfNeeded()

        let retryButton = try XCTUnwrap(
            allSubviews(of: UIButton.self, in: vc.view).first { $0.configuration?.title == "접수 상태 다시 확인" && !$0.isHidden }
        )
        XCTAssertGreaterThanOrEqual(retryButton.bounds.height, AppTheme.Layout.controlHeight)

        window.isHidden = true
        window.rootViewController = nil
    }

    func testSubmittingButtonMaintainsOpaqueAlphaAndWCAGAAContrastInAllModes() async throws {
        let form = ApplicationForm(
            studyID: "1",
            title: "제출 중 대비 검증",
            category: "SOFTWARE",
            summary: "요약",
            questions: [ApplicationQuestion(id: "q", label: "질문", type: .text, required: true)]
        )
        let modes: [(isDS: Bool, style: UIUserInterfaceStyle)] = [
            (true, .light),
            (false, .light),
            (false, .dark)
        ]

        for mode in modes {
            let repo = LayoutFormRepositoryDouble(form: form, suspendSubmit: true)
            let viewModel = StudyApplicationViewModel(studyID: "1", repository: repo, initialDiscordNickname: "길동")
            await waitUntil { viewModel.currentState == .editing }
            viewModel.toggleDay(.mon)
            viewModel.updateTextAnswer("답변", for: "q")

            let vc = StudyApplicationViewController(viewModel: viewModel, isDesignSystemEnabled: mode.isDS)
            let window = makeWindow(width: 390, height: 844)
            window.overrideUserInterfaceStyle = mode.style
            window.rootViewController = UINavigationController(rootViewController: vc)
            vc.loadViewIfNeeded()
            window.layoutIfNeeded()

            viewModel.submit()
            await waitUntil { viewModel.currentState == .submitting }
            window.layoutIfNeeded()
            vc.view.layoutIfNeeded()

            let submitButton = try XCTUnwrap(
                allSubviews(of: UIButton.self, in: vc.view).first { $0.configuration?.title == "제출 중…" }
            )
            XCTAssertEqual(submitButton.alpha, 1.0, accuracy: 0.001)
            XCTAssertFalse(submitButton.isEnabled)

            let traits = UITraitCollection(userInterfaceStyle: mode.style)
            let config = try XCTUnwrap(submitButton.configuration)
            let fg = try XCTUnwrap(config.baseForegroundColor?.resolvedColor(with: traits))
            let bg = try XCTUnwrap(config.background.backgroundColor?.resolvedColor(with: traits))
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(fg, over: bg),
                4.5,
                "submitting button ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )

            await repo.waitUntilSubmitStarted()
            await repo.resumeSubmit(with: .success(()))
            await waitUntil { viewModel.currentState == .submitted }
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    func testColorsMeetWCAGAAInONAndOFFLightAndDark() throws {
        let modes: [(isDS: Bool, style: UIUserInterfaceStyle)] = [
            (true, .light),
            (false, .light),
            (false, .dark)
        ]
        for mode in modes {
            let traits = UITraitCollection(userInterfaceStyle: mode.style)
            let palette = AppTheme.Palette.scheme(isDesignSystemEnabled: mode.isDS)
            let surface = palette.surface.resolvedColor(with: traits)
            let canvas = palette.canvas.resolvedColor(with: traits)
            let subtle = palette.subtleSurface.resolvedColor(with: traits)
            let primaryBtn = AccountPresentationColors.primaryButton(isDesignSystemEnabled: mode.isDS)
            let secondary = AccountPresentationColors.secondaryText(isDesignSystemEnabled: mode.isDS).resolvedColor(with: traits)
            let error = AccountPresentationColors.errorText(isDesignSystemEnabled: mode.isDS).resolvedColor(with: traits)
            let warningFg: UIColor = mode.isDS
                ? palette.warning.foreground
                : (mode.style == .dark
                    ? UIColor(red: 1.0, green: 0.82, blue: 0.48, alpha: 1)
                    : UIColor(red: 0.48, green: 0.30, blue: 0.0, alpha: 1))
            let disabledBg: UIColor = mode.isDS
                ? palette.disabledSurface
                : (mode.style == .dark ? UIColor(white: 0.22, alpha: 1) : UIColor(white: 0.92, alpha: 1))

            XCTAssertGreaterThanOrEqual(
                try contrastRatio(primaryBtn.foreground.resolvedColor(with: traits), over: primaryBtn.background.resolvedColor(with: traits)),
                4.5,
                "primary button ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(secondary, over: surface),
                4.5,
                "secondary on surface ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(secondary, over: disabledBg),
                4.5,
                "disabled CTA ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(error, over: surface),
                4.5,
                "error on surface ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            let dangerBg = try composite(palette.danger.background.resolvedColor(with: traits), over: canvas)
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(error, over: dangerBg),
                4.5,
                "error banner ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            let warningBg = try composite(palette.warning.background.resolvedColor(with: traits), over: canvas)
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(warningFg, over: warningBg),
                4.5,
                "warning banner ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            let subtleResolved = try composite(subtle, over: surface)
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(palette.primaryText.resolvedColor(with: traits), over: subtleResolved),
                4.5,
                "primary on subtle ds=\(mode.isDS) style=\(mode.style.rawValue)"
            )
            if mode.isDS {
                XCTAssertGreaterThanOrEqual(
                    try contrastRatio(palette.accentDark, over: palette.accentTint),
                    4.5,
                    "selected day chip ON"
                )
            }
        }
    }

    private func makeWindow(width: CGFloat, height: CGFloat) -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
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

    private func contrastRatio(_ foreground: UIColor, over background: UIColor) throws -> CGFloat {
        let composited = try composite(foreground, over: background)
        let l1 = try relativeLuminance(composited)
        let l2 = try relativeLuminance(background)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private func composite(_ foreground: UIColor, over background: UIColor) throws -> UIColor {
        let fg = try srgbComponents(foreground)
        let bg = try srgbComponents(background)
        let outA = fg.a + bg.a * (1 - fg.a)
        guard outA > 0 else { return .clear }
        let r = (fg.r * fg.a + bg.r * bg.a * (1 - fg.a)) / outA
        let g = (fg.g * fg.a + bg.g * bg.a * (1 - fg.a)) / outA
        let b = (fg.b * fg.a + bg.b * bg.a * (1 - fg.a)) / outA
        return UIColor(red: r, green: g, blue: b, alpha: outA)
    }

    private func relativeLuminance(_ color: UIColor) throws -> CGFloat {
        let c = try srgbComponents(color)
        func linearize(_ channel: CGFloat) -> CGFloat {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(c.r) + 0.7152 * linearize(c.g) + 0.0722 * linearize(c.b)
    }

    private func srgbComponents(_ color: UIColor) throws -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        if let srgb = CGColorSpace(name: CGColorSpace.sRGB),
           let converted = color.cgColor.converted(to: srgb, intent: .defaultIntent, options: nil),
           let components = converted.components,
           components.count >= 4 {
            return (components[0], components[1], components[2], components[3])
        }
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            throw NSError(domain: "StudyApplicationViewLayoutTests", code: 1)
        }
        return (r, g, b, a)
    }
}

private actor LayoutFormRepositoryDouble: RepositoryProtocol {
    let form: ApplicationForm
    let suspendFetch: Bool
    let suspendSubmit: Bool
    let suspendStatus: Bool
    private var fetchContinuation: CheckedContinuation<ApplicationForm, any Error>?
    private var submitContinuation: CheckedContinuation<Void, any Error>?
    private var statusContinuations: [CheckedContinuation<MyApplicationStatus, any Error>] = []
    private var fetchStarted = false
    private var submitStarted = false
    private var statusCount = 0
    private var fetchWaiters: [CheckedContinuation<Void, Never>] = []
    private var submitWaiters: [CheckedContinuation<Void, Never>] = []
    private var statusWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    init(form: ApplicationForm, suspendFetch: Bool = false, suspendSubmit: Bool = false, suspendStatus: Bool = false) {
        self.form = form
        self.suspendFetch = suspendFetch
        self.suspendSubmit = suspendSubmit
        self.suspendStatus = suspendStatus
    }

    func waitUntilFetchStarted() async {
        if fetchStarted { return }
        await withCheckedContinuation { fetchWaiters.append($0) }
    }

    func waitUntilSubmitStarted() async {
        if submitStarted { return }
        await withCheckedContinuation { submitWaiters.append($0) }
    }

    func waitUntilStatusStarted(count: Int) async {
        if statusCount >= count { return }
        await withCheckedContinuation { statusWaiters.append((count, $0)) }
    }

    func resumeFetch(with result: Result<ApplicationForm, any Error>) {
        fetchContinuation?.resume(with: result)
        fetchContinuation = nil
    }

    func resumeSubmit(with result: Result<Void, any Error>) {
        submitContinuation?.resume(with: result)
        submitContinuation = nil
    }

    func resumeStatus(at index: Int, with result: Result<MyApplicationStatus, any Error>) {
        statusContinuations[index].resume(with: result)
    }

    func fetchStudies(offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage { StudyPage(studies: [], totalCount: 0, offset: offset) }
    func fetchStudy(id: Study.ID) async throws -> StudyDetail { throw RepositoryError.notFound }
    func fetchMyStudies() async throws -> [MyStudy] { [] }

    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        statusCount += 1
        let remaining = statusWaiters.filter { $0.0 > statusCount }
        statusWaiters.filter { $0.0 <= statusCount }.forEach { $0.1.resume() }
        statusWaiters = remaining
        if suspendStatus {
            return try await withCheckedThrowingContinuation { statusContinuations.append($0) }
        }
        return MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false)
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        fetchStarted = true
        let waiters = fetchWaiters
        fetchWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if suspendFetch {
            return try await withCheckedThrowingContinuation { fetchContinuation = $0 }
        }
        return form
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        submitStarted = true
        let waiters = submitWaiters
        submitWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if suspendSubmit {
            try await withCheckedThrowingContinuation { submitContinuation = $0 }
        }
    }
}
