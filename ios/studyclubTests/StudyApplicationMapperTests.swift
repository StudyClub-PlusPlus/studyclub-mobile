import Foundation
import XCTest
@testable import studyclub

final class StudyApplicationMapperTests: XCTestCase {
    func testMapsHTTPErrorPayloadsAccurately() {
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"answers.reason: max"}"#.utf8)
            ),
            .invalidInput(field: "answers.reason", reason: "max")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"discordNickname: empty"}"#.utf8)
            ),
            .invalidInput(field: "discordNickname", reason: "empty")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"answers.track: extra: max"}"#.utf8)
            ),
            .invalidInput(field: "answers.track: extra", reason: "max")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"answers.track: extra : max"}"#.utf8)
            ),
            .invalidInput(field: "answers.track: extra ", reason: "max")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data("{\"errorCode\":\"INVALID_INPUT\",\"errorMessage\":\"answers.\u{0301}track : max\"}".utf8)
            ),
            .invalidInput(field: "answers.\u{0301}track ", reason: "max")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"discordNickname : empty"}"#.utf8)
            ),
            .invalidInput(field: "discordNickname", reason: "empty")
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 400,
                data: Data(#"{"errorCode":"INVALID_INPUT","errorMessage":"malformed"}"#.utf8)
            ),
            .invalidInput(field: nil, reason: "malformed")
        )
        XCTAssertEqual(StudyApplicationErrorMapper.mapHTTP(status: 401, data: nil), .unauthorized)
        XCTAssertEqual(StudyApplicationErrorMapper.mapHTTP(status: 404, data: nil), .notFound)

        let discordError: any Error = StudyApplicationErrorMapper.mapHTTP(
            status: 403,
            data: Data(#"{"errorCode":"FORBIDDEN","errorMessage":"디스코드 연동이 필요합니다."}"#.utf8)
        )
        XCTAssertEqual(discordError as? StudyApplicationError, .discordLinkRequired)
        XCTAssertNil(discordError as? RepositoryError)

        let generic403: any Error = StudyApplicationErrorMapper.mapHTTP(
            status: 403,
            data: Data(#"{"errorCode":"FORBIDDEN","errorMessage":"권한이 없습니다."}"#.utf8)
        )
        XCTAssertEqual(generic403 as? StudyApplicationError, .unavailable)
        XCTAssertNil(generic403 as? RepositoryError)

        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"STUDY_WITHDRAWN","errorMessage":"참여 중단된 스터디는 다시 신청할 수 없어요."}"#.utf8)
            ),
            .studyWithdrawn
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"APPLICATION_FORM_CHANGED","errorMessage":"신청 폼이 변경되었습니다. 변경된 질문을 확인해 주세요."}"#.utf8)
            ),
            .formChanged
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"CONFLICT","errorMessage":"이미 신청한 스터디입니다."}"#.utf8)
            ),
            .conflict(.alreadyApplied)
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"CONFLICT","errorMessage":"이미 참여 중인 스터디입니다."}"#.utf8)
            ),
            .conflict(.alreadyParticipating)
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"CONFLICT","errorMessage":"정원이 가득 찼습니다."}"#.utf8)
            ),
            .conflict(.capacityFull)
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"CONFLICT","errorMessage":"모집이 마감되었습니다."}"#.utf8)
            ),
            .conflict(.recruitmentClosed)
        )
        XCTAssertEqual(
            StudyApplicationErrorMapper.mapHTTP(
                status: 409,
                data: Data(#"{"errorCode":"CONFLICT","errorMessage":"알 수 없는 충돌"}"#.utf8)
            ),
            .conflict(.unknown("알 수 없는 충돌"))
        )
    }

    func testRejectsInvalidFormAndStatusMappings() {
        let invalidStudyID = StudyApplicationFormResponseDTO(
            studyId: 0,
            title: "제목",
            description: nil,
            schedule: nil,
            recruitDeadline: nil,
            category: "SOFTWARE",
            summary: "요약",
            detail: nil,
            questions: [],
            locked: nil,
            lockReason: nil,
            questionVersion: nil
        )
        XCTAssertThrowsError(try invalidStudyID.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }

        let invalidQuestionType = ApplicationFormQuestionDTO(
            id: "q1",
            label: "질문",
            type: "UNKNOWN",
            required: true,
            placeholder: nil,
            description: nil,
            options: nil,
            allowOther: nil,
            showInRoster: nil
        )
        XCTAssertThrowsError(try invalidQuestionType.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }

        let invalidStatusID = MyStudyApplicationResponseDTO(
            applied: true,
            applicationId: 0,
            submittedAt: nil,
            withdrawn: false
        )
        XCTAssertThrowsError(try invalidStatusID.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }

        let invalidDate = MyStudyApplicationResponseDTO(
            applied: true,
            applicationId: 10,
            submittedAt: "not-a-date",
            withdrawn: false
        )
        XCTAssertThrowsError(try invalidDate.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }
    }

    func testPreservedAnswersKeepsMatchingFingerprintsAndDropsChangedOnes() {
        let previousQuestions = [
            ApplicationQuestion(id: "unchanged", label: "목표", type: .text, required: true, placeholder: "old", showInRoster: false),
            ApplicationQuestion(id: "labelChanged", label: "옛 제목", type: .text, required: false),
            ApplicationQuestion(id: "optionsChanged", label: "선택", type: .radio, required: true, options: ["A", "B"], allowOther: false),
            ApplicationQuestion(id: "removed", label: "삭제됨", type: .textarea, required: false)
        ]
        let reloadedForm = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "unchanged", label: "목표", type: .text, required: true, placeholder: "new", description: "added", showInRoster: true),
                ApplicationQuestion(id: "labelChanged", label: "새 제목", type: .text, required: false),
                ApplicationQuestion(id: "optionsChanged", label: "선택", type: .radio, required: true, options: ["A", "C"], allowOther: false),
                ApplicationQuestion(id: "added", label: "새 질문", type: .select, required: false, options: ["X"])
            ],
            questionVersion: "v2"
        )
        let previousAnswers: ApplicationAnswerMap = [
            "unchanged": .text("완주"),
            "labelChanged": .text("답변"),
            "optionsChanged": .text("A"),
            "removed": .text("사라질 답")
        ]

        let preserved = reloadedForm.preservedAnswers(
            from: previousAnswers,
            previousQuestions: previousQuestions
        )

        XCTAssertEqual(preserved, ["unchanged": .text("완주")])
    }

    func testValidateSubmissionCoversAllFiveQuestionTypesAllowOtherAndLimits() {
        let formWithSchedule = ApplicationForm(
            studyID: "1",
            title: "신청",
            schedule: "매주 목 20:00",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "qText", label: "짧은 답", type: .text, required: true),
                ApplicationQuestion(id: "qArea", label: "긴 답", type: .textarea, required: true),
                ApplicationQuestion(id: "qRadio", label: "단일", type: .radio, required: true, options: ["A", "B"], allowOther: true),
                ApplicationQuestion(id: "qCheck", label: "복수", type: .checkbox, required: true, options: ["X", "Y"], allowOther: true),
                ApplicationQuestion(id: "qSelect", label: "드롭다운", type: .select, required: true, options: ["P", "Q"], allowOther: false)
            ]
        )

        let valid = ApplicationSubmission(
            discordNickname: "홍길동/SWE/서울",
            availableDays: [.mon, .thu],
            scheduleAgreed: true,
            answers: [
                "qText": .text("한 줄\n입력"),
                "qArea": .text("첫 줄\n둘째 줄"),
                "qRadio": .text("직접 입력"),
                "qCheck": .choices(["X", "기타 하나"]),
                "qSelect": .text("P")
            ]
        )
        XCTAssertEqual(valid.validate(against: formWithSchedule), [])

        let invalid = ApplicationSubmission(
            discordNickname: String(repeating: "가", count: 101),
            availableDays: [.mon, .mon],
            scheduleAgreed: false,
            answers: [
                "qText": .text(String(repeating: "a", count: 201)),
                "qArea": .text(String(repeating: "b", count: 2001)),
                "qRadio": .text(String(repeating: "c", count: 101)),
                "qCheck": .choices(["X", "기타1", "기타2"]),
                "qSelect": .text("허용안됨"),
                "unknown": .text("extra")
            ]
        )
        let issues = invalid.validate(against: formWithSchedule)
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .discordNickname, reason: .max)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .availableDays, reason: .invalidChoice)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .scheduleAgreed, reason: .empty)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answers, reason: .unknownQuestion)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answer(questionID: "qText"), reason: .max)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answer(questionID: "qArea"), reason: .max)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answer(questionID: "qRadio"), reason: .otherMax)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answer(questionID: "qCheck"), reason: .invalidChoice)))
        XCTAssertTrue(issues.contains(ApplicationValidationIssue(field: .answer(questionID: "qSelect"), reason: .invalidChoice)))

        let checkboxOtherTooLong = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.fri],
            scheduleAgreed: true,
            answers: [
                "qText": .text("ok"),
                "qArea": .text("ok"),
                "qRadio": .text("A"),
                "qCheck": .choices(["X", String(repeating: "z", count: 101)]),
                "qSelect": .text("Q")
            ]
        )
        XCTAssertEqual(
            checkboxOtherTooLong.validate(against: formWithSchedule),
            [ApplicationValidationIssue(field: .answer(questionID: "qCheck"), reason: .otherMax)]
        )

        let formWithoutSchedule = ApplicationForm(
            studyID: "2",
            title: "일정 미정",
            schedule: "   ",
            category: "SOFTWARE",
            summary: "요약"
        )
        let unexpectedAgreement = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.sun],
            scheduleAgreed: true
        )
        XCTAssertEqual(
            unexpectedAgreement.validate(against: formWithoutSchedule),
            [ApplicationValidationIssue(field: .scheduleAgreed, reason: .unexpected)]
        )
        let omittedAgreement = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.sun],
            scheduleAgreed: nil
        )
        XCTAssertEqual(omittedAgreement.validate(against: formWithoutSchedule), [])
        let falseAgreement = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.sun],
            scheduleAgreed: false
        )
        XCTAssertEqual(falseAgreement.validate(against: formWithoutSchedule), [])
    }

    func testJavaTrimSemanticsPreserveNBSPAndStripNUL() {
        let form = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "t", label: "텍스트", type: .text, required: true),
                ApplicationQuestion(id: "a", label: "장문", type: .textarea, required: true)
            ]
        )

        let nbspOnly = ApplicationSubmission(
            discordNickname: "\u{00A0}",
            availableDays: [.mon],
            answers: [
                "t": .text("\u{00A0}"),
                "a": .text("\u{00A0}")
            ]
        )
        XCTAssertEqual(nbspOnly.validate(against: form), [])

        let nulOnly = ApplicationSubmission(
            discordNickname: "\u{0000}\t",
            availableDays: [.mon],
            answers: [
                "t": .text("\u{0000}"),
                "a": .text("\u{0000} \n")
            ]
        )
        XCTAssertEqual(
            nulOnly.validate(against: form),
            [
                ApplicationValidationIssue(field: .discordNickname, reason: .empty),
                ApplicationValidationIssue(field: .answer(questionID: "t"), reason: .empty),
                ApplicationValidationIssue(field: .answer(questionID: "a"), reason: .empty)
            ]
        )
    }

    func testUTF16EqualityInValidationFingerprintAndPreservedAnswers() {
        let composed = "\u{00E9}" // é
        let decomposed = "e\u{0301}" // e + combining acute

        let form = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "r", label: "단일", type: .radio, required: true, options: [composed], allowOther: false),
                ApplicationQuestion(id: "c", label: "복수", type: .checkbox, required: true, options: [composed], allowOther: true)
            ]
        )

        let mismatchRadio = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.mon],
            answers: [
                "r": .text(decomposed),
                "c": .choices([composed, decomposed])
            ]
        )
        // Checkbox treats decomposed as one distinct "other" value alongside composed; radio rejects it.
        XCTAssertEqual(
            mismatchRadio.validate(against: form),
            [ApplicationValidationIssue(field: .answer(questionID: "r"), reason: .invalidChoice)]
        )

        let qComposedLabel = ApplicationQuestion(id: "q1", label: composed, type: .text, required: true)
        let qDecomposedLabel = ApplicationQuestion(id: "q1", label: decomposed, type: .text, required: true)
        XCTAssertNotEqual(qComposedLabel.fingerprint, qDecomposedLabel.fingerprint)

        let qComposedOption = ApplicationQuestion(id: "q2", label: "opt", type: .radio, required: true, options: [composed])
        let qDecomposedOption = ApplicationQuestion(id: "q2", label: "opt", type: .radio, required: true, options: [decomposed])
        XCTAssertNotEqual(qComposedOption.fingerprint, qDecomposedOption.fingerprint)

        let qComposedID = ApplicationQuestion(id: composed, label: "id", type: .text, required: true)
        let qDecomposedID = ApplicationQuestion(id: decomposed, label: "id", type: .text, required: true)
        XCTAssertNotEqual(qComposedID.fingerprint, qDecomposedID.fingerprint)

        let reloaded = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [qDecomposedLabel, qDecomposedOption, qDecomposedID]
        )
        let preserved = reloaded.preservedAnswers(
            from: [
                "q1": .text("keep?"),
                "q2": .text(composed),
                composed: .text("id-value")
            ],
            previousQuestions: [qComposedLabel, qComposedOption, qComposedID]
        )
        XCTAssertEqual(preserved, [:])
    }

    func testSelectRejectsAllowOtherEvenWhenFlagIsTrue() {
        let form = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                ApplicationQuestion(id: "s", label: "드롭다운", type: .select, required: true, options: ["A"], allowOther: true),
                ApplicationQuestion(id: "r", label: "라디오", type: .radio, required: true, options: ["A"], allowOther: true)
            ]
        )

        let submission = ApplicationSubmission(
            discordNickname: "홍길동",
            availableDays: [.mon],
            answers: [
                "s": .text("직접 입력"),
                "r": .text("직접 입력")
            ]
        )
        XCTAssertFalse(ApplicationQuestionType.select.supportsOther)
        XCTAssertTrue(ApplicationQuestionType.radio.supportsOther)
        XCTAssertTrue(ApplicationQuestionType.checkbox.supportsOther)
        XCTAssertEqual(
            submission.validate(against: form),
            [ApplicationValidationIssue(field: .answer(questionID: "s"), reason: .invalidChoice)]
        )
    }

    func testJavaIsBlankSemanticsForHasSchedule() {
        for nonBlank in ["\u{00A0}", "\u{2007}", "\u{202F}", "\u{0085}"] {
            let form = ApplicationForm(
                studyID: "1",
                title: "일정 있음",
                schedule: nonBlank,
                category: "SOFTWARE",
                summary: "요약"
            )
            XCTAssertTrue(form.hasSchedule)
            XCTAssertEqual(
                ApplicationSubmission(discordNickname: "홍길동", availableDays: [.mon], scheduleAgreed: nil)
                    .validate(against: form),
                [ApplicationValidationIssue(field: .scheduleAgreed, reason: .empty)]
            )
            XCTAssertEqual(
                ApplicationSubmission(discordNickname: "홍길동", availableDays: [.mon], scheduleAgreed: true)
                    .validate(against: form),
                []
            )
        }

        for blank in ["", " \t\n\r", "\u{3000}", "\u{000B}\u{000C}\u{001C}\u{001F}"] {
            let form = ApplicationForm(
                studyID: "1",
                title: "일정 없음",
                schedule: blank,
                category: "SOFTWARE",
                summary: "요약"
            )
            XCTAssertFalse(form.hasSchedule)
        }
    }

    func testCoexistingCanonicallyEquivalentQuestionIDsStayDistinct() {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let qComposed = ApplicationQuestion(id: composed, label: "NFC", type: .text, required: true)
        let qDecomposed = ApplicationQuestion(id: decomposed, label: "NFD", type: .text, required: true)
        let form = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [qComposed, qDecomposed]
        )

        let bothAnswers: ApplicationAnswerMap = [
            composed: .text("one"),
            decomposed: .text("two")
        ]
        XCTAssertEqual(
            ApplicationSubmission(discordNickname: "홍길동", availableDays: [.mon], answers: bothAnswers)
                .validate(against: form),
            []
        )

        let onlyComposed: ApplicationAnswerMap = [composed: .text("one")]
        XCTAssertEqual(
            ApplicationSubmission(discordNickname: "홍길동", availableDays: [.mon], answers: onlyComposed)
                .validate(against: form),
            [ApplicationValidationIssue(field: .answer(questionID: decomposed), reason: .empty)]
        )

        let reloaded = ApplicationForm(
            studyID: "1",
            title: "신청",
            category: "SOFTWARE",
            summary: "요약",
            questions: [
                qComposed,
                ApplicationQuestion(id: decomposed, label: "NFD changed", type: .text, required: true)
            ]
        )
        let preserved = reloaded.preservedAnswers(
            from: bothAnswers,
            previousQuestions: [qComposed, qDecomposed]
        )
        XCTAssertEqual(preserved, [composed: .text("one")])
        XCTAssertNil(preserved[decomposed])
    }

    func testFormAndQuestionMappingUseJavaBlankAndTrimSemantics() throws {
        let nbspForm = StudyApplicationFormResponseDTO(
            studyId: 1,
            title: "\u{00A0}",
            description: nil,
            schedule: nil,
            recruitDeadline: nil,
            category: "SOFTWARE",
            summary: "요약",
            detail: nil,
            questions: [
                ApplicationFormQuestionDTO(
                    id: "\u{00A0}",
                    label: "질문",
                    type: "TEXT",
                    required: false,
                    placeholder: nil,
                    description: nil,
                    options: nil,
                    allowOther: nil,
                    showInRoster: nil
                )
            ],
            locked: nil,
            lockReason: nil,
            questionVersion: nil
        )
        let mappedNBSP = try nbspForm.toDomain()
        XCTAssertEqual(mappedNBSP.title, "\u{00A0}")
        XCTAssertEqual(mappedNBSP.questions.first?.id, "\u{00A0}")

        let ideographicTitleForm = StudyApplicationFormResponseDTO(
            studyId: 1,
            title: "\u{3000}",
            description: nil,
            schedule: nil,
            recruitDeadline: nil,
            category: "SOFTWARE",
            summary: "요약",
            detail: nil,
            questions: [],
            locked: nil,
            lockReason: nil,
            questionVersion: nil
        )
        XCTAssertEqual(try ideographicTitleForm.toDomain().title, "\u{3000}")

        let nulTitleForm = StudyApplicationFormResponseDTO(
            studyId: 1,
            title: "\u{0000}\t",
            description: nil,
            schedule: nil,
            recruitDeadline: nil,
            category: "SOFTWARE",
            summary: "요약",
            detail: nil,
            questions: [],
            locked: nil,
            lockReason: nil,
            questionVersion: nil
        )
        XCTAssertThrowsError(try nulTitleForm.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }

        let blankQuestionID = ApplicationFormQuestionDTO(
            id: "\u{3000} ",
            label: "질문",
            type: "TEXT",
            required: false,
            placeholder: nil,
            description: nil,
            options: nil,
            allowOther: nil,
            showInRoster: nil
        )
        XCTAssertThrowsError(try blankQuestionID.toDomain()) { error in
            XCTAssertEqual(error as? StudyApplicationError, .invalidData)
        }
    }
}
