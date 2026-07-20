import Foundation
import LocalAuthentication

struct AuthenticationService {
    func authenticate() async throws -> LAContext {
        let context = LAContext()
        context.localizedCancelTitle = "Keep Locked"
        context.touchIDAuthenticationAllowableReuseDuration = 0
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? AuthenticationError.unavailable
        }
        try await withCheckedThrowingContinuation { continuation in
            context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock encrypted clipboard history"
            ) { success, error in
                if success { continuation.resume() }
                else { continuation.resume(throwing: error ?? AuthenticationError.failed) }
            }
        }
        return context
    }
}

private enum AuthenticationError: LocalizedError {
    case unavailable, failed
    var errorDescription: String? {
        self == .unavailable ? "Local authentication is unavailable." : "Authentication failed."
    }
}
