import Alamofire
import Foundation

final class AuthAPIClient: AuthRemoteAPI {
    private let session: Session

    init(session: Session = .default) {
        self.session = session
    }

    func socialLogin(_ authorization: SocialAuthorization) async throws -> AuthSessionDTO {
        try await send(AuthRouter.socialLogin(authorization), as: AuthSessionDTO.self)
    }

    func refresh(refreshToken: String) async throws -> String {
        try await send(AuthRouter.refresh(refreshToken: refreshToken), as: AccessTokenDTO.self).accessToken
    }

    func logout(refreshToken: String) async throws {
        do {
            _ = try await session.request(AuthRouter.logout(refreshToken: refreshToken))
                .validate(statusCode: [204])
                .serializingData(emptyResponseCodes: [204])
                .value
        } catch {
            throw Self.classify(error)
        }
    }

    func fetchAccount(accessToken: String) async throws -> AccountDTO {
        try await send(AuthRouter.me(accessToken: accessToken), as: AccountDTO.self)
    }

    func completeOnboarding(accessToken: String, registration: MemberRegistration) async throws -> AccountDTO {
        try await send(
            AuthRouter.onboarding(accessToken: accessToken, body: OnboardingRequestDTO(registration)),
            as: AccountDTO.self
        )
    }

    private func send<T: Decodable & Sendable>(_ router: AuthRouter, as type: T.Type) async throws -> T {
        do {
            return try await session.request(router).validate().serializingDecodable(type).value
        } catch {
            throw Self.classify(error)
        }
    }

    /// Cancellation stays cancellation. Everything else becomes an `AuthRemoteError`.
    static func classify(_ error: Error) -> Error {
        if error is CancellationError { return error }
        if let afError = error as? AFError {
            if afError.isExplicitlyCancelledError { return CancellationError() }
            if let status = afError.responseCode { return classify(status: status) }
            if let urlError = afError.underlyingError as? URLError { return classify(urlError) }
            return AuthRemoteError.server
        }
        if let urlError = error as? URLError { return classify(urlError) }
        return AuthRemoteError.server
    }

    static func classify(status: Int) -> AuthRemoteError {
        switch status {
        case 401: .unauthorized
        case 400, 422: .badRequest
        case 409: .conflict
        default: .server
        }
    }

    private static func classify(_ error: URLError) -> Error {
        error.code == .cancelled ? CancellationError() : AuthRemoteError.connection
    }
}
