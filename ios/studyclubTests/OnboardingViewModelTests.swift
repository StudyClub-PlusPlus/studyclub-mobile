import XCTest
@testable import studyclub

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    func testRegionalIANACatalogIncludesExpectedRegionsAndUTCAndExcludesDisallowedIdentifiers() {
        let overlong = "America/" + String(repeating: "a", count: 57)
        XCTAssertEqual(overlong.count, 65)
        let exactLimit = "America/" + String(repeating: "b", count: 56)
        XCTAssertEqual(exactLimit.count, 64)

        let syntheticKnown = TimeZone.knownTimeZoneIdentifiers + [
            "Etc/UTC",
            "Etc/GMT",
            "Etc/GMT+0",
            "Etc/GMT-0",
            "Etc/GMT+9",
            "Etc/GMT-9",
            "Etc/UCT",
            "Etc/Universal",
            "Etc/Zulu",
            "GMT",
            "GMT+9",
            "GMT-5",
            "CET",
            "EET",
            "MET",
            "WET",
            "PST8PDT",
            "EST5EDT",
            "CST6CDT",
            "MST7MDT",
            "EST",
            "MST",
            "HST",
            "SystemV/EST5EDT",
            "SystemV/PST8PDT",
            overlong,
            exactLimit,
            "/LeadingSlash",
            "TrailingSlash/",
            "Empty//Segment",
        ]

        let catalog = TimeZoneCatalog(policy: .regionalIANA, knownIdentifiers: syntheticKnown)

        for allowed in ["UTC", "Asia/Seoul", "America/Los_Angeles", "Asia/Tokyo", "Europe/London", "America/Argentina/Buenos_Aires", exactLimit] {
            XCTAssertTrue(catalog.identifiers.contains(allowed), "Expected \(allowed) to be included")
        }

        for excluded in [
            "Etc/UTC",
            "Etc/GMT",
            "Etc/GMT+0",
            "Etc/GMT-0",
            "Etc/GMT+9",
            "Etc/GMT-9",
            "Etc/UCT",
            "Etc/Universal",
            "Etc/Zulu",
            "GMT",
            "GMT+9",
            "GMT-5",
            "CET",
            "EET",
            "MET",
            "WET",
            "PST8PDT",
            "EST5EDT",
            "CST6CDT",
            "MST7MDT",
            "EST",
            "MST",
            "HST",
            "SystemV/EST5EDT",
            "SystemV/PST8PDT",
            overlong,
            "/LeadingSlash",
            "TrailingSlash/",
            "Empty//Segment",
        ] {
            XCTAssertFalse(catalog.identifiers.contains(excluded), "Expected \(excluded) to be excluded")
        }
        XCTAssertFalse(catalog.contains(overlong))
        XCTAssertTrue(catalog.identifiers.allSatisfy { $0.count <= TimeZoneCatalog.maxIdentifierLength })
    }

    func testDefaultSystemKnownTimeZonesContainUTCAndExcludeGMTAndEtc() {
        let catalog = TimeZoneCatalog(policy: .regionalIANA)
        XCTAssertTrue(catalog.identifiers.contains("UTC"))
        XCTAssertTrue(catalog.identifiers.contains("Asia/Seoul"))
        XCTAssertTrue(catalog.identifiers.contains("Asia/Tokyo"))
        XCTAssertFalse(catalog.identifiers.contains("GMT"))
        XCTAssertFalse(catalog.identifiers.contains("Etc/UTC"))
        XCTAssertNotNil(TimeZone(identifier: "UTC")?.localizedName(for: .standard, locale: .current))
    }

    func testUTCAliasNormalizationAndNonAliasEtcGMTPlus9() {
        let aliases = [
            "Etc/UTC", "GMT", "Etc/GMT", "Etc/GMT+0", "Etc/GMT-0",
            "Etc/UCT", "Etc/Universal", "Etc/Zulu", "UTC", "UCT", "Universal", "Zulu",
        ]
        for alias in aliases {
            XCTAssertEqual(TimeZoneCatalog.normalizedUTCAlias(for: alias), "UTC", "Expected \(alias) to normalize to UTC")
            XCTAssertEqual(TimeZoneCatalog.normalize(alias), "UTC")
        }

        // Etc/GMT+9 is a fixed-offset zone, not a UTC alias.
        XCTAssertNil(TimeZoneCatalog.normalizedUTCAlias(for: "Etc/GMT+9"))
        XCTAssertEqual(TimeZoneCatalog.normalize("Etc/GMT+9"), "Etc/GMT+9")

        let stageCatalog = TimeZoneCatalog(policy: .regionalIANA)
        let prodCatalog = TimeZoneCatalog(policy: .productionWhitelist)
        XCTAssertNil(stageCatalog.acceptedIdentifier(for: "Etc/GMT+9"))
        XCTAssertNil(prodCatalog.acceptedIdentifier(for: "Etc/GMT+9"))

        let viewModel = OnboardingViewModel(
            deviceTimeZone: "Etc/GMT+9",
            allowsConsentAndSubmit: true,
            timeZoneCatalog: stageCatalog
        )
        XCTAssertEqual(viewModel.input.timeZone, "")
        XCTAssertFalse(viewModel.hasValidTimeZone)
        XCTAssertEqual(viewModel.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        XCTAssertFalse(viewModel.canSubmit)
    }

    func testUnsupportedDeviceTimeZoneStartsUnselectedAndBlocksSubmitUntilSelected() async throws {
        let prodCatalog = TimeZoneCatalog(policy: .productionWhitelist)
        XCTAssertEqual(
            prodCatalog.identifiers,
            ["America/Los_Angeles", "America/New_York", "America/Vancouver", "Asia/Seoul"]
        )

        let api = FakeAuthAPI()
        let recordedTimeZones = Locked<[String]>([])
        api.onSocialLogin = { _ in AuthFixtures.session(account: AuthFixtures.incompleteAccount, suggested: "제안") }
        api.onOnboarding = { _, registration in
            recordedTimeZones.mutate { $0.append(registration.timeZone) }
            return AuthFixtures.completedAccount
        }

        let account = try await openSignup(
            api: api,
            timeZoneCatalog: prodCatalog,
            deviceTimeZone: "Asia/Tokyo"
        )
        let onboarding = try XCTUnwrap(account.onboardingViewModel)

        XCTAssertEqual(onboarding.input.timeZone, "")
        XCTAssertFalse(onboarding.hasValidTimeZone)
        XCTAssertEqual(onboarding.timeZoneError, "지원되는 시간대를 선택해 주세요.")
        XCTAssertEqual(onboarding.timeZoneIdentifiers, prodCatalog.identifiers)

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

    func testStagePolicyAutoNormalizesEtcUTCToUTCInOnboardingSubmission() async throws {
        let stageCatalog = TimeZoneCatalog(policy: .regionalIANA)
        let api = FakeAuthAPI()
        let recordedTimeZones = Locked<[String]>([])
        api.onSocialLogin = { _ in AuthFixtures.session(account: AuthFixtures.incompleteAccount, suggested: "제안") }
        api.onOnboarding = { _, registration in
            recordedTimeZones.mutate { $0.append(registration.timeZone) }
            return AuthFixtures.completedAccount
        }

        let account = try await openSignup(
            api: api,
            timeZoneCatalog: stageCatalog,
            deviceTimeZone: "Etc/UTC"
        )
        let onboarding = try XCTUnwrap(account.onboardingViewModel)

        XCTAssertEqual(onboarding.input.timeZone, "UTC")
        XCTAssertTrue(onboarding.hasValidTimeZone)
        XCTAssertNil(onboarding.timeZoneError)

        onboarding.updateConsents(age: true, terms: true, privacy: true, marketing: false)
        XCTAssertTrue(onboarding.canSubmit)

        let submitted = try XCTUnwrap(onboarding.submit())
        account.submitSignup(submitted)
        await waitUntil(account.state == .member(nickname: "수연"))

        XCTAssertEqual(api.count(of: "onboarding"), 1)
        XCTAssertEqual(recordedTimeZones.read { $0 }, ["UTC"])
    }

    func testStagePolicySelectionAndEditingGuard() {
        let stageCatalog = TimeZoneCatalog(policy: .regionalIANA)
        let viewModel = OnboardingViewModel(
            deviceTimeZone: "Asia/Seoul",
            allowsConsentAndSubmit: true,
            timeZoneCatalog: stageCatalog
        )
        XCTAssertEqual(viewModel.input.timeZone, "Asia/Seoul")
        XCTAssertNil(viewModel.timeZoneError)

        viewModel.selectTimeZone("Asia/Tokyo")
        XCTAssertEqual(viewModel.input.timeZone, "Asia/Tokyo")

        viewModel.selectTimeZone("Etc/UTC")
        XCTAssertEqual(viewModel.input.timeZone, "UTC")

        for disallowed in ["Etc/GMT+9", "Etc/GMT-9", "CET", "EET", "MET", "WET", "PST8PDT", "EST5EDT", "EST", "MST", "HST", "SystemV/EST5EDT", "GMT+9"] {
            viewModel.selectTimeZone(disallowed)
            XCTAssertEqual(viewModel.input.timeZone, "UTC", "Should reject \(disallowed)")
        }

        viewModel.updateConsents(age: true, terms: true, privacy: true, marketing: false)
        XCTAssertNotNil(viewModel.submit())
        viewModel.selectTimeZone("America/Los_Angeles")
        XCTAssertEqual(viewModel.input.timeZone, "UTC", "Should ignore selection outside editing state")
    }

    func testAPIHostPairsWithExpectedTimeZonePolicy() {
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "api-stage.studyclub-plusplus.com"), .regionalIANA)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "https://api-stage.studyclub-plusplus.com"), .regionalIANA)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "localhost"), .regionalIANA)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "127.0.0.1:8080"), .regionalIANA)

        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "api.studyclub-plusplus.com"), .productionWhitelist)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: "https://api.studyclub-plusplus.com"), .productionWhitelist)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: nil), .productionWhitelist)
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: ""), .productionWhitelist)

        // APIHost.root and TimeZoneCatalog.default share the same resolved host source.
        XCTAssertEqual(TimeZoneCatalog.policy(forAPIHost: APIHost.root.host), TimeZoneCatalog.default.policy)
        #if DEBUG || STAGE
        XCTAssertEqual(APIHost.root.host, "api-stage.studyclub-plusplus.com")
        XCTAssertEqual(TimeZoneCatalog.default.policy, .regionalIANA)
        #else
        XCTAssertEqual(APIHost.root.host, "api.studyclub-plusplus.com")
        XCTAssertEqual(TimeZoneCatalog.default.policy, .productionWhitelist)
        #endif
    }

    func testOnboardingViewControllerRendersUnselectedAndUTCTimeZonesWithoutError() {
        let prodVM = OnboardingViewModel(
            deviceTimeZone: "Asia/Tokyo",
            allowsConsentAndSubmit: true,
            timeZoneCatalog: TimeZoneCatalog(policy: .productionWhitelist)
        )
        let prodVC = OnboardingViewController(viewModel: prodVM)
        prodVC.loadViewIfNeeded()
        XCTAssertEqual(prodVM.input.timeZone, "")
        XCTAssertFalse(prodVM.hasValidTimeZone)

        let stageVM = OnboardingViewModel(
            deviceTimeZone: "Etc/UTC",
            allowsConsentAndSubmit: true,
            timeZoneCatalog: TimeZoneCatalog(policy: .regionalIANA)
        )
        let stageVC = OnboardingViewController(viewModel: stageVM)
        stageVC.loadViewIfNeeded()
        XCTAssertEqual(stageVM.input.timeZone, "UTC")
        XCTAssertTrue(stageVM.hasValidTimeZone)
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
