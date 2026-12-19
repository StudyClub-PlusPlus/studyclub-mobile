import Alamofire
import Foundation
import XCTest
@testable import studyclub

final class StudyApplicationContractTests: XCTestCase {
    func testDecodesMainFormWithLockedFieldsAndNoQuestionVersion() throws {
        let json = """
        {
          "studyId": 42,
          "title": "AI 논문 읽기 신청",
          "description": "함께 논문을 읽어요.",
          "schedule": "매주 화 20:00",
          "recruitDeadline": "2026-12-31T14:59:59Z",
          "category": "AI_ML",
          "summary": "논문 리딩 스터디",
          "detail": "상세 안내",
          "questions": [
            {
              "id": "reason",
              "label": "지원 사유",
              "type": "TEXT",
              "required": true,
              "placeholder": "짧게 적어 주세요",
              "description": null,
              "options": null,
              "allowOther": null
            }
          ],
          "locked": true,
          "lockReason": "신청자가 있어 수정할 수 없습니다."
        }
        """

        let dto = try JSONDecoder().decode(StudyApplicationFormResponseDTO.self, from: Data(json.utf8))
        let form = try dto.toDomain()

        XCTAssertEqual(form.studyID, "42")
        XCTAssertEqual(form.locked, true)
        XCTAssertEqual(form.lockReason, "신청자가 있어 수정할 수 없습니다.")
        XCTAssertNil(form.questionVersion)
        XCTAssertTrue(form.hasSchedule)
        XCTAssertEqual(form.questions.count, 1)
        XCTAssertEqual(form.questions[0].type, .text)
        XCTAssertTrue(form.questions[0].required)
        XCTAssertFalse(form.questions[0].allowOther)
        XCTAssertFalse(form.questions[0].showInRoster)
        XCTAssertNotNil(form.recruitDeadline)
    }

    func testDecodesBetaFormWithQuestionVersionAndShowInRoster() throws {
        let json = """
        {
          "studyId": 77,
          "title": "백엔드 설계 신청",
          "description": null,
          "schedule": null,
          "recruitDeadline": "2026-12-25T10:00:00.123456Z",
          "category": "SOFTWARE",
          "summary": "설계 실습",
          "detail": null,
          "questions": [
            {
              "id": "track",
              "label": "트랙",
              "type": "CHECKBOX",
              "required": false,
              "placeholder": null,
              "description": "복수 선택 가능",
              "options": ["API", "DB"],
              "allowOther": true,
              "showInRoster": true
            }
          ],
          "questionVersion": "9f2c8e1a"
        }
        """

        let dto = try JSONDecoder().decode(StudyApplicationFormResponseDTO.self, from: Data(json.utf8))
        let form = try dto.toDomain()

        XCTAssertEqual(form.studyID, "77")
        XCTAssertNil(form.locked)
        XCTAssertNil(form.lockReason)
        XCTAssertEqual(form.questionVersion, "9f2c8e1a")
        XCTAssertFalse(form.hasSchedule)
        XCTAssertEqual(form.questions[0].type, .checkbox)
        XCTAssertEqual(form.questions[0].options, ["API", "DB"])
        XCTAssertTrue(form.questions[0].allowOther)
        XCTAssertTrue(form.questions[0].showInRoster)
        XCTAssertNotNil(form.recruitDeadline)
    }

    func testDecodesLegacyNullQuestionLabelAsEmptyString() throws {
        let json = """
        {
          "studyId": 88,
          "title": "레거시 폼",
          "category": "SOFTWARE",
          "summary": "요약",
          "questions": [
            {
              "id": "legacy",
              "label": null,
              "type": "TEXT",
              "required": false
            }
          ]
        }
        """

        let dto = try JSONDecoder().decode(StudyApplicationFormResponseDTO.self, from: Data(json.utf8))
        let form = try dto.toDomain()

        XCTAssertEqual(form.questions.count, 1)
        XCTAssertEqual(form.questions[0].id, "legacy")
        XCTAssertEqual(form.questions[0].label, "")
    }

    func testEncodesCanonicallyEquivalentQuestionIDsSeparatelyInJSONBody() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let answers: ApplicationAnswerMap = [
            composed: .text("composed-answer"),
            decomposed: .text("decomposed-answer")
        ]
        XCTAssertEqual(answers.count, 2)
        XCTAssertEqual(answers[composed], .text("composed-answer"))
        XCTAssertEqual(answers[decomposed], .text("decomposed-answer"))

