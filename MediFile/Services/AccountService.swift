import Foundation
import FirebaseCore
import FirebaseAuth

/// MediFile keeps only the device-protected account identifier. Firebase owns token rotation.
struct AccountCredential: Codable {
    let localId: String
    let project: String
}

enum AccessError: Error {
    case configuration, rejected, throttled, storage, unavailable, network, existingAccount, weakPassword, invalidEmail
}

protocol AccountService {
    var project: String? { get }
    func authenticate(email: String, password: String, registering: Bool) async throws -> AccountCredential
    func signOut() throws
}

struct FirebaseAccountService: AccountService {
    // AccessModel is created before the application delegate finishes launching.
    var project: String? { FirebaseApp.app()?.options.projectID }

    func authenticate(email: String, password: String, registering: Bool) async throws -> AccountCredential {
        guard let project else { throw AccessError.configuration }
        do {
            let auth = Auth.auth()
            let result: AuthDataResult
            if registering {
                result = try await auth.createUser(withEmail: email, password: password)
            } else {
                result = try await auth.signIn(withEmail: email, password: password)
            }
            return AccountCredential(localId: result.user.uid, project: project)
        } catch {
            throw Self.authenticationError(error as NSError)
        }
    }

    /// Firebase may wrap a missing backend configuration in an internal SDK error.
    static func authenticationError(_ error: NSError) -> AccessError {
        var current: NSError? = error
        for _ in 0..<5 {
            guard let cause = current else { break }
            if cause.localizedDescription.contains("CONFIGURATION_NOT_FOUND") ||
                cause.userInfo.values.contains(where: { value in
                    if let message = value as? String { return message.contains("CONFIGURATION_NOT_FOUND") }
                    return (value as? [String: Any])?["message"] as? String == "CONFIGURATION_NOT_FOUND"
                }) {
                return .configuration
            }
            current = cause.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        switch AuthErrorCode(rawValue: error.code) {
        case .operationNotAllowed, .invalidAPIKey, .appNotAuthorized: return .configuration
        case .emailAlreadyInUse: return .existingAccount
        case .weakPassword: return .weakPassword
        case .invalidEmail: return .invalidEmail
        case .networkError: return .network
        case .tooManyRequests: return .throttled
        default: return .rejected
        }
    }

    func signOut() throws {
        if FirebaseApp.app() != nil { try Auth.auth().signOut() }
    }
}
