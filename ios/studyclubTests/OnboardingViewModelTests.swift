import XCTest
@testable import studyclub

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    func testDefaultCatalogUsesFourZoneWhitelistAndRejectsUTCAndOtherZones() {
        let expected = [
            "America/Los_Angeles",
            "America/New_York",
            "America/Vancouver",
            "Asia/Seoul",
        ]
        XCTAssertEqual(TimeZoneCatalog.serverSupportedIdentifiers, expected)
        XCTAssertEqual(TimeZoneCatalog.default.identifiers, expected)
        XCTAssertEqual(TimeZoneCatalog().identifiers, expected)

        for allowed in expected {
            XCTAssertTrue(TimeZoneCatalog.default.contains(allowed))
            XCTAssertEqual(TimeZoneCatalog.default.acceptedIdentifier(for: allowed), allowed)
            XCTAssertEqual(TimeZoneCatalog.default.acceptedIdentifier(for: "  \(allowed)\n"), allowed)
        }

        let rejected = [
            "UTC",
            "Etc/UTC",
            "GMT",
            "Etc/GMT",
            "Etc/GMT+0",
            "Etc/GMT-0",
            "Etc/GMT+9",
            "Etc/GMT-9",
            "Etc/UCT",
            "Etc/Universal",
            "Etc/Zulu",
            "UCT",
            "Universal",
            "Zulu",
            "Asia/Tokyo",
            "Europe/London",
            "PST8PDT",
            "SystemV/EST5EDT",
            "asia/seoul",
            "",
            "   ",
        ]
        for identifier in rejected {
            XCTAssertFalse(TimeZoneCatalog.default.contains(identifier), "Expected \(identifier) to be rejected")
            XCTAssertNil(TimeZoneCatalog.default.acceptedIdentifier(for: identifier), "Expected \(identifier) to return nil")
        }

        let custom = TimeZoneCatalog(identifiers: ["Asia/Tokyo", " Asia/Seoul ", "Asia/Seoul", " "])
        XCTAssertEqual(custom.identifiers, ["Asia/Seoul", "Asia/Tokyo"])
        XCTAssertEqual(custom.acceptedIdentifier(for: "Asia/Tokyo"), "Asia/Tokyo")
        XCTAssertNil(custom.acceptedIdentifier(for: "UTC"))
    }

    func testUnsupportedDeviceTimeZonesStartUnselectedAndBlockSubmit() {
        let unsupportedZones = [
            "Asia/Tokyo",
            "UTC",
            "Etc/UTC",
            "GMT",
            "Etc/GMT+9",
            "Europe/London",
            "PST8PDT",
            "",
        ]

        for deviceZone in unsupportedZones {
            let viewModel = OnboardingViewModel(
                deviceTimeZone: deviceZone,
                allowsConsentAndSubmit: true
            )
            XCTAssertEqual(viewModel.input.timeZone, "", "Expected \(deviceZone) to start unselected")
            XCTAssertFalse(viewModel.hasValidTimeZone)
            XCTAssertEqual(viewModel.timeZoneError, "지원되는 시간대를 선택해 주세요.")
            XCTAssertFalse(viewModel.canSubmit)

            viewModel.updateConsents(age: true, terms: true, privacy: true, marketing: false)
            XCTAssertFalse(viewModel.canSubmit)
            XCTAssertNil(viewModel.submit())
            XCTAssertEqual(viewModel.state, .editing)
            XCTAssertEqual(viewModel.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        }
    }

    func testUnsupportedDeviceTimeZoneBlocksSignupSubmissionUntilWhitelistZoneSelected() async throws {
        let api = FakeAuthAPI()
        let recordedTimeZones = Locked<[String]>([])
        api.onSocialLogin = { _ in AuthFixtures.session(account: AuthFixtures.incompleteAccount, suggested: "제안") }
        api.onOnboarding = { _, registration in
            recordedTimeZones.mutate { $0.append(registration.timeZone) }
            return AuthFixtures.completedAccount
        }

        let account = try await openSignup(
            api: api,
            timeZoneCatalog: .default,
            deviceTimeZone: "Etc/UTC"
        )
        let onboarding = try XCTUnwrap(account.onboardingViewModel)

        XCTAssertEqual(onboarding.input.timeZone, "")
        XCTAssertFalse(onboarding.hasValidTimeZone)
        XCTAssertEqual(onboarding.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        XCTAssertEqual(onboarding.timeZoneIdentifiers, TimeZoneCatalog.serverSupportedIdentifiers)

        onboarding.updateConsents(age: true, terms: true, privacy: true, marketing: false)
        XCTAssertFalse(onboarding.canSubmit)
        XCTAssertNil(onboarding.submit())
        XCTAssertEqual(onboarding.state, .editing)
        XCTAssertEqual(onboarding.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        XCTAssertEqual(api.count(of: "onboarding"), 0)

        for disallowed in ["UTC", "Etc/UTC", "GMT", "Asia/Tokyo", "Europe/London", "Etc/GMT+9", "PST8PDT"] {
            onboarding.selectTimeZone(disallowed)
            XCTAssertEqual(onboarding.input.timeZone, "", "Should reject \(disallowed)")
            XCTAssertFalse(onboarding.canSubmit)
        }

        onboarding.selectTimeZone("Asia/Seoul")
        XCTAssertEqual(onboarding.input.timeZone, "Asia/Seoul")
        XCTAssertTrue(onboarding.hasValidTimeZone)
        XCTAssertNil(onboarding.timeZoneError)
        XCTAssertTrue(onboarding.canSubmit)

        let submitted = try XCTUnwrap(onboarding.submit())
        account.submitSignup(submitted)
        await waitUntil(account.state == .member(nickname: "수연"))

        XCTAssertEqual(api.count(of: "onboarding"), 1)
        XCTAssertEqual(recordedTimeZones.read { $0 }, ["Asia/Seoul"])
    }

    func testSupportedDeviceTimeZonePrefillsAndPreservesEditingGuard() {
        let viewModel = OnboardingViewModel(
            deviceTimeZone: "Asia/Seoul",
            allowsConsentAndSubmit: true
        )
        XCTAssertEqual(viewModel.input.timeZone, "Asia/Seoul")
        XCTAssertTrue(viewModel.hasValidTimeZone)
        XCTAssertNil(viewModel.timeZoneError)

        for disallowed in ["UTC", "Etc/UTC", "GMT", "Etc/GMT+9", "Asia/Tokyo", "Europe/London", "PST8PDT"] {
            viewModel.selectTimeZone(disallowed)
            XCTAssertEqual(viewModel.input.timeZone, "Asia/Seoul", "Should reject \(disallowed)")
        }

        viewModel.selectTimeZone("America/Vancouver")
        XCTAssertEqual(viewModel.input.timeZone, "America/Vancouver")
        XCTAssertNil(viewModel.timeZoneError)

        viewModel.updateConsents(age: true, terms: true, privacy: true, marketing: false)
        XCTAssertNotNil(viewModel.submit())
        viewModel.selectTimeZone("America/Los_Angeles")
        XCTAssertEqual(viewModel.input.timeZone, "America/Vancouver", "Should ignore selection outside editing state")
    }

    func testAPIHostRootUsesConfiguredBuildHost() {
        XCTAssertEqual(APIHost.root.scheme, "https")
        #if DEBUG || STAGE
        XCTAssertEqual(APIHost.root.host, "api-stage.studyclub-plusplus.com")
        #else
        XCTAssertEqual(APIHost.root.host, "api.studyclub-plusplus.com")
        #endif
    }

    func testOnboardingViewControllerRendersUnselectedAndSupportedTimeZonesWithoutError() {
        for unsupported in ["Asia/Tokyo", "Etc/UTC", "UTC", "Etc/GMT+9"] {
            let unselectedVM = OnboardingViewModel(
                deviceTimeZone: unsupported,
                allowsConsentAndSubmit: true
            )
            let unselectedVC = OnboardingViewController(viewModel: unselectedVM)
            unselectedVC.loadViewIfNeeded()
            XCTAssertEqual(unselectedVM.input.timeZone, "")
            XCTAssertFalse(unselectedVM.hasValidTimeZone)
            XCTAssertEqual(unselectedVM.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        }

        let supportedVM = OnboardingViewModel(
            deviceTimeZone: "Asia/Seoul",
            allowsConsentAndSubmit: true
        )
        let supportedVC = OnboardingViewController(viewModel: supportedVM)
        supportedVC.loadViewIfNeeded()
        XCTAssertEqual(supportedVM.input.timeZone, "Asia/Seoul")
        XCTAssertTrue(supportedVM.hasValidTimeZone)
        XCTAssertNil(supportedVM.timeZoneError)
    }

    private func openSignup(
        api: FakeAuthAPI,
        timeZoneCatalog: TimeZoneCatalog,
        deviceTimeZone: String
    ) async throws -> SettingAccountViewModel {
        let repository = DefaultAuthRepository(
            api: api,
            google: FakeGoogle(),
            store: FakeCredentialStore(),
            isFeatureEnabled: { true }
        )
        let account = SettingAccountViewModel(
            repository: repository,
            isFeatureEnabled: true,
            allowsConsentAndSubmit: true,
            timeZoneCatalog: timeZoneCatalog,
            deviceTimeZone: deviceTimeZone
        )
        await waitUntil(account.state == .guest)
        account.startLogin()
        account.loginViewModel?.requestSignIn()
        account.signInWithGoogle()
        await waitUntil(account.presentation == .signup)
        return account
    }

    private func waitUntil(_ predicate: @escaping @autoclosure () -> Bool, timeout: TimeInterval = 2) async {
        if predicate() { return }
        let done = expectation(description: "condition")
        let watcher = Task { @MainActor in
            for _ in 0..<100 {
                if predicate() {
                    done.fulfill()
                    return
                }
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
        }
        await fulfillment(of: [done], timeout: timeout)
        watcher.cancel()
    }
}
