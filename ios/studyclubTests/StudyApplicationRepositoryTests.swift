import Alamofire
import Foundation
import XCTest
@testable import studyclub

final class StudyApplicationRepositoryTests: XCTestCase {
    override func tearDown() {
        ApplicationStubURLProtocol.reset()
        super.tearDown()
    }

    func testFlagOffMakesZeroNetworkRequestsForAllApplicationOperations() async {
        let requestCount = Locked(0)
        ApplicationStubURLProtocol.setHandler { request, _ in
            requestCount.mutate { $0 += 1 }
            let response = HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!
            return .success((response, Data()))
        }

        let auth = makeAuthRepository()
        let repository = Repository(
            authorization: auth,
            isStudyApplicationEnabled: { false },
            client: makeStubClient()
        )

        do {
            _ = try await repository.fetchApplicationForm(studyID: "42")
            XCTFail("Expected featureUnavailable")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .featureUnavailable)
        }

        do {
            _ = try await repository.fetchMyApplicationStatus(studyID: "42")
            XCTFail("Expected featureUnavailable")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .featureUnavailable)
        }

        do {
            try await repository.submitApplication(
                studyID: "42",
                submission: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon])
            )
            XCTFail("Expected featureUnavailable")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .featureUnavailable)
        }

        XCTAssertEqual(requestCount.read { $0 }, 0)
    }

    func testMidFlightFlagOffBlocks401RetryAndPreservesSession() async throws {
        let flagEnabled = Locked(true)
        let networkCalls = Locked<[String]>([])
        let store = FakeCredentialStore(tokens: AuthFixtures.storedTokens)
        let api = FakeAuthAPI()
        api.onRefresh = { _ in
            flagEnabled.mutate { $0 = false }
            return "fresh-access-token"
        }

        ApplicationStubURLProtocol.setHandler { request, _ in
            let authHeader = request.value(forHTTPHeaderField: "Authorization") ?? ""
            networkCalls.mutate { $0.append(authHeader) }
            let response = HTTPURLResponse(
                url: try XCTUnwrap(request.url),
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return .success((response, Data()))
        }

        let auth = DefaultAuthRepository(
            api: api,
            google: FakeGoogle(),
            store: store,
            isFeatureEnabled: { true },
            isDiscordLinkEnabled: { true }
        )
        let repository = Repository(
            authorization: auth,
            isStudyApplicationEnabled: { flagEnabled.read { $0 } },
            client: makeStubClient()
        )

        do {
            try await repository.submitApplication(
                studyID: "42",
                submission: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon])
            )
            XCTFail("Expected featureUnavailable when flag turns off before 401 retry")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .featureUnavailable)
        }

        XCTAssertEqual(networkCalls.read { $0 }, ["Bearer stored-access"])
        XCTAssertEqual(api.recordedCalls, ["refresh"])
        XCTAssertEqual(try store.load()?.refreshToken, AuthFixtures.storedTokens.refreshToken)
    }

    func testMidFlightFlagOffPreservesCommitted201Response() async throws {
        let flagEnabled = Locked(true)
        let requestCount = Locked(0)
        ApplicationStubURLProtocol.setHandler { request, _ in
            requestCount.mutate { $0 += 1 }
            flagEnabled.mutate { $0 = false }
            let response = HTTPURLResponse(
                url: try XCTUnwrap(request.url),
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return .success((response, Data()))
        }

        let repository = Repository(
            authorization: makeAuthRepository(),
            isStudyApplicationEnabled: { flagEnabled.read { $0 } },
            client: makeStubClient()
        )

        try await repository.submitApplication(
            studyID: "42",
            submission: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon])
        )
        XCTAssertEqual(requestCount.read { $0 }, 1)
    }

    func testMidFlightFlagOffBefore401ReturnsSkipsRefreshAndPreservesSession() async throws {
        let flagEnabled = Locked(true)
        let requestCount = Locked(0)
        let store = FakeCredentialStore(tokens: AuthFixtures.storedTokens)
        let api = FakeAuthAPI()

        ApplicationStubURLProtocol.setHandler { request, _ in
            requestCount.mutate { $0 += 1 }
            flagEnabled.mutate { $0 = false }
            let response = HTTPURLResponse(
                url: try XCTUnwrap(request.url),
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return .success((response, Data()))
        }

        let auth = DefaultAuthRepository(
            api: api,
            google: FakeGoogle(),
            store: store,
            isFeatureEnabled: { true },
            isDiscordLinkEnabled: { true }
        )
        let repository = Repository(
            authorization: auth,
            isStudyApplicationEnabled: { flagEnabled.read { $0 } },
            client: makeStubClient()
        )

        do {
            try await repository.submitApplication(
                studyID: "42",
                submission: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon])
            )
            XCTFail("Expected featureUnavailable when flag turned off before 401 returned")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .featureUnavailable)
        }

        XCTAssertEqual(requestCount.read { $0 }, 1)
        XCTAssertEqual(api.recordedCalls, [])
        XCTAssertEqual(try store.load()?.refreshToken, AuthFixtures.storedTokens.refreshToken)
    }

    func testInvalidStudyIDsRejectBeforeNetworkOnAllThreeOperations() async {
        let requestCount = Locked(0)
        ApplicationStubURLProtocol.setHandler { request, _ in
            requestCount.mutate { $0 += 1 }
            let response = HTTPURLResponse(url: try XCTUnwrap(request.url), statusCode: 200, httpVersion: nil, headerFields: nil)!
            return .success((response, Data()))
        }

        let repository = Repository(
            authorization: makeAuthRepository(),
            isStudyApplicationEnabled: { true },
            client: makeStubClient()
        )

        let invalidIDs = ["", "abc", "0", "-1", "042", " 42 ", "+42", "9223372036854775808"]
        for badID in invalidIDs {
            do {
                _ = try await repository.fetchMyApplicationStatus(studyID: badID)
                XCTFail("Expected invalidData for status studyID='\(badID)'")
            } catch {
                XCTAssertEqual(error as? StudyApplicationError, .invalidData)
            }
            do {
                _ = try await repository.fetchApplicationForm(studyID: badID)
                XCTFail("Expected invalidData for form studyID='\(badID)'")
            } catch {
                XCTAssertEqual(error as? StudyApplicationError, .invalidData)
            }
            do {
                try await repository.submitApplication(
                    studyID: badID,
                    submission: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon])
                )
                XCTFail("Expected invalidData for submit studyID='\(badID)'")
            } catch {
                XCTAssertEqual(error as? StudyApplicationError, .invalidData)
            }
        }

        XCTAssertEqual(requestCount.read { $0 }, 0)
    }

    func testMockRepositoryRejectsClosedStudyAndPreventsConcurrentDoubleSubmit() async throws {
        let mock = MockRepository(isStudyApplicationEnabled: { true })

        let closedForm = try await mock.fetchApplicationForm(studyID: "9001")
        XCTAssertLessThan(try XCTUnwrap(closedForm.recruitDeadline), Date())

        do {
            try await mock.submitApplication(
                studyID: "9001",
                submission: ApplicationSubmission(
                    discordNickname: "테스터",
                    availableDays: [.mon],
                    answers: [
                        "goal": .text("목표"),
                        "motivation": .text("동기"),
                        "level": .text("입문"),
                        "track": .text("발제 참여")
                    ],
                    questionVersion: "mock-v1"
                )
            )
            XCTFail("Expected recruitmentClosed for closed mock study")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .conflict(.recruitmentClosed))
        }

        let submission = ApplicationSubmission(
            discordNickname: "테스터",
            availableDays: [.thu],
            scheduleAgreed: true,
            answers: [
                "goal": .text("완주"),
                "motivation": .text("같이 배우고 싶어요."),
                "level": .text("기초"),
                "track": .text("실습 중심")
            ],
            questionVersion: "mock-v1"
        )

        let results = await withTaskGroup(of: Result<Void, StudyApplicationError>.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    do {
                        try await mock.submitApplication(studyID: "1", submission: submission)
                        return .success(())
                    } catch let error as StudyApplicationError {
                        return .failure(error)
                    } catch {
                        return .failure(.unavailable)
                    }
                }
            }
            var collected: [Result<Void, StudyApplicationError>] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }

        let successes = results.filter {
            if case .success = $0 { return true }
            return false
        }.count
        let duplicates = results.filter {
            if case .failure(.conflict(.alreadyApplied)) = $0 { return true }
            return false
        }.count
        XCTAssertEqual(successes, 1)
        XCTAssertEqual(duplicates, 7)
    }

    func testFormIdentityMismatchThrowsInvalidData() async {
        ApplicationStubURLProtocol.setHandler { request, _ in
            let response = HTTPURLResponse(
                url: try XCTUnwrap(request.url),
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let body = """
            {"studyId":999,"title":"다른 스터디","category":"SOFTWARE","summary":"요약","questions":[]}
            """
            return .success((response, Data(body.utf8)))
        }

        let repository = Repository(
            isStudyApplicationEnabled: { true },
            client: makeStubClient()
        )

        do {
            _ = try await repository.fetchApplicationForm(studyID: "42")
            XCTFail("Expected mismatched studyID to throw invalidData")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }
    }

    func testMockRepositoryTracksStatefulSubmissionAndAllQuestionTypes() async throws {
        let mock = MockRepository(isStudyApplicationEnabled: { true })

        let initial = try await mock.fetchMyApplicationStatus(studyID: "1")
        XCTAssertFalse(initial.applied)
        XCTAssertNil(initial.applicationID)

        let form = try await mock.fetchApplicationForm(studyID: "1")
        let types = Set(form.questions.map(\.type))
        XCTAssertEqual(types, Set(ApplicationQuestionType.allCases))
        XCTAssertGreaterThan(try XCTUnwrap(form.recruitDeadline), Date())

        let submission = ApplicationSubmission(
            discordNickname: "테스터/SWE/서울",
            availableDays: [.thu],
            scheduleAgreed: true,
            answers: [
                "goal": .text("완주"),
                "motivation": .text("같이 배우고 싶어요."),
                "level": .text("기초"),
                "interests": .choices(["아키텍처", "테스트"]),
                "track": .text("실습 중심")
            ],
            questionVersion: form.questionVersion
        )

        try await mock.submitApplication(studyID: "1", submission: submission)

        let after = try await mock.fetchMyApplicationStatus(studyID: "1")
        XCTAssertTrue(after.applied)
        XCTAssertNotNil(after.applicationID)
        XCTAssertNotNil(after.submittedAt)

        do {
            try await mock.submitApplication(studyID: "1", submission: submission)
            XCTFail("Expected duplicate submission conflict")
        } catch {
            XCTAssertEqual(error as? StudyApplicationError, .conflict(.alreadyApplied))
        }
    }

    private func makeStubClient() -> StudyAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ApplicationStubURLProtocol.self]
        return StudyAPIClient(session: Session(configuration: configuration))
    }

    private func makeAuthRepository() -> DefaultAuthRepository {
        DefaultAuthRepository(
            api: FakeAuthAPI(),
            google: FakeGoogle(),
            store: FakeCredentialStore(tokens: AuthFixtures.storedTokens),
            isFeatureEnabled: { true },
            isDiscordLinkEnabled: { true }
        )
    }
}
