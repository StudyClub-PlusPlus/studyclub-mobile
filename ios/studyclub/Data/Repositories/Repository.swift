import Alamofire
import Foundation

struct Repository: RepositoryProtocol {
    private let client: StudyAPIClient
    private let authorization: DefaultAuthRepository?
    private let isListAPIEnabled: Bool
    private let isDetailAPIEnabled: Bool
    private let isMyStudiesAPIEnabled: Bool
    private let isSearchEnabled: Bool
    private let isStudyApplicationEnabled: @Sendable () -> Bool

    init(
        isListAPIEnabled: Bool = DevelopmentSettingsStore().isEnabled(FeatureFlag.studyListAPI.definition),
        isDetailAPIEnabled: Bool = DevelopmentSettingsStore().isEnabled(FeatureFlag.studyDetailAPI.definition),
        authorization: DefaultAuthRepository? = nil,
        isMyStudiesAPIEnabled: Bool = DevelopmentSettingsStore().isEnabled(FeatureFlag.myStudies.definition),
        isSearchEnabled: Bool = DevelopmentSettingsStore().isEnabled(FeatureFlag.studySearch.definition),
        isStudyApplicationEnabled: @escaping @Sendable () -> Bool = {
            DevelopmentSettingsStore().isEnabled(FeatureFlag.studyApplication.definition)
        },
        client: StudyAPIClient = StudyAPIClient()
    ) {
        self.client = client
        self.isListAPIEnabled = isListAPIEnabled
        self.isDetailAPIEnabled = isDetailAPIEnabled
        self.authorization = authorization
        self.isMyStudiesAPIEnabled = isMyStudiesAPIEnabled
        self.isSearchEnabled = isSearchEnabled
        self.isStudyApplicationEnabled = isStudyApplicationEnabled
    }

    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage {
        try Task.checkCancellation()
        guard isSearchEnabled else { throw RepositoryError.featureUnavailable }
        guard !query.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              offset >= 0, offset <= Int(Int32.max) else {
            throw RepositoryError.invalidData
        }
        do {
            let response = try await client.searchStudies(query: query, offset: offset, limit: 20)
            try Task.checkCancellation()
            try validatePage(response, expectedOffset: offset)
            return StudyPage(studies: response.items.map { $0.toDomain() },
                             totalCount: response.total,
                             offset: response.offset,
                             displayTimeZone: response.displayTimeZone)
        } catch {
            throw mapError(error)
        }
    }

    func fetchStudy(id: Study.ID) async throws -> StudyDetail {
        guard isDetailAPIEnabled else { throw RepositoryError.unavailable }
        do {
            let study = try await client.fetchStudy(id: id).toDomain()
            try Task.checkCancellation()
            try validateStudyID(study, expectedID: id)
            return study
        } catch {
            throw mapError(error)
        }
    }

    func fetchStudies(offset: Int) async throws -> StudyPage {
        guard isListAPIEnabled else { throw RepositoryError.featureUnavailable }
        let limit = 20
        do {
            guard offset >= 0, offset <= Int(Int32.max) else {
                throw RepositoryError.invalidData
            }
            let response = try await client.fetchStudies(offset: offset, limit: limit)
            try Task.checkCancellation()
            try validatePage(response, expectedOffset: offset)
            let studies = response.items.map { $0.toDomain() }
            return StudyPage(studies: studies,
                             totalCount: response.total,
                             offset: response.offset,
                             displayTimeZone: response.displayTimeZone)
        } catch {
            throw mapError(error)
        }
    }

    func fetchMyStudies() async throws -> [MyStudy] {
        try Task.checkCancellation()
        guard isMyStudiesAPIEnabled else { throw RepositoryError.featureUnavailable }
        guard let authorization else { throw RepositoryError.unauthorized }
        do {
            let response = try await authorization.withAuthorization { token in
                do {
                    return try await self.client.fetchMyStudies(accessToken: token)
                } catch RepositoryError.unauthorized {
                    // Reuse the auth actor's one-refresh and invalidation policy for HTTP 401.
                    throw AuthRemoteError.unauthorized
                } catch {
                    throw self.mapError(error)
                }
            }
            try Task.checkCancellation()
            return try response.toDomain()
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as AuthError {
            switch error {
            case .featureUnavailable: throw RepositoryError.featureUnavailable
            case .authenticationInvalid: throw RepositoryError.unauthorized
            default: throw RepositoryError.unavailable
            }
        } catch {
            throw mapError(error)
        }
    }

    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        let response = try await withApplicationAuthorization(studyID: studyID) { token in
            try await self.client.fetchMyApplicationStatus(studyID: studyID, accessToken: token)
        }
        return try mapApplicationResponse { try response.toDomain() }
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        try Task.checkCancellation()
        guard isStudyApplicationEnabled() else { throw StudyApplicationError.featureUnavailable }
        try StudyApplicationErrorMapper.validateStudyID(studyID)
        do {
            let response = try await client.fetchApplicationForm(studyID: studyID)
            try Task.checkCancellation()
            let form = try response.toDomain()
            guard form.studyID == studyID else { throw StudyApplicationError.invalidData }
            return form
        } catch {
            throw mapApplicationError(error)
        }
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        let body = submission.toDTO()
        try await withApplicationAuthorization(studyID: studyID) { token in
            try await self.client.submitApplication(studyID: studyID, accessToken: token, body: body)
        }
    }

