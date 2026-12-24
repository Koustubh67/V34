import Foundation
import FirebaseAuth

struct AuthSession: Sendable {
    let uid: String
    let isNewUser: Bool
}

protocol AuthServicing: AnyObject {
    var currentUID: String? { get }
    func signInSilently() async throws -> AuthSession
    /// A fresh Firebase ID token, proving to the advisor service that this is a real app user.
    func idToken() async throws -> String
}

/// Zero-login auth: silently creates (or restores) a device-bound anonymous Firebase user.
/// Firebase keeps the session in the keychain, so later launches work offline.
final class AuthService: AuthServicing {
    var currentUID: String? { Auth.auth().currentUser?.uid }

    func idToken() async throws -> String {
        if Auth.auth().currentUser == nil { _ = try await signInSilently() }
        guard let user = Auth.auth().currentUser else { throw URLError(.userAuthenticationRequired) }
        return try await user.getIDToken()
    }

    func signInSilently() async throws -> AuthSession {
        if let user = Auth.auth().currentUser {
            return AuthSession(uid: user.uid, isNewUser: false)
        }
        let result = try await Auth.auth().signInAnonymously()
        return AuthSession(uid: result.user.uid, isNewUser: result.additionalUserInfo?.isNewUser ?? true)
    }
}
