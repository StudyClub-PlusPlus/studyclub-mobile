import Foundation

extension MyStudyApplicationResponseDTO {
    func toDomain() throws -> MyApplicationStatus {
        if let applicationId, applicationId <= 0 {
            throw StudyApplicationError.invalidData
        }
        let parsedSubmittedAt: Date?
        do {
            parsedSubmittedAt = try StudyDateParser.parse(submittedAt)
        } catch {
            throw StudyApplicationError.invalidData
        }
        return MyApplicationStatus(
            applied: applied,
            applicationID: applicationId.map(String.init),
            submittedAt: parsedSubmittedAt,
            withdrawn: withdrawn
        )
    }
}

extension ApplicationFormQuestionDTO {
    func toDomain() throws -> ApplicationQuestion {
        // Matches backend `ApplicationFormQuestionReader` (`question.id().isBlank()`).
        guard !id.javaIsBlank,
              let questionType = ApplicationQuestionType(rawValue: type) else {
            throw StudyApplicationError.invalidData
        }
        return ApplicationQuestion(
            id: id,
            label: label ?? "",
            type: questionType,
            required: required ?? false,
            placeholder: placeholder,
            description: description,
            options: options ?? [],
            allowOther: allowOther ?? false,
            showInRoster: showInRoster ?? false
        )
    }
}

extension StudyApplicationFormResponseDTO {
    func toDomain() throws -> ApplicationForm {
        // Matches backend `StudyApplicationFormService` (`normalizeOptionalSingleLine` uses Java `trim()`).
        guard studyId > 0,
              !title.javaTrimmed().isEmpty else {
            throw StudyApplicationError.invalidData
        }
        let parsedDeadline: Date?
        do {
            parsedDeadline = try StudyDateParser.parse(recruitDeadline)
        } catch {
            throw StudyApplicationError.invalidData
        }
        return ApplicationForm(
            studyID: String(studyId),
            title: title,
            description: description,
            schedule: schedule,
            recruitDeadline: parsedDeadline,
            category: category,
            summary: summary,
            detail: detail,
            questions: try questions.map { try $0.toDomain() },
            locked: locked,
            lockReason: lockReason,
            questionVersion: questionVersion
        )
    }
}

extension ApplicationSubmission {
    func toDTO() -> SubmitStudyApplicationRequestDTO {
        SubmitStudyApplicationRequestDTO(
            discordNickname: discordNickname,
            availableDays: availableDays.map(\.rawValue),
            scheduleAgreed: scheduleAgreed,
            answers: answers.orderedEntries.map { entry in
                let dtoValue: ApplicationAnswerValueDTO = switch entry.value {
                case let .text(text): .text(text)
                case let .choices(choices): .choices(choices)
                }
                return (key: entry.key, value: dtoValue)
            },
            questionVersion: questionVersion
        )
    }
}

enum StudyApplicationErrorMapper {
    static func validateStudyID(_ studyID: Study.ID) throws {
        guard let parsed = Int64(studyID), parsed > 0, String(parsed) == studyID else {
            throw StudyApplicationError.invalidData
        }
    }

    static func mapHTTP(status: Int, data: Data?) -> StudyApplicationError {
        let payload = data.flatMap { try? JSONDecoder().decode(StudyApplicationErrorPayloadDTO.self, from: $0) }
        switch status {
        case 400:
            let (field, reason) = parseInvalidInput(payload?.errorMessage)
            return .invalidInput(field: field, reason: reason)
        case 401:
            return .unauthorized
        case 403:
            if (payload?.errorCode == nil || payload?.errorCode == "FORBIDDEN"),
               payload?.errorMessage?.contains("디스코드 연동") == true {
                return .discordLinkRequired
            }
            return .unavailable
        case 404:
            return .notFound
        case 409:
            return mapConflict(payload)
        default:
            return .unavailable
        }
    }

    private static func mapConflict(_ payload: StudyApplicationErrorPayloadDTO?) -> StudyApplicationError {
        switch payload?.errorCode {
        case "STUDY_WITHDRAWN":
            return .studyWithdrawn
        case "APPLICATION_FORM_CHANGED":
            return .formChanged
        case "CONFLICT", nil:
            switch payload?.errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines) {
            case "이미 신청한 스터디입니다.":
                return .conflict(.alreadyApplied)
            case "이미 참여 중인 스터디입니다.":
                return .conflict(.alreadyParticipating)
            case "정원이 가득 찼습니다.":
                return .conflict(.capacityFull)
            case "모집이 마감되었습니다.":
                return .conflict(.recruitmentClosed)
            default:
                return .conflict(.unknown(payload?.errorMessage))
            }
        default:
            return .conflict(.unknown(payload?.errorMessage ?? payload?.errorCode))
        }
    }

    private static let answersPrefixUTF16 = Array("answers.".utf16)

    private static func parseInvalidInput(_ message: String?) -> (field: String?, reason: String?) {
        guard let trimmed = message?.javaTrimmed(),
              !trimmed.isEmpty else {
            return (nil, nil)
        }
        // Backend `StudyApplicationAnswer.invalid(field, reason)` emits single-token reasons without `": "`,
        // while `answers.<id>` may contain `": "`, so split on the last delimiter.
        guard let separatorRange = trimmed.range(of: ": ", options: .backwards) else {
            return (nil, trimmed)
        }
        let rawField = String(trimmed[..<separatorRange.lowerBound])
        // Match `answers.` by UTF-16 code units so IDs starting with combining scalars (e.g. `"\u{0301}track "`)
        // are not merged with `.` into a single Swift Character, and preserve trailing spaces in question IDs.
        let field = rawField.utf16.starts(with: answersPrefixUTF16) ? rawField : rawField.javaTrimmed()
        let reason = String(trimmed[separatorRange.upperBound...]).javaTrimmed()
        return (field.isEmpty ? nil : field, reason.isEmpty ? nil : reason)
    }
}
