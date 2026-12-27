import Combine
import Foundation

@MainActor
final class AuthModel: ObservableObject {
    private struct SessionRefresh {
        let id: UUID
        let userID: UUID
        let refreshToken: String
        let task: Task<SupabaseSession, Error>
    }

    @Published private(set) var session: SupabaseSession?
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?

    private let client = SupabaseClient()
    private var recoverySession: SupabaseSession?
    private var sessionRefresh: SessionRefresh?

    init() {
        session = client?.loadSession()
    }

    var isConfigured: Bool { client != nil }

    func createAccount(email: String, password: String, username: String, displayName: String) async {
        guard let client else {
            errorMessage = SupabaseClientError.notConfigured.localizedDescription
            return
        }
        isWorking = true
        errorMessage = nil
        infoMessage = nil
        defer { isWorking = false }

        do {
            if let newSession = try await client.signUp(
                email: email,
                password: password,
                username: username,
                displayName: displayName
            ) {
                try client.saveSession(newSession)
                session = newSession
            } else {
                infoMessage = "Check your email to confirm your account, then sign in."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signIn(email: String, password: String) async {
        guard let client else {
            errorMessage = SupabaseClientError.notConfigured.localizedDescription
            return
        }
        isWorking = true
        errorMessage = nil
        infoMessage = nil
        defer { isWorking = false }

        do {
            let newSession = try await client.signIn(email: email, password: password)
            try client.saveSession(newSession)
            session = newSession
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendPasswordRecovery(email: String) async -> Bool {
        guard let client else {
            errorMessage = SupabaseClientError.notConfigured.localizedDescription
            return false
        }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await client.requestPasswordReset(email: email)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func verifyPasswordRecovery(email: String, code: String) async -> Bool {
        guard let client else {
            errorMessage = SupabaseClientError.notConfigured.localizedDescription
            return false
        }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            recoverySession = try await client.verifyRecoveryCode(email: email, code: code)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func changeRecoveredPassword(_ password: String) async -> Bool {
        guard let client, let recoverySession else {
            errorMessage = "Request a new recovery email and enter its code first."
            return false
        }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await client.updatePassword(password, session: recoverySession)
            try client.saveSession(recoverySession)
            session = recoverySession
            self.recoverySession = nil
            infoMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restoreSessionIfNeeded() async {
        _ = await validSession()
    }

    func validSession() async -> SupabaseSession? {
        guard let client, let current = session else { return nil }
        guard current.expiresAt.timeIntervalSinceNow < 60 else { return current }

        let refresh: SessionRefresh
        if let existing = sessionRefresh,
           existing.userID == current.user.id,
           existing.refreshToken == current.refreshToken {
            refresh = existing
        } else {
            refresh = SessionRefresh(
                id: UUID(),
                userID: current.user.id,
                refreshToken: current.refreshToken,
                task: Task { try await client.refresh(current) }
            )
            sessionRefresh = refresh
        }

        do {
            let renewed = try await refresh.task.value
            guard let active = session, active.user.id == current.user.id else {
                clearRefresh(ifMatching: refresh.id)
                return nil
            }
            if active.refreshToken == current.refreshToken {
                try client.saveSession(renewed)
                session = renewed
            }
            clearRefresh(ifMatching: refresh.id)
            return session
        } catch {
            clearRefresh(ifMatching: refresh.id)
            errorMessage = error.localizedDescription
            guard let active = session, active.user.id == current.user.id else { return nil }
            guard active.expiresAt > .now else {
                try? client.saveSession(nil)
                session = nil
                return nil
            }
            return active
        }
    }

    private func clearRefresh(ifMatching id: UUID) {
        if sessionRefresh?.id == id { sessionRefresh = nil }
    }

    func signOut() async {
        guard let client, let current = session else {
            session = nil
            return
        }
        isWorking = true
        defer { isWorking = false }
        do { try await client.signOut(current) } catch { /* Local sign-out still clears the session. */ }
        do {
            try client.saveSession(nil)
            session = nil
            errorMessage = nil
            infoMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteAccount() async -> Bool {
        guard let client, let current = await validSession() else { return false }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await client.deleteAccount(session: current)
            LocalSubmissionStore.delete(for: current.user.id)
            try? client.saveSession(nil)
            session = nil
            errorMessage = nil
            infoMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