        let request = try StudyRouter.submitApplication(
            studyID: "42",
            accessToken: "jwt-token",
            body: ApplicationSubmission(
                discordNickname: "nick",
                availableDays: [.mon],
                answers: answers
            ).toDTO()
        ).asURLRequest()

        let rawData = try XCTUnwrap(request.httpBody)
        let composedPattern = Data("\"\(composed)\":\"composed-answer\"".utf8)
        let decomposedPattern = Data("\"\(decomposed)\":\"decomposed-answer\"".utf8)
        XCTAssertNotNil(rawData.range(of: composedPattern), "Expected composed UTF-8 key in JSON body")
        XCTAssertNotNil(rawData.range(of: decomposedPattern), "Expected decomposed UTF-8 key in JSON body")
    }

    func testDecodesMyApplicationStatusCombinations() throws {
        let appliedJSON = """
        {"applied":true,"applicationId":101,"submittedAt":"2026-12-19T01:02:03.500Z","withdrawn":false}
        """
        let notAppliedJSON = """
        {"applied":false,"applicationId":null,"submittedAt":null,"withdrawn":false}
        """
        let withdrawnJSON = """
        {"applied":true,"applicationId":55,"submittedAt":"2026-11-01T00:00:00Z","withdrawn":true}
        """
        let notAppliedWithdrawnJSON = """
        {"applied":false,"applicationId":null,"submittedAt":null,"withdrawn":true}
        """

        let applied = try JSONDecoder().decode(MyStudyApplicationResponseDTO.self, from: Data(appliedJSON.utf8)).toDomain()
        let notApplied = try JSONDecoder().decode(MyStudyApplicationResponseDTO.self, from: Data(notAppliedJSON.utf8)).toDomain()
        let withdrawn = try JSONDecoder().decode(MyStudyApplicationResponseDTO.self, from: Data(withdrawnJSON.utf8)).toDomain()
        let notAppliedWithdrawn = try JSONDecoder().decode(MyStudyApplicationResponseDTO.self, from: Data(notAppliedWithdrawnJSON.utf8)).toDomain()

        XCTAssertEqual(applied.applied, true)
        XCTAssertEqual(applied.applicationID, "101")
        XCTAssertNotNil(applied.submittedAt)
        XCTAssertEqual(applied.withdrawn, false)

        XCTAssertEqual(notApplied, MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: false))

        XCTAssertEqual(withdrawn.applied, true)
        XCTAssertEqual(withdrawn.applicationID, "55")
        XCTAssertEqual(withdrawn.withdrawn, true)

        XCTAssertEqual(notAppliedWithdrawn, MyApplicationStatus(applied: false, applicationID: nil, submittedAt: nil, withdrawn: true))
    }

    func testApplicationRoutesBuildExpectedURLsHeadersAndBody() throws {
        let statusRequest = try StudyRouter.myApplicationStatus(
            studyID: "42",
            accessToken: "jwt-token"
        ).asURLRequest()
        XCTAssertEqual(statusRequest.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42/applications/me")
        XCTAssertEqual(statusRequest.httpMethod, "GET")
        XCTAssertEqual(statusRequest.value(forHTTPHeaderField: "Authorization"), "Bearer jwt-token")
        XCTAssertEqual(statusRequest.value(forHTTPHeaderField: "Accept"), "application/json")

        let formRequest = try StudyRouter.applicationForm(studyID: "42").asURLRequest()
        XCTAssertEqual(formRequest.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42/application-form")
        XCTAssertEqual(formRequest.httpMethod, "GET")
        XCTAssertNil(formRequest.value(forHTTPHeaderField: "Authorization"))

        let submissionWithOptionalsOmitted = ApplicationSubmission(
            discordNickname: "홍길동/SWE/서울",
            availableDays: [.mon, .wed],
            scheduleAgreed: nil,
            answers: [
                "goal": .text("완주"),
                "interests": .choices(["API", "DB"])
            ],
            questionVersion: nil
        )
        let omittedRequest = try StudyRouter.submitApplication(
            studyID: "42",
            accessToken: "jwt-token",
            body: submissionWithOptionalsOmitted.toDTO()
        ).asURLRequest()
        XCTAssertEqual(omittedRequest.url?.absoluteString, "\(APIHost.root.absoluteString)/api/studies/42/applications")
        XCTAssertEqual(omittedRequest.httpMethod, "POST")
        XCTAssertEqual(omittedRequest.value(forHTTPHeaderField: "Authorization"), "Bearer jwt-token")
        XCTAssertEqual(omittedRequest.value(forHTTPHeaderField: "Content-Type"), "application/json")

        let omittedBody = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(omittedRequest.httpBody)) as? [String: Any])
        XCTAssertEqual(omittedBody["discordNickname"] as? String, "홍길동/SWE/서울")
        XCTAssertEqual(omittedBody["availableDays"] as? [String], ["mon", "wed"])
        XCTAssertFalse(omittedBody.keys.contains("scheduleAgreed"))
        XCTAssertFalse(omittedBody.keys.contains("questionVersion"))
        let answers = try XCTUnwrap(omittedBody["answers"] as? [String: Any])
        XCTAssertEqual(answers["goal"] as? String, "완주")
        XCTAssertEqual(answers["interests"] as? [String], ["API", "DB"])

        let submissionWithOptionalsIncluded = ApplicationSubmission(
            discordNickname: "홍길동/SWE/서울",
            availableDays: [.tue],
            scheduleAgreed: true,
            answers: [:],
            questionVersion: "v-abc"
        )
        let includedRequest = try StudyRouter.submitApplication(
            studyID: "42",
            accessToken: "jwt-token",
            body: submissionWithOptionalsIncluded.toDTO()
        ).asURLRequest()
        let includedBody = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(includedRequest.httpBody)) as? [String: Any])
        XCTAssertEqual(includedBody["scheduleAgreed"] as? Bool, true)
        XCTAssertEqual(includedBody["questionVersion"] as? String, "v-abc")
        XCTAssertEqual((includedBody["answers"] as? [String: Any])?.isEmpty, true)
    }

    func testEmptyTokenOnAuthenticatedApplicationRoutesThrowsUnauthorized() {
        XCTAssertThrowsError(try StudyRouter.myApplicationStatus(studyID: "42", accessToken: "  ").asURLRequest()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .unauthorized)
        }
        XCTAssertThrowsError(
            try StudyRouter.submitApplication(
                studyID: "42",
                accessToken: "",
                body: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon]).toDTO()
            ).asURLRequest()
        ) { error in
            XCTAssertEqual(error as? StudyApplicationError, .unauthorized)
        }
    }

    func testSubmitClientAccepts201EmptyBodyAndRejectsNon201() async throws {
        let client = makeStubClient()
        addTeardownBlock { ApplicationStubURLProtocol.reset() }

        ApplicationStubURLProtocol.setHandler { request, _ in
            let response = HTTPURLResponse(
                url: try XCTUnwrap(request.url),
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return .success((response, Data()))
        }

        try await client.submitApplication(
            studyID: "42",
            accessToken: "jwt-token",
            body: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon]).toDTO()
        )

        for rejectedStatus in [200, 204] {
            ApplicationStubURLProtocol.setHandler { request, _ in
                let response = HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: rejectedStatus,
                    httpVersion: nil,
                    headerFields: nil
                )!
                return .success((response, Data()))
            }
            do {
                try await client.submitApplication(
                    studyID: "42",
                    accessToken: "jwt-token",
                    body: ApplicationSubmission(discordNickname: "nick", availableDays: [.mon]).toDTO()
                )
                XCTFail("Expected HTTP \(rejectedStatus) to be rejected")
            } catch {
                XCTAssertEqual(error as? StudyApplicationError, .unavailable)
            }
        }
    }

    private func makeStubClient() -> StudyAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ApplicationStubURLProtocol.self]
        return StudyAPIClient(session: Session(configuration: configuration))
    }
}

final class ApplicationStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest, Data?) throws -> Result<(HTTPURLResponse, Data), Error>
    private static let handler = Locked<Handler?>(nil)

    static func setHandler(_ handler: @escaping Handler) {
        self.handler.mutate { $0 = handler }
    }

    static func reset() {
        handler.mutate { $0 = nil }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler.read({ $0 }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let body = request.httpBody ?? Self.readBodyStream(request.httpBodyStream)
            switch try handler(request, body) {
            case let .success((response, data)):
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                if !data.isEmpty {
                    client?.urlProtocol(self, didLoad: data)
                }
                client?.urlProtocolDidFinishLoading(self)
            case let .failure(error):
                client?.urlProtocol(self, didFailWithError: error)
            }
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func readBodyStream(_ stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
