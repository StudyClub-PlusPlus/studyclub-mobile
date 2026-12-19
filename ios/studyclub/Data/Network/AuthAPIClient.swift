import Alamofire
import Foundation

final class AuthAPIClient: AuthRemoteAPI {
    private struct RemoteErrorPayload: Decodable {
        let errorCode: String?
        let errorMessage: String?
    }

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

    func unlinkDiscord(accessToken: String) async throws {
        let response = await session.request(AuthRouter.unlinkDiscord(accessToken: accessToken))
            .validate(statusCode: [204])
            .serializingData(emptyResponseCodes: [204])
            .response
        if case let .failure(error) = response.result {
            throw Self.classify(error, data: response.data)
        }
    }

    private func send<T: Decodable & Sendable>(_ router: AuthRouter, as type: T.Type) async throws -> T {
        let response = await session.request(router)
            .validate()
            .serializingDecodable(type)
            .response
        switch response.result {
        case let .success(value):
            return value
        case let .failure(error):
            throw Self.classify(error, data: response.data)
        }
    }

    /// Cancellation stays cancellation. Everything else becomes an `AuthRemoteError`.
    static func classify(_ error: Error, data: Data? = nil) -> Error {
        if error is CancellationError { return error }
        if let afError = error as? AFError {
            if afError.isExplicitlyCancelledError { return CancellationError() }
            if let status = afError.responseCode { return classify(status: status, data: data) }
            if let urlError = afError.underlyingError as? URLError { return classify(urlError) }
            return AuthRemoteError.server
        }
        if let urlError = error as? URLError { return classify(urlError) }
        return AuthRemoteError.server
    }

    static func classify(status: Int, data: Data? = nil) -> AuthRemoteError {
        switch status {
        case 401:
            return .unauthorized
        case 400, 422:
            return .badRequest
        case 409:
            if let data,
               let payload = try? JSONDecoder().decode(RemoteErrorPayload.self, from: data),
               payload.errorCode == "DISCORD_UNLINK_BLOCKED" {
                return .discordUnlinkBlocked
            }
            return .conflict
        default:
            return .server
        }
    }

    private static func classify(_ error: URLError) -> Error {
        error.code == .cancelled ? CancellationError() : AuthRemoteError.connection
    }
}
