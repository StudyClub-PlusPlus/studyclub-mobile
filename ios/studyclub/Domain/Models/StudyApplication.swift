import Foundation

enum ApplicationQuestionType: String, Equatable, Hashable, Sendable, CaseIterable {
    case text = "TEXT"
    case textarea = "TEXTAREA"
    case radio = "RADIO"
    case checkbox = "CHECKBOX"
    case select = "SELECT"

    /// Mirrors backend `ApplicationFormQuestionType.supportsOther()`.
    var supportsOther: Bool {
        switch self {
        case .radio, .checkbox: true
        case .text, .textarea, .select: false
        }
    }
}

enum ApplicationDay: String, Equatable, Hashable, Sendable, CaseIterable {
    case mon
    case tue
    case wed
    case thu
    case fri
    case sat
    case sun
}

struct ApplicationQuestionFingerprint: Equatable, Hashable, Sendable {
    let id: String
    let label: String
    let type: ApplicationQuestionType
    let required: Bool
    let options: [String]
    let allowOther: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id.utf16Equals(rhs.id)
            && lhs.label.utf16Equals(rhs.label)
            && lhs.type == rhs.type
            && lhs.required == rhs.required
            && lhs.options.count == rhs.options.count
            && zip(lhs.options, rhs.options).allSatisfy { $0.utf16Equals($1) }
            && lhs.allowOther == rhs.allowOther
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(Array(id.utf16))
        hasher.combine(Array(label.utf16))
        hasher.combine(type)
        hasher.combine(required)
        hasher.combine(options.count)
        for option in options {
            hasher.combine(Array(option.utf16))
        }
        hasher.combine(allowOther)
    }
}

struct ApplicationQuestion: Equatable, Hashable, Sendable, Identifiable {
    let id: String
    let label: String
    let type: ApplicationQuestionType
    let required: Bool
    let placeholder: String?
    let description: String?
    let options: [String]
    let allowOther: Bool
    let showInRoster: Bool

    init(
        id: String,
        label: String,
        type: ApplicationQuestionType,
        required: Bool,
        placeholder: String? = nil,
        description: String? = nil,
        options: [String] = [],
        allowOther: Bool = false,
        showInRoster: Bool = false
    ) {
        self.id = id
        self.label = label
        self.type = type
        self.required = required
        self.placeholder = placeholder
        self.description = description
        self.options = options
        self.allowOther = allowOther
        self.showInRoster = showInRoster
    }

    /// Mirrors backend `ApplicationQuestionVersion` (`[id, label, type, required, options, allowOther]`).
    var fingerprint: ApplicationQuestionFingerprint {
        ApplicationQuestionFingerprint(
            id: id,
            label: label,
            type: type,
            required: required,
            options: options,
            allowOther: allowOther
        )
    }
}

enum ApplicationAnswerValue: Equatable, Sendable {
    case text(String)
    case choices([String])
}

struct ApplicationAnswerMap: Equatable, Sendable, ExpressibleByDictionaryLiteral {
    struct Entry: Equatable, Sendable {
        let key: String
        let value: ApplicationAnswerValue

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.key.utf16Equals(rhs.key) && lhs.value == rhs.value
        }
    }

    private var entries: [UTF16StringKey: Entry] = [:]
    private var orderedKeys: [UTF16StringKey] = []

    init() {}

    init(dictionaryLiteral elements: (String, ApplicationAnswerValue)...) {
        for (key, value) in elements {
            self[key] = value
        }
    }

    subscript(key: String) -> ApplicationAnswerValue? {
        get { entries[UTF16StringKey(key)]?.value }
        set {
            let utf16Key = UTF16StringKey(key)
            if let newValue {
                if entries[utf16Key] == nil {
                    orderedKeys.append(utf16Key)
                }
                entries[utf16Key] = Entry(key: key, value: newValue)
            } else {
                entries.removeValue(forKey: utf16Key)
                orderedKeys.removeAll { $0 == utf16Key }
            }
        }
    }

    var isEmpty: Bool { entries.isEmpty }
    var count: Int { entries.count }
    var orderedEntries: [Entry] { orderedKeys.compactMap { entries[$0] } }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.entries == rhs.entries
    }
}

struct ApplicationForm: Equatable, Sendable {
    let studyID: Study.ID
    let title: String
    let description: String?
    let schedule: String?
    let recruitDeadline: Date?
    let category: String
    let summary: String
    let detail: String?
    let questions: [ApplicationQuestion]
    let locked: Bool?
    let lockReason: String?
    let questionVersion: String?

    init(
        studyID: Study.ID,
        title: String,
        description: String? = nil,
        schedule: String? = nil,
        recruitDeadline: Date? = nil,
        category: String,
        summary: String,
        detail: String? = nil,
        questions: [ApplicationQuestion] = [],
        locked: Bool? = nil,
        lockReason: String? = nil,
        questionVersion: String? = nil
    ) {
        self.studyID = studyID
        self.title = title
        self.description = description
        self.schedule = schedule
        self.recruitDeadline = recruitDeadline
        self.category = category
        self.summary = summary
        self.detail = detail
        self.questions = questions
        self.locked = locked
        self.lockReason = lockReason
        self.questionVersion = questionVersion
    }

