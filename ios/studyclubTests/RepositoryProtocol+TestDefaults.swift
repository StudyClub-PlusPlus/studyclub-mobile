import Foundation
@testable import studyclub

extension RepositoryProtocol {
    func fetchMyApplicationStatus(studyID: Study.ID) async throws -> MyApplicationStatus {
        throw StudyApplicationError.unavailable
    }

    func fetchApplicationForm(studyID: Study.ID) async throws -> ApplicationForm {
        throw StudyApplicationError.unavailable
    }

    func submitApplication(studyID: Study.ID, submission: ApplicationSubmission) async throws {
        throw StudyApplicationError.unavailable
    }
}
