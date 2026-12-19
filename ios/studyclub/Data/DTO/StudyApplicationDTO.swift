import Foundation

struct MyStudyApplicationResponseDTO: Decodable, Sendable {
    let applied: Bool
    let applicationId: Int?
    let submittedAt: String?
    let withdrawn: Bool
}

struct ApplicationFormQuestionDTO: Decodable, Sendable {
    let id: String
    let label: String?
    let type: String
    let required: Bool?
    let placeholder: String?
    let description: String?
    let options: [String]?
    let allowOther: Bool?
    let showInRoster: Bool?
}

struct StudyApplicationFormResponseDTO: Decodable, Sendable {
    let studyId: Int
    let title: String
    let description: String?
    let schedule: String?
    let recruitDeadline: String?
    let category: String
    let summary: String
    let detail: String?
    let questions: [ApplicationFormQuestionDTO]
    let locked: Bool?
    let lockReason: String?
    let questionVersion: String?
}

enum ApplicationAnswerValueDTO: Encodable, Equatable, Sendable {
    case text(String)
    case choices([String])

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .text(value):
            try container.encode(value)
        case let .choices(values):
            try container.encode(values)
        }
    }
}

struct SubmitStudyApplicationRequestDTO: Sendable {
    let discordNickname: String
    let availableDays: [String]
    let scheduleAgreed: Bool?
    let answers: [(key: String, value: ApplicationAnswerValueDTO)]
    let questionVersion: String?

    /// Serializes directly to UTF-8 JSON so canonically equivalent answer keys (e.g. NFC `"é"` and
    /// NFD `"e\u{0301}"`) are never collapsed by `JSONEncoder`'s internal `[String: ...]` container.
    func encodeJSONData() throws -> Data {
        let encoder = JSONEncoder()
        func appendField(_ name: String, _ valueData: Data, to output: inout Data, isFirst: inout Bool) throws {
            if !isFirst { output.append(0x2C) } // ,
            isFirst = false
            output.append(try encoder.encode(name))
            output.append(0x3A) // :
            output.append(valueData)
        }

        var output = Data([0x7B]) // {
        var isFirst = true

        try appendField("discordNickname", encoder.encode(discordNickname), to: &output, isFirst: &isFirst)
        try appendField("availableDays", encoder.encode(availableDays), to: &output, isFirst: &isFirst)
        if let scheduleAgreed {
            try appendField("scheduleAgreed", encoder.encode(scheduleAgreed), to: &output, isFirst: &isFirst)
        }

        var answersData = Data([0x7B]) // {
        var isFirstAnswer = true
        for (key, value) in answers {
            let encodedValue: Data = switch value {
            case let .text(text): try encoder.encode(text)
            case let .choices(choices): try encoder.encode(choices)
            }
            try appendField(key, encodedValue, to: &answersData, isFirst: &isFirstAnswer)
        }
        answersData.append(0x7D) // }
        try appendField("answers", answersData, to: &output, isFirst: &isFirst)

        if let questionVersion {
            try appendField("questionVersion", encoder.encode(questionVersion), to: &output, isFirst: &isFirst)
        }

        output.append(0x7D) // }
        return output
    }
}

struct StudyApplicationErrorPayloadDTO: Decodable, Sendable {
    let errorCode: String?
    let errorMessage: String?
}