    var hasSchedule: Bool {
        guard let schedule else { return false }
        return !schedule.javaIsBlank
    }

    /// Keeps answers only for questions whose `id` and `fingerprint` match across a form reload (UTF-16 equality).
    func preservedAnswers(
        from previousAnswers: ApplicationAnswerMap,
        previousQuestions: [ApplicationQuestion]
    ) -> ApplicationAnswerMap {
        let previousByID = Dictionary(
            previousQuestions.map { (UTF16StringKey($0.id), $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        var preserved = ApplicationAnswerMap()
        for question in questions {
            let key = UTF16StringKey(question.id)
            guard let previousQuestion = previousByID[key],
                  previousQuestion.fingerprint == question.fingerprint,
                  let answer = previousAnswers[question.id] else {
                continue
            }
            preserved[question.id] = answer
        }
        return preserved
    }
}

enum ApplicationValidationField: Hashable, Sendable {
    case discordNickname
    case availableDays
    case scheduleAgreed
    case answers
    case answer(questionID: String)
}

enum ApplicationValidationReason: String, Equatable, Sendable {
    case empty
    case max
    case invalidChoice = "enum"
    case otherEmpty = "other-empty"
    case otherMax = "other-max"
    case unexpected
    case unknownQuestion = "unknown-question"
    case typeMismatch = "type"
}

struct ApplicationValidationIssue: Equatable, Sendable {
    let field: ApplicationValidationField
    let reason: ApplicationValidationReason

    var fieldKey: String {
        switch field {
        case .discordNickname: "discordNickname"
        case .availableDays: "availableDays"
        case .scheduleAgreed: "scheduleAgreed"
        case .answers: "answers"
        case let .answer(questionID): "answers.\(questionID)"
        }
    }
}

struct ApplicationSubmission: Equatable, Sendable {
    let discordNickname: String
    let availableDays: [ApplicationDay]
    let scheduleAgreed: Bool?
    let answers: ApplicationAnswerMap
    let questionVersion: String?

    init(
        discordNickname: String,
        availableDays: [ApplicationDay],
        scheduleAgreed: Bool? = nil,
        answers: ApplicationAnswerMap = ApplicationAnswerMap(),
        questionVersion: String? = nil
    ) {
        self.discordNickname = discordNickname
        self.availableDays = availableDays
        self.scheduleAgreed = scheduleAgreed
        self.answers = answers
        self.questionVersion = questionVersion
    }

    /// Validates client inputs against backend `StudyApplicationAnswer` rules.
    /// String lengths use `utf16.count` to match Java `String.length()`.
    func validate(against form: ApplicationForm) -> [ApplicationValidationIssue] {
        var issues: [ApplicationValidationIssue] = []

        let nickname = Self.singleLine(discordNickname)
        if nickname.isEmpty {
            issues.append(ApplicationValidationIssue(field: .discordNickname, reason: .empty))
        } else if nickname.utf16.count > 100 {
            issues.append(ApplicationValidationIssue(field: .discordNickname, reason: .max))
        }

        if availableDays.isEmpty {
            issues.append(ApplicationValidationIssue(field: .availableDays, reason: .empty))
        } else if availableDays.count > ApplicationDay.allCases.count {
            issues.append(ApplicationValidationIssue(field: .availableDays, reason: .max))
        } else if Set(availableDays).count != availableDays.count {
            issues.append(ApplicationValidationIssue(field: .availableDays, reason: .invalidChoice))
        }

        if form.hasSchedule {
            if scheduleAgreed != true {
                issues.append(ApplicationValidationIssue(field: .scheduleAgreed, reason: .empty))
            }
        } else if scheduleAgreed == true {
            issues.append(ApplicationValidationIssue(field: .scheduleAgreed, reason: .unexpected))
        }

        let knownIDs = Set(form.questions.map { UTF16StringKey($0.id) })
        if !answers.orderedEntries.allSatisfy({ knownIDs.contains(UTF16StringKey($0.key)) }) {
            issues.append(ApplicationValidationIssue(field: .answers, reason: .unknownQuestion))
        }

        for question in form.questions {
            if let reason = Self.validateAnswer(answers[question.id], for: question) {
                issues.append(ApplicationValidationIssue(field: .answer(questionID: question.id), reason: reason))
            }
        }

        return issues
    }

    private static func validateAnswer(
        _ value: ApplicationAnswerValue?,
        for question: ApplicationQuestion
    ) -> ApplicationValidationReason? {
        switch question.type {
        case .text:
            validateText(value, required: question.required, maxLength: 200, multiline: false)
        case .textarea:
            validateText(value, required: question.required, maxLength: 2000, multiline: true)
        case .radio, .select:
            validateSingleChoice(value, for: question)
        case .checkbox:
            validateMultipleChoice(value, for: question)
        }
    }

    private static func validateText(
        _ value: ApplicationAnswerValue?,
        required: Bool,
        maxLength: Int,
        multiline: Bool
    ) -> ApplicationValidationReason? {
        guard let value else {
            return required ? .empty : nil
        }
        guard case let .text(raw) = value else {
            return .typeMismatch
        }
        let normalized = multiline ? raw.javaTrimmed() : singleLine(raw)
        if normalized.isEmpty {
            return required ? .empty : nil
        }
        if normalized.utf16.count > maxLength {
            return .max
        }
        return nil
    }

    private static func validateSingleChoice(
        _ value: ApplicationAnswerValue?,
        for question: ApplicationQuestion
    ) -> ApplicationValidationReason? {
        guard let value else {
            return question.required ? .empty : nil
        }
        guard case let .text(raw) = value else {
            return .typeMismatch
        }
        let normalized = singleLine(raw)
        if normalized.isEmpty {
            return question.required ? .empty : nil
        }
        if question.options.contains(where: { $0.utf16Equals(normalized) }) {
            return nil
        }
        guard question.type.supportsOther && question.allowOther else {
            return .invalidChoice
        }
        if normalized.utf16.count > 100 {
            return .otherMax
        }
        return nil
    }

    private static func validateMultipleChoice(
        _ value: ApplicationAnswerValue?,
        for question: ApplicationQuestion
    ) -> ApplicationValidationReason? {
        guard let value else {
            return question.required ? .empty : nil
        }
        guard case let .choices(rawValues) = value else {
            return .typeMismatch
        }
        let allowsOther = question.type.supportsOther && question.allowOther
        var normalized: [String] = []
        normalized.reserveCapacity(rawValues.count)
        for raw in rawValues {
            let choice = singleLine(raw)
            if choice.isEmpty {
                return allowsOther ? .otherEmpty : .invalidChoice
            }
            normalized.append(choice)
        }
        if normalized.isEmpty {
            return question.required ? .empty : nil
        }
        if Set(normalized.map(UTF16StringKey.init)).count != normalized.count {
            return .invalidChoice
        }
        let others = normalized.filter { choice in
            !question.options.contains(where: { $0.utf16Equals(choice) })
        }
        if !others.isEmpty && !allowsOther {
            return .invalidChoice
        }
        if others.count > 1 {
            return .invalidChoice
        }
        if let other = others.first, other.utf16.count > 100 {
            return .otherMax
        }
        return nil
    }

    private static func singleLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: #"[\r\n\t]+"#, with: " ", options: .regularExpression)
            .javaTrimmed()
    }
}

private struct UTF16StringKey: Hashable {
    let units: [UTF16.CodeUnit]

    init(_ string: String) {
        units = Array(string.utf16)
    }
}

extension String {
    /// Matches Java `String.trim()` by stripping only leading/trailing UTF-16 code units `<= 0x0020`.
    func javaTrimmed() -> String {
        let units = Array(utf16)
        var start = 0
        var end = units.count
        while start < end, units[start] <= 0x0020 {
            start += 1
        }
        while end > start, units[end - 1] <= 0x0020 {
            end -= 1
        }
        guard start > 0 || end < units.count else { return self }
        return String(decoding: units[start..<end], as: UTF16.self)
    }

    /// Matches Java `String.isBlank()` / `Character.isWhitespace(int)`.
    /// Unlike Swift `whitespacesAndNewlines`, NBSP (`U+00A0`), figure space (`U+2007`),
    /// narrow NBSP (`U+202F`), and `U+0085` are not blank.
    var javaIsBlank: Bool {
        unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x0009...0x000D, 0x001C...0x001F:
                return true
            case 0x00A0, 0x2007, 0x202F:
                return false
            default:
                switch scalar.properties.generalCategory {
                case .spaceSeparator, .lineSeparator, .paragraphSeparator:
                    return true
                default:
                    return false
                }
            }
        }
    }

    /// Matches Java `String.equals()` without Swift Unicode canonical equivalence folding.
    func utf16Equals(_ other: String) -> Bool {
        utf16.elementsEqual(other.utf16)
    }
}

struct MyApplicationStatus: Equatable, Sendable {
    let applied: Bool
    let applicationID: String?
    let submittedAt: Date?
    let withdrawn: Bool
}

enum StudyApplicationError: Error, Equatable, Sendable {
    enum ConflictReason: Equatable, Sendable {
        case alreadyApplied
        case alreadyParticipating
        case capacityFull
        case recruitmentClosed
        case unknown(String?)
    }

    case featureUnavailable
    case invalidInput(field: String?, reason: String?)
    case unauthorized
    case discordLinkRequired
    case notFound
    case studyWithdrawn
    case formChanged
    case conflict(ConflictReason)
    case invalidData
    case unavailable
}
