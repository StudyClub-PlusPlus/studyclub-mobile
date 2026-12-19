import UIKit
import XCTest
@testable import studyclub

@MainActor
final class AuthAndMyPageDensityTests: XCTestCase {
    func testLoginViewControllerTypographyMarginsAndDynamicTypeScaling() throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let viewModel = LoginViewModel(state: .idle)
        let controller = LoginViewController(
            viewModel: viewModel,
            onGoogleSignIn: { _ in },
            onCancelSignIn: {},
            onRetryCleanup: {},
            onClose: {}
        )
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: controller.view)
        let heading = try XCTUnwrap(labels.first { $0.text == "스터디클럽에 로그인" })
        let introduction = try XCTUnwrap(labels.first { $0.text == viewModel.introduction })
        let buttons = allSubviews(of: UIButton.self, in: controller.view)
        let googleButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "Google로 계속하기" })
        let appleButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "Apple로 계속하기" })
        let cancelButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "로그인 취소" })
        let cleanupRetryButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "정리 다시 시도" })
        let providerGroup = try XCTUnwrap(googleButton.superview as? UIStackView)
        let contentStack = try XCTUnwrap(providerGroup.superview as? UIStackView)

        XCTAssertTrue(heading.adjustsFontForContentSizeCategory)
        XCTAssertTrue(introduction.adjustsFontForContentSizeCategory)
        XCTAssertEqual(
            heading.font.pointSize,
            AppTheme.Typography.font(.pageHeading, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            introduction.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(contentStack.spacing, AppTheme.Layout.sectionGap, accuracy: 0.1)
        XCTAssertEqual(contentStack.frame.minX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(width - contentStack.frame.maxX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(providerGroup.layer.cornerCurve, .continuous)
        XCTAssertEqual(providerGroup.layer.cornerRadius, AppTheme.Radius.card, accuracy: 0.1)
        XCTAssertEqual(providerGroup.directionalLayoutMargins.top, AppTheme.Spacing.medium, accuracy: 0.1)
        XCTAssertEqual(providerGroup.directionalLayoutMargins.leading, AppTheme.Layout.cardPadding, accuracy: 0.1)

        XCTAssertGreaterThanOrEqual(googleButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(appleButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertEqual(googleButton.configuration?.background.cornerRadius ?? 0, AppTheme.Radius.control, accuracy: 0.1)
        XCTAssertEqual(appleButton.configuration?.background.cornerRadius ?? 0, AppTheme.Radius.control, accuracy: 0.1)
        XCTAssertTrue(cancelButton.isHidden)
        XCTAssertTrue(cleanupRetryButton.isHidden)
        XCTAssertEqual(cancelButton.bounds.height, 0, accuracy: 0.5)
        XCTAssertEqual(cleanupRetryButton.bounds.height, 0, accuracy: 0.5)

        let standardButtonFont = try XCTUnwrap(googleButton.titleLabel?.font)
        XCTAssertEqual(
            standardButtonFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: googleButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        // Transition .idle -> .signingIn -> .cleanupFailed -> .idle and confirm inline buttons expand/collapse cleanly.
        viewModel.update(state: .signingIn)
        window.layoutIfNeeded()
        XCTAssertFalse(cancelButton.isHidden)
        XCTAssertTrue(cleanupRetryButton.isHidden)
        XCTAssertGreaterThanOrEqual(cancelButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertEqual(cleanupRetryButton.bounds.height, 0, accuracy: 0.5)

        let statusLabel = try XCTUnwrap(labels.first { $0.text == viewModel.statusMessage })
        XCTAssertTrue(statusLabel.adjustsFontForContentSizeCategory)
        XCTAssertEqual(
            statusLabel.font.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        let standardCancelFont = try XCTUnwrap(cancelButton.titleLabel?.font)
        XCTAssertEqual(
            standardCancelFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: cancelButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        // Verify live Dynamic Type scaling on both primary and inline buttons without manual setNeedsUpdateConfiguration().
        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlGoogleFont = try XCTUnwrap(googleButton.titleLabel?.font)
        let axlCancelFont = try XCTUnwrap(cancelButton.titleLabel?.font)
        XCTAssertGreaterThan(axlGoogleFont.pointSize, standardButtonFont.pointSize)
        XCTAssertGreaterThan(axlCancelFont.pointSize, standardCancelFont.pointSize)
        XCTAssertEqual(
            axlGoogleFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: googleButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlCancelFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: cancelButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertGreaterThanOrEqual(googleButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(cancelButton.bounds.height, AppTheme.Layout.compactControlHeight)

        viewModel.update(state: .cleanupFailed)
        window.layoutIfNeeded()
        XCTAssertTrue(cancelButton.isHidden)
        XCTAssertFalse(cleanupRetryButton.isHidden)
        XCTAssertEqual(cancelButton.bounds.height, 0, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(cleanupRetryButton.bounds.height, AppTheme.Layout.compactControlHeight)
    }

    func testOnboardingViewControllerTypographyMarginsControlsAndDynamicTypeScaling() throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let viewModel = OnboardingViewModel(
            deviceTimeZone: "Asia/Seoul",
            allowsConsentAndSubmit: true,
            timeZoneCatalog: .default
        )
        let controller = OnboardingViewController(viewModel: viewModel)
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: controller.view)
        let heading = try XCTUnwrap(labels.first { $0.text == "스터디클럽에서 사용할 정보를 알려주세요" })
        let introduction = try XCTUnwrap(labels.first { $0.text == viewModel.introduction })
        let nicknameTitle = try XCTUnwrap(labels.first { $0.text == "닉네임" })
        let nicknameHelp = try XCTUnwrap(labels.first { $0.text == "스터디클럽에서 사용할 이름이에요." })
        let requiredTitle = try XCTUnwrap(labels.first { $0.text == "필수 동의" })
        let textField = try XCTUnwrap(allSubviews(of: UITextField.self, in: controller.view).first)
        let buttons = allSubviews(of: UIButton.self, in: controller.view)
        let timeZoneButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "Asia/Seoul" })
        let documentButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "이용약관 보기" })
        let submitButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "가입 완료" })
        let contentStack = try XCTUnwrap(submitButton.superview as? UIStackView)

        XCTAssertTrue(heading.adjustsFontForContentSizeCategory)
        XCTAssertTrue(introduction.adjustsFontForContentSizeCategory)
        XCTAssertTrue(nicknameTitle.adjustsFontForContentSizeCategory)
        XCTAssertTrue(nicknameHelp.adjustsFontForContentSizeCategory)
        XCTAssertTrue(requiredTitle.adjustsFontForContentSizeCategory)
        XCTAssertTrue(textField.adjustsFontForContentSizeCategory)

        XCTAssertEqual(
            heading.font.pointSize,
            AppTheme.Typography.font(.pageHeading, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            introduction.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            nicknameTitle.font.pointSize,
            AppTheme.Typography.font(.sectionTitle, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            nicknameHelp.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            requiredTitle.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            textField.font?.pointSize ?? 0,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )

        XCTAssertEqual(contentStack.spacing, AppTheme.Layout.sectionGap, accuracy: 0.1)
        XCTAssertEqual(contentStack.frame.minX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(width - contentStack.frame.maxX, AppTheme.Layout.screenHorizontal, accuracy: 1)

        XCTAssertGreaterThanOrEqual(textField.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(timeZoneButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(submitButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(documentButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertEqual(submitButton.configuration?.cornerStyle, .fixed)
        XCTAssertEqual(submitButton.configuration?.background.cornerRadius ?? 0, AppTheme.Radius.control, accuracy: 0.1)

        let standardSubmitFont = try XCTUnwrap(submitButton.titleLabel?.font)
        let standardDocumentFont = try XCTUnwrap(documentButton.titleLabel?.font)
        let standardTextFieldFont = try XCTUnwrap(textField.font)
        XCTAssertEqual(
            standardSubmitFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: submitButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            standardDocumentFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: documentButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlSubmitFont = try XCTUnwrap(submitButton.titleLabel?.font)
        let axlDocumentFont = try XCTUnwrap(documentButton.titleLabel?.font)
        let axlTimeZoneFont = try XCTUnwrap(timeZoneButton.titleLabel?.font)
        let axlTextFieldFont = try XCTUnwrap(textField.font)
        XCTAssertGreaterThan(axlSubmitFont.pointSize, standardSubmitFont.pointSize)
        XCTAssertGreaterThan(axlDocumentFont.pointSize, standardDocumentFont.pointSize)
        XCTAssertGreaterThan(axlTextFieldFont.pointSize, standardTextFieldFont.pointSize)
        XCTAssertEqual(
            axlSubmitFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: submitButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlTimeZoneFont.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: timeZoneButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertGreaterThanOrEqual(textField.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(timeZoneButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(submitButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(documentButton.bounds.height, AppTheme.Layout.compactControlHeight)
    }

    func testTimeZoneViewControllerUsesBodyAndHelperRolesAndScalesWithDynamicType() throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let controller = TimeZoneViewController(
            zones: ["Asia/Seoul", "America/Los_Angeles"],
            selected: "Asia/Seoul",
            onSelect: { _ in }
        )
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let cell = try XCTUnwrap(controller.tableView.cellForRow(at: IndexPath(row: 0, section: 0)))
        let largeConfig = try XCTUnwrap(cell.contentConfiguration as? UIListContentConfiguration)
        XCTAssertEqual(
            largeConfig.textProperties.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: cell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            largeConfig.secondaryTextProperties.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: cell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(cell.accessoryType, .checkmark)

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlCell = try XCTUnwrap(controller.tableView.cellForRow(at: IndexPath(row: 0, section: 0)))
        let axlConfig = try XCTUnwrap(axlCell.contentConfiguration as? UIListContentConfiguration)
        XCTAssertGreaterThan(axlConfig.textProperties.font.pointSize, largeConfig.textProperties.font.pointSize)
        XCTAssertGreaterThan(
            axlConfig.secondaryTextProperties.font.pointSize,
            largeConfig.secondaryTextProperties.font.pointSize
        )
        XCTAssertEqual(
            axlConfig.textProperties.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlConfig.secondaryTextProperties.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
    }

    func testMyPageViewControllerCompactCardDensityBorderAndHiddenButtonTransitions() async throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let repository = DensityAuthRepositoryStub(restoreResult: .success(nil))
        let viewModel = SettingAccountViewModel(repository: repository, isFeatureEnabled: true)
        await waitUntil(viewModel.state == .guest)

        let controller = MyPageViewController(viewModel: viewModel)
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: controller.view)
        let heading = try XCTUnwrap(labels.first { $0.text == "로그인이 필요해요" })
        let body = try XCTUnwrap(labels.first { $0.text == "로그인하고 내 계정 정보를 확인하세요." })
        let avatar = try XCTUnwrap(allSubviews(of: UIImageView.self, in: controller.view).first)
        let actionButton = try XCTUnwrap(allSubviews(of: UIButton.self, in: controller.view).first)
        let cardStack = try XCTUnwrap(actionButton.superview as? UIStackView)
        let scrollView = try XCTUnwrap(cardStack.superview as? UIScrollView)

        XCTAssertTrue(heading.adjustsFontForContentSizeCategory)
        XCTAssertTrue(body.adjustsFontForContentSizeCategory)
        XCTAssertEqual(
            heading.font.pointSize,
            AppTheme.Typography.font(.pageHeading, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            body.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )

        XCTAssertEqual(avatar.alignmentRect(forFrame: avatar.frame).height, 56, accuracy: 0.5)
        XCTAssertEqual(cardStack.spacing, AppTheme.Spacing.regular, accuracy: 0.1)
        XCTAssertEqual(cardStack.directionalLayoutMargins.top, AppTheme.Spacing.large, accuracy: 0.1)
        XCTAssertEqual(cardStack.directionalLayoutMargins.leading, AppTheme.Spacing.large, accuracy: 0.1)
        XCTAssertEqual(cardStack.frame.minX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(width - cardStack.frame.maxX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(cardStack.frame.minY - scrollView.contentLayoutGuide.layoutFrame.minY, AppTheme.Spacing.regular, accuracy: 1)

        let expectedBorderWidth = 1 / max(controller.traitCollection.displayScale, 1)
        XCTAssertEqual(cardStack.layer.borderWidth, expectedBorderWidth, accuracy: 0.05)
        XCTAssertEqual(cardStack.layer.cornerRadius, AppTheme.Radius.card, accuracy: 0.1)
        XCTAssertEqual(cardStack.layer.cornerCurve, .continuous)

        let standardButtonFont = try XCTUnwrap(actionButton.titleLabel?.font)
        XCTAssertFalse(actionButton.isHidden)
        XCTAssertGreaterThanOrEqual(actionButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertEqual(
            standardButtonFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: actionButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlButtonFont = try XCTUnwrap(actionButton.titleLabel?.font)
        XCTAssertGreaterThan(axlButtonFont.pointSize, standardButtonFont.pointSize)
        XCTAssertEqual(
            axlButtonFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: actionButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertGreaterThanOrEqual(actionButton.bounds.height, AppTheme.Layout.controlHeight)

        // Transition to .hidden -> actionButton hides cleanly at 0pt without minHeight conflict.
        viewModel.updateFeatureVisibility(isEnabled: false)
        await waitUntil(viewModel.state == .hidden)
        window.layoutIfNeeded()
        XCTAssertTrue(actionButton.isHidden)
        XCTAssertEqual(actionButton.bounds.height, 0, accuracy: 0.5)
    }

    func testSettingViewControllerTypographyAndDesignFlagOffReadabilityInLightAndDarkTraits() async throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let repository = DensityAuthRepositoryStub(restoreResult: .success(nil))
        let viewModel = SettingAccountViewModel(repository: repository, isFeatureEnabled: true)
        await waitUntil(viewModel.state == .guest)

        let controller = SettingViewController(viewModel: viewModel)
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let collectionView = try XCTUnwrap(allSubviews(of: UICollectionView.self, in: controller.view).first)
        let headerCell = try XCTUnwrap(
            collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? UICollectionViewListCell
        )
        let loginCell = try XCTUnwrap(
            collectionView.cellForItem(at: IndexPath(item: 1, section: 0)) as? UICollectionViewListCell
        )
        let headerConfig = try XCTUnwrap(headerCell.contentConfiguration as? UIListContentConfiguration)
        let loginConfig = try XCTUnwrap(loginCell.contentConfiguration as? UIListContentConfiguration)

        XCTAssertEqual(
            headerConfig.textProperties.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: headerCell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            loginConfig.textProperties.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: loginCell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            loginConfig.secondaryTextProperties.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: loginCell.traitCollection).pointSize,
            accuracy: 0.1
        )

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlLoginCell = try XCTUnwrap(
            collectionView.cellForItem(at: IndexPath(item: 1, section: 0)) as? UICollectionViewListCell
        )
        let axlLoginConfig = try XCTUnwrap(axlLoginCell.contentConfiguration as? UIListContentConfiguration)
        XCTAssertGreaterThan(axlLoginConfig.textProperties.font.pointSize, loginConfig.textProperties.font.pointSize)
        XCTAssertGreaterThan(
            axlLoginConfig.secondaryTextProperties.font.pointSize,
            loginConfig.secondaryTextProperties.font.pointSize
        )
        XCTAssertEqual(
            axlLoginConfig.textProperties.font.pointSize,
            AppTheme.Typography.font(.body, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlLoginConfig.secondaryTextProperties.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: controller.traitCollection).pointSize,
            accuracy: 0.1
        )

        // Verify study.design-system OFF and ON rendered combinations maintain >= 4.5:1 WCAG AA contrast
        // after real sRGB alpha compositing over their resolved opaque backgrounds.
        let offScheme = AppTheme.Palette.scheme(isDesignSystemEnabled: false)
        XCTAssertEqual(offScheme.error, .systemRed)
        XCTAssertEqual(offScheme.primaryText, .label)
        XCTAssertEqual(offScheme.secondaryText, .secondaryLabel)

        let offSecondary = AccountPresentationColors.secondaryText(isDesignSystemEnabled: false)
        let offError = AccountPresentationColors.errorText(isDesignSystemEnabled: false)
        let offPrimaryButton = AccountPresentationColors.primaryButton(isDesignSystemEnabled: false)
        let offDestructive = AccountPresentationColors.destructiveButton(isDesignSystemEnabled: false)

        for style in [UIUserInterfaceStyle.light, UIUserInterfaceStyle.dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let surface = offScheme.surface.resolvedColor(with: traits)
            let canvas = offScheme.canvas.resolvedColor(with: traits)
            let primary = offScheme.primaryText.resolvedColor(with: traits)
            let secondary = offSecondary.resolvedColor(with: traits)
            let error = offError.resolvedColor(with: traits)
            let accent = offScheme.accent.resolvedColor(with: traits)

            let destructiveSurface = try composite(offDestructive.background.resolvedColor(with: traits), over: surface)
            let destructiveContrast = try contrastRatio(
                offDestructive.foreground.resolvedColor(with: traits),
                over: destructiveSurface
            )
            let primaryButtonSurface = try composite(
                offPrimaryButton.background.resolvedColor(with: traits),
                over: surface
            )
            let primaryButtonContrast = try contrastRatio(
                offPrimaryButton.foreground.resolvedColor(with: traits),
                over: primaryButtonSurface
            )

            let primaryOnSurface = try contrastRatio(primary, over: surface)
            let primaryOnCanvas = try contrastRatio(primary, over: canvas)
            let secondaryOnSurface = try contrastRatio(secondary, over: surface)
            let secondaryOnCanvas = try contrastRatio(secondary, over: canvas)
            let errorOnSurface = try contrastRatio(error, over: surface)
            let errorOnCanvas = try contrastRatio(error, over: canvas)
            let accentOnSurface = try contrastRatio(accent, over: surface)

            XCTAssertGreaterThanOrEqual(primaryOnSurface, 4.5)
            XCTAssertGreaterThanOrEqual(primaryOnCanvas, 4.5)
            XCTAssertGreaterThanOrEqual(secondaryOnSurface, 4.5)
            XCTAssertGreaterThanOrEqual(secondaryOnCanvas, 4.5)
            XCTAssertGreaterThanOrEqual(errorOnSurface, 4.5)
            XCTAssertGreaterThanOrEqual(errorOnCanvas, 4.5)
            XCTAssertGreaterThanOrEqual(destructiveContrast, 4.5)
            XCTAssertGreaterThanOrEqual(primaryButtonContrast, 4.5)
            XCTAssertGreaterThanOrEqual(accentOnSurface, 4.5)
        }

        // Verify ON mode actual rendered controls (MyPage destructive button, Login error label, ON tokens >= 4.5:1).
        let memberRepo = DensityAuthRepositoryStub(restoreResult: .success(Member(nickname: "수연")))
        let memberVM = SettingAccountViewModel(repository: memberRepo, isFeatureEnabled: true)
        await waitUntil(memberVM.state == .member(nickname: "수연"))
        let myPage = MyPageViewController(viewModel: memberVM)
        let myPageWindow = makeHostWindow(width: 375, height: 812)
        myPageWindow.rootViewController = myPage
        myPage.loadViewIfNeeded()
        myPageWindow.layoutIfNeeded()

        let myPageButton = try XCTUnwrap(allSubviews(of: UIButton.self, in: myPage.view).first)
        let myPageConfig = try XCTUnwrap(myPageButton.configuration)
        let myPageButtonBg = try XCTUnwrap(myPageConfig.baseBackgroundColor)
        let myPageButtonFg = try XCTUnwrap(myPageConfig.baseForegroundColor)
        let onScheme = AppTheme.Palette.scheme(isDesignSystemEnabled: true)
        let onLight = UITraitCollection(userInterfaceStyle: .light)
        let onSurface = onScheme.surface.resolvedColor(with: onLight)
        let onCanvas = onScheme.canvas.resolvedColor(with: onLight)

        XCTAssertGreaterThanOrEqual(
            try contrastRatio(
                myPageButtonFg.resolvedColor(with: onLight),
                over: try composite(myPageButtonBg.resolvedColor(with: onLight), over: onSurface)
            ),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(AccountPresentationColors.errorText(isDesignSystemEnabled: true), over: onSurface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(AccountPresentationColors.errorText(isDesignSystemEnabled: true), over: onCanvas),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(onScheme.primaryText, over: onSurface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(AccountPresentationColors.secondaryText(isDesignSystemEnabled: true), over: onSurface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(onScheme.onAccent, over: onScheme.accent),
            4.5
        )

        // Verify LoginViewController actual error label in .failure state satisfies >= 4.5:1 over its card surface.
        let loginVM = LoginViewModel(state: .failure)
        let loginVC = LoginViewController(
            viewModel: loginVM,
            onGoogleSignIn: { _ in },
            onCancelSignIn: {},
            onRetryCleanup: {},
            onClose: {}
        )
        let loginWindow = makeHostWindow(width: 375, height: 812)
        loginWindow.rootViewController = loginVC
        loginVC.loadViewIfNeeded()
        loginWindow.layoutIfNeeded()
        let loginStatusLabel = try XCTUnwrap(
            allSubviews(of: UILabel.self, in: loginVC.view).first { $0.text == loginVM.statusMessage }
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(
                loginStatusLabel.textColor.resolvedColor(with: onLight),
                over: onSurface
            ),
            4.5
        )
    }

    func testMyPageViewControllerDiscordCardFlagOffAndOnStatesLayoutAndDynamicType() async throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)

        // Flag OFF: Discord card is hidden and buttons collapse cleanly to 0 height.
        let offRepo = DensityAuthRepositoryStub(
            restoreResult: .success(Member(nickname: "수연", discordLinked: true, discordHandle: "su_discord"))
        )
        let offVM = SettingAccountViewModel(repository: offRepo, isFeatureEnabled: true, isDiscordLinkEnabled: false)
        await waitUntil(offVM.state == .member(nickname: "수연"))

        let offController = MyPageViewController(viewModel: offVM)
        window.rootViewController = offController
        offController.loadViewIfNeeded()
        window.layoutIfNeeded()

        let offButtons = allSubviews(of: UIButton.self, in: offController.view)
        let offDiscordTitle = try XCTUnwrap(allSubviews(of: UILabel.self, in: offController.view).first { $0.text == "Discord" })
        let offDiscordCard = try XCTUnwrap(offDiscordTitle.superview as? UIStackView)
        XCTAssertTrue(offDiscordCard.isHidden)
        XCTAssertEqual(offButtons.filter { !$0.isHidden }.map { $0.configuration?.title }, ["로그아웃"])

        // Flag ON: unlinked -> linked -> blocked unlink error -> AXL Dynamic Type
        let onRepo = DensityAuthRepositoryStub(restoreResult: .success(Member(nickname: "수연")))
        onRepo.refreshResult = .success(Member(nickname: "수연", discordLinked: true, discordHandle: "su_discord"))
        onRepo.unlinkResult = .failure(AuthError.discordUnlinkBlocked)

        let onVM = SettingAccountViewModel(repository: onRepo, isFeatureEnabled: true, isDiscordLinkEnabled: true)
        await waitUntil(onVM.state == .member(nickname: "수연"))

        let onController = MyPageViewController(viewModel: onVM)
        window.rootViewController = onController
        onController.loadViewIfNeeded()
        onController.traitOverrides.preferredContentSizeCategory = .large
        onController.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let onButtons = allSubviews(of: UIButton.self, in: onController.view)
        let linkButton = try XCTUnwrap(onButtons.first { $0.configuration?.title == "웹에서 연결하기" })
        let refreshButton = try XCTUnwrap(onButtons.first { $0.configuration?.title == "상태 새로고침" })
        let unlinkButton = try XCTUnwrap(onButtons.first { $0.configuration?.title == "연결 해제" })
        let discordCard = try XCTUnwrap(linkButton.superview as? UIStackView)
        let discordTitle = try XCTUnwrap(allSubviews(of: UILabel.self, in: discordCard).first { $0.text == "Discord" })
        let unlinkedStatus = try XCTUnwrap(allSubviews(of: UILabel.self, in: discordCard).first { $0.text == "연결되지 않음" })
        let guidanceLabel = try XCTUnwrap(
            allSubviews(of: UILabel.self, in: discordCard).first {
                $0.text == "웹에서 현재 계정(수연)으로 로그인한 뒤 Discord를 연결해 주세요."
            }
        )

        XCTAssertFalse(discordCard.isHidden)
        XCTAssertFalse(guidanceLabel.isHidden)
        XCTAssertEqual(guidanceLabel.numberOfLines, 0)
        XCTAssertTrue(guidanceLabel.adjustsFontForContentSizeCategory)
        XCTAssertFalse(linkButton.isHidden)
        XCTAssertFalse(refreshButton.isHidden)
        XCTAssertTrue(unlinkButton.isHidden)
        XCTAssertEqual(unlinkButton.bounds.height, 0, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(linkButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(refreshButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertEqual(discordCard.frame.minX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertEqual(width - discordCard.frame.maxX, AppTheme.Layout.screenHorizontal, accuracy: 1)
        XCTAssertTrue(discordTitle.adjustsFontForContentSizeCategory)
        XCTAssertTrue(unlinkedStatus.adjustsFontForContentSizeCategory)

        onController.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        onController.updateTraitsIfNeeded()
        window.layoutIfNeeded()
        XCTAssertLessThanOrEqual(discordCard.frame.maxX, width - AppTheme.Layout.screenHorizontal + 1)
        XCTAssertGreaterThanOrEqual(linkButton.bounds.height, AppTheme.Layout.controlHeight)
        XCTAssertGreaterThanOrEqual(refreshButton.bounds.height, AppTheme.Layout.compactControlHeight)

        onController.traitOverrides.preferredContentSizeCategory = .large
        onController.updateTraitsIfNeeded()
        onRepo.refreshResult = .success(
            Member(
                nickname: "수연",
                discordLinked: true,
                discordHandle: "very_long_discord_handle_for_narrow_width_wrapping_test_12345"
            )
        )
        onVM.refreshAccount()
        await waitUntil(
            onVM.discordLinkState == .linked(
                displayName: "@very_long_discord_handle_for_narrow_width_wrapping_test_12345",
                isBusy: false,
                errorMessage: nil
            )
        )
        window.layoutIfNeeded()

        let linkedStatus = try XCTUnwrap(
            allSubviews(of: UILabel.self, in: discordCard).first {
                $0.text == "@very_long_discord_handle_for_narrow_width_wrapping_test_12345"
            }
        )
        XCTAssertFalse(linkedStatus.isHidden)
        XCTAssertTrue(guidanceLabel.isHidden)
        XCTAssertTrue(linkButton.isHidden)
        XCTAssertFalse(refreshButton.isHidden)
        XCTAssertFalse(unlinkButton.isHidden)
        XCTAssertEqual(linkButton.bounds.height, 0, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(refreshButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertGreaterThanOrEqual(unlinkButton.bounds.height, AppTheme.Layout.compactControlHeight)

        onVM.unlinkDiscord()
        await waitUntil(
            onVM.discordLinkState == .linked(
                displayName: "@very_long_discord_handle_for_narrow_width_wrapping_test_12345",
                isBusy: false,
                errorMessage: "참여 중인 스터디가 있어 Discord 연결을 해제할 수 없어요."
            )
        )
        window.layoutIfNeeded()

        let errorLabel = try XCTUnwrap(
            allSubviews(of: UILabel.self, in: discordCard).first {
                $0.text == "참여 중인 스터디가 있어 Discord 연결을 해제할 수 없어요."
            }
        )
        XCTAssertFalse(errorLabel.isHidden)
        XCTAssertEqual(errorLabel.numberOfLines, 0)

        let onScheme = AppTheme.Palette.scheme(isDesignSystemEnabled: true)
        let onLight = UITraitCollection(userInterfaceStyle: .light)
        let onSurface = onScheme.surface.resolvedColor(with: onLight)
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(errorLabel.textColor.resolvedColor(with: onLight), over: onSurface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(
                try XCTUnwrap(refreshButton.configuration?.baseForegroundColor).resolvedColor(with: onLight),
                over: onSurface
            ),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            try contrastRatio(
                try XCTUnwrap(unlinkButton.configuration?.baseForegroundColor).resolvedColor(with: onLight),
                over: onSurface
            ),
            4.5
        )

        let offScheme = AppTheme.Palette.scheme(isDesignSystemEnabled: false)
        let offSecondary = AccountPresentationColors.secondaryText(isDesignSystemEnabled: false)
        let offError = AccountPresentationColors.errorText(isDesignSystemEnabled: false)
        let offPrimary = AccountPresentationColors.primaryButton(isDesignSystemEnabled: false)
        for style in [UIUserInterfaceStyle.light, UIUserInterfaceStyle.dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let surface = offScheme.surface.resolvedColor(with: traits)
            let primaryButtonBg = try composite(offPrimary.background.resolvedColor(with: traits), over: surface)
            XCTAssertGreaterThanOrEqual(try contrastRatio(offSecondary.resolvedColor(with: traits), over: surface), 4.5)
            XCTAssertGreaterThanOrEqual(
                try contrastRatio(offPrimary.foreground.resolvedColor(with: traits), over: primaryButtonBg),
                4.5
            )
            XCTAssertGreaterThanOrEqual(try contrastRatio(offScheme.accent.resolvedColor(with: traits), over: surface), 4.5)
            XCTAssertGreaterThanOrEqual(try contrastRatio(offError.resolvedColor(with: traits), over: surface), 4.5)
        }

        let standardUnlinkFont = try XCTUnwrap(unlinkButton.titleLabel?.font)
        onController.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        onController.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlUnlinkFont = try XCTUnwrap(unlinkButton.titleLabel?.font)
        XCTAssertGreaterThan(axlUnlinkFont.pointSize, standardUnlinkFont.pointSize)
        XCTAssertGreaterThanOrEqual(unlinkButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertGreaterThanOrEqual(refreshButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertLessThanOrEqual(linkedStatus.frame.maxX, discordCard.bounds.width)
        XCTAssertLessThanOrEqual(errorLabel.frame.maxX, discordCard.bounds.width)
        XCTAssertLessThanOrEqual(discordCard.frame.maxX, width - AppTheme.Layout.screenHorizontal + 1)
    }

    private func makeHostWindow(width: CGFloat, height: CGFloat) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.isHidden = false
        return window
    }

    private func allSubviews<T: UIView>(of type: T.Type, in root: UIView) -> [T] {
        var result: [T] = []
        for subview in root.subviews {
            if let match = subview as? T {
                result.append(match)
            }
            result.append(contentsOf: allSubviews(of: type, in: subview))
        }
        return result
    }

    private func waitUntil(_ condition: @autoclosure () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for viewModel state transition")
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
            throw NSError(domain: "AuthAndMyPageDensityTests", code: 1)
        }
        return (r, g, b, a)
    }
}

private final class DensityAuthRepositoryStub: AuthRepository, @unchecked Sendable {
    private let restoreResult: Result<Member?, Error>
    var refreshResult: Result<Member?, Error> = .success(nil)
    var unlinkResult: Result<Void, Error> = .success(())

    init(restoreResult: Result<Member?, Error>) {
        self.restoreResult = restoreResult
    }

    func restoreSession() async throws -> Member? { try restoreResult.get() }
    func signInWithGoogle() async throws -> SignInOutcome { throw AuthError.configurationMissing }
    func completeSignup(_ registration: MemberRegistration) async throws -> Member { throw AuthError.unavailable }
    func checkSignupCompletion() async throws -> SignInOutcome { throw AuthError.unavailable }
    func discardPendingSignup() async throws {}
    func logout() async throws {}
    func refreshMember() async throws -> Member? { try refreshResult.get() }
    func unlinkDiscord() async throws { try unlinkResult.get() }
}
