import Alamofire
import Foundation

final class StudyAPIClient: Sendable {
    private let session: Session

    init(session: Session = .default) {
        self.session = session
    }

    func searchStudies(query: StudySearchQuery, offset: Int, limit: Int) async throws -> StudyListResponseDTO {
        try Task.checkCancellation()
        return try await AF.request(
            StudyRouter.searchStudies(
                query: query,
                offset: offset,
                limit: limit,
                timeZone: TimeZone.current.identifier
            )
        )
        .validate()
        .serializingDecodable(StudyListResponseDTO.self)
        .value
    }

    func fetchStudies(offset: Int, limit: Int) async throws -> StudyListResponseDTO {
        try await AF.request(
            StudyRouter.studies(
                offset: offset,
                limit: limit,
                timeZone: TimeZone.current.identifier
            )
        )
        .validate()
        .serializingDecodable(StudyListResponseDTO.self)
        .value
    }

    func fetchStudy(id: Study.ID) async throws -> StudyDetailDTO {
        try await AF.request(
            StudyRouter.study(
                id: id,
                timeZone: TimeZone.current.identifier
            )
        )
        .validate()
        .serializingDecodable(StudyDetailDTO.self)
        .value
    }

    func fetchMyStudies(accessToken: String) async throws -> MyStudyListResponseDTO {
        try Task.checkCancellation()
        return try await AF.request(StudyRouter.myStudies(accessToken: accessToken))
            .validate()
            .serializingDecodable(MyStudyListResponseDTO.self)
            .value
    }

    func fetchMyApplicationStatus(
        studyID: Study.ID,
        accessToken: String
    ) async throws -> MyStudyApplicationResponseDTO {
        try Task.checkCancellation()
        return try await sendApplication(
            StudyRouter.myApplicationStatus(studyID: studyID, accessToken: accessToken),
            as: MyStudyApplicationResponseDTO.self
        )
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> StudyApplicationFormResponseDTO {
        try Task.checkCancellation()
        return try await sendApplication(
            StudyRouter.applicationForm(studyID: studyID),
            as: StudyApplicationFormResponseDTO.self
        )
    }

    func submitApplication(
        studyID: Study.ID,
        accessToken: String,
        body: SubmitStudyApplicationRequestDTO
    ) async throws {
        try Task.checkCancellation()
        let response = await session.request(
            StudyRouter.submitApplication(studyID: studyID, accessToken: accessToken, body: body)
        )
        .validate(statusCode: [201])
        .serializingData(emptyResponseCodes: [201])
        .response
        if case let .failure(error) = response.result {
            throw Self.classifyApplicationError(error, data: response.data)
        }
    }

    private func sendApplication<T: Decodable & Sendable>(
        _ router: StudyRouter,
        as type: T.Type
    ) async throws -> T {
        let response = await session.request(router)
            .validate()
            .serializingDecodable(type)
            .response
        switch response.result {
        case let .success(value):
            return value
        case let .failure(error):
            throw Self.classifyApplicationError(error, data: response.data)
        }
    }

    static func classifyApplicationError(_ error: any Error, data: Data? = nil) -> any Error {
        if error is CancellationError { return error }
        if let applicationError = error as? StudyApplicationError { return applicationError }
        if let afError = error as? AFError {
            if afError.isExplicitlyCancelledError { return CancellationError() }
            if case let .sessionTaskFailed(underlying) = afError,
               let urlError = underlying as? URLError,
               urlError.code == .cancelled {
                return CancellationError()
            }
            if let applicationError = afError.underlyingError as? StudyApplicationError {
                return applicationError
            }
            if let cancellation = afError.underlyingError as? CancellationError {
                return cancellation
            }
            if let status = afError.responseCode {
                return StudyApplicationErrorMapper.mapHTTP(status: status, data: data)
            }
            if afError.underlyingError is DecodingError {
                return StudyApplicationError.invalidData
            }
            return StudyApplicationError.unavailable
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return CancellationError()
        }
        if error is DecodingError {
            return StudyApplicationError.invalidData
        }
        return StudyApplicationError.unavailable
    }
}