    private func withApplicationAuthorization<Value: Sendable>(
        studyID: Study.ID,
        _ operation: @escaping @Sendable (String) async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        guard isStudyApplicationEnabled() else { throw StudyApplicationError.featureUnavailable }
        try StudyApplicationErrorMapper.validateStudyID(studyID)
        guard let authorization else { throw StudyApplicationError.unauthorized }
        do {
            let result = try await authorization.withAuthorization { token in
                try Task.checkCancellation()
                // Checked only before sending so an already-committed response (e.g. 201) is never masked.
                guard self.isStudyApplicationEnabled() else {
                    throw StudyApplicationError.featureUnavailable
                }
                do {
                    return try await operation(token)
                } catch StudyApplicationError.unauthorized {
                    // Block token refresh and session invalidation if the flag flipped OFF while in flight.
                    guard self.isStudyApplicationEnabled() else {
                        throw StudyApplicationError.featureUnavailable
                    }
                    throw AuthRemoteError.unauthorized
                } catch {
                    throw self.mapApplicationError(error)
                }
            }
            try Task.checkCancellation()
            return result
        } catch {
            throw mapApplicationError(error)
        }
    }

    private func mapApplicationResponse<Value>(_ transform: () throws -> Value) throws -> Value {
        do {
            return try transform()
        } catch {
            throw mapApplicationError(error)
        }
    }
}

extension Repository {
    func mapError(_ error: any Error) -> any Error {
        if error is CancellationError { return error }
        if let afError = error as? AFError {
            if afError.isExplicitlyCancelledError { return CancellationError() }
            if case let .sessionTaskFailed(underlying) = afError,
               let urlError = underlying as? URLError,
               urlError.code == .cancelled {
                return CancellationError()
            }
        }
        if let urlError = error as? URLError, urlError.code == .cancelled { return CancellationError() }
        if let repositoryError = error as? RepositoryError { return repositoryError }
        if let afError = error as? AFError {
            if afError.responseCode == 401 { return RepositoryError.unauthorized }
            if afError.responseCode == 403 { return RepositoryError.onboardingRequired }
            if afError.responseCode == 404 { return RepositoryError.notFound }
            if afError.underlyingError is DecodingError { return RepositoryError.invalidData }
        }
        if error is DecodingError { return RepositoryError.invalidData }
        return RepositoryError.unavailable
    }

    func validatePage(_ response: StudyListResponseDTO, expectedOffset: Int) throws {
        guard response.offset == expectedOffset else {
            throw RepositoryError.invalidData
        }
    }

    func validateStudyID(_ study: StudyDetail, expectedID: Study.ID) throws {
        guard study.id == expectedID else {
            throw RepositoryError.invalidData
        }
    }

    func mapApplicationError(_ error: any Error) -> any Error {
        if let authError = error as? AuthError {
            switch authError {
            case .featureUnavailable: return StudyApplicationError.featureUnavailable
            case .authenticationInvalid: return StudyApplicationError.unauthorized
            default: return StudyApplicationError.unavailable
            }
        }
        if let repositoryError = error as? RepositoryError {
            switch repositoryError {
            case .featureUnavailable: return StudyApplicationError.featureUnavailable
            case .unauthorized: return StudyApplicationError.unauthorized
            case .notFound: return StudyApplicationError.notFound
            case .invalidData: return StudyApplicationError.invalidData
            case .unavailable, .onboardingRequired: return StudyApplicationError.unavailable
            }
        }
        return StudyAPIClient.classifyApplicationError(error)
    }
}
