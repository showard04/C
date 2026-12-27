import Foundation
import Security

struct SupabaseUser: Codable, Identifiable, Equatable {
    let id: UUID
    let email: String?
    let userMetadata: [String: String]?

    enum CodingKeys: String, CodingKey {
        case id, email
        case userMetadata = "user_metadata"
    }

    var username: String { userMetadata?["username"] ?? "" }
    var displayName: String { userMetadata?["display_name"] ?? username }
}

extension SupabaseUser {
    // Supabase mixes profile text with values such as email_verified (a Bool).
    // Decode each entry separately so one non-string can't discard the session.
    private struct MetadataValue: Decodable, Sendable {
        let text: String?

        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            text = try? value.decode(String.self)
        }
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        email = try fields.decodeIfPresent(String.self, forKey: .email)
        let metadata = try fields.decodeIfPresent([String: MetadataValue].self, forKey: .userMetadata)
        userMetadata = metadata?.compactMapValues(\.text)
    }
}

struct SupabaseSession: Codable, Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let user: SupabaseUser

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresAt = "expires_at"
        case user
    }
}

private struct SupabaseTokenResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: Int?
    let user: SupabaseUser?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case user
    }

    func session() -> SupabaseSession? {
        guard let accessToken, let refreshToken, let user else { return nil }
        return SupabaseSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn ?? 3_600)),
            user: user
        )
    }
}

struct SupabaseErrorResponse: Decodable {
    let message: String?
    let msg: String?
    let error: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case message, msg, error
        case errorDescription = "error_description"
    }

    var readableMessage: String? { message ?? msg ?? errorDescription ?? error }
}

enum SupabaseClientError: LocalizedError {
    case notConfigured
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Connect a Supabase project to enable accounts. Follow the setup steps in README.txt."
        case .invalidResponse:
            return "The server returned an unexpected response. Please try again."
        case .server(let message):
            return message
        }
    }
}

private struct SupabaseConfiguration: Decodable {
    let url: String
    let anonKey: String

    enum CodingKeys: String, CodingKey {
        case url = "SUPABASE_URL"
        case anonKey = "SUPABASE_ANON_KEY"
    }
}

@MainActor
final class SupabaseClient {
    let projectURL: URL
    let publicKey: String
    private let keychainService = Bundle.main.bundleIdentifier ?? "Personal.C"
    private let keychainAccount = "supabase-session"

    init?() {
        guard let secretsURL = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let secretsData = try? Data(contentsOf: secretsURL),
              let configuration = try? PropertyListDecoder().decode(SupabaseConfiguration.self, from: secretsData)
        else { return nil }

        let urlValue = configuration.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyValue = configuration.anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let projectURL = URL(string: urlValue),
            projectURL.host != nil,
            projectURL.scheme == "https",
            !urlValue.localizedCaseInsensitiveContains("your_project"),
            !keyValue.isEmpty,
            !keyValue.uppercased().hasPrefix("YOUR_")
        else { return nil }

        self.projectURL = projectURL
        self.publicKey = keyValue
    }

    func signUp(email: String, password: String, username: String, displayName: String) async throws -> SupabaseSession? {
        let response = try await authRequest(
            path: "auth/v1/signup",
            body: [
                "email": email,
                "password": password,
                "data": ["username": username, "display_name": displayName]
            ]
        )
        return response.session()
    }

    func signIn(email: String, password: String) async throws -> SupabaseSession {
        var components = URLComponents(url: projectURL.appending(path: "auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        let response = try await authRequest(
            url: components.url!,
            body: ["email": email, "password": password]
        )
        guard let session = response.session() else { throw SupabaseClientError.invalidResponse }
        return session
    }

    func refresh(_ session: SupabaseSession) async throws -> SupabaseSession {
        var components = URLComponents(url: projectURL.appending(path: "auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        let response = try await authRequest(
            url: components.url!,
            body: ["refresh_token": session.refreshToken]
        )
        guard let renewed = response.session() else { throw SupabaseClientError.invalidResponse }
        return renewed
    }

    func requestPasswordReset(email: String) async throws {
        var request = URLRequest(url: projectURL.appending(path: "auth/v1/recover"))
        request.httpMethod = "POST"
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["email": email])
        _ = try await perform(request)
    }

    func verifyRecoveryCode(email: String, code: String) async throws -> SupabaseSession {
        let response = try await authRequest(
            path: "auth/v1/verify",
            body: ["email": email, "token": code, "type": "recovery"]
        )
        guard let session = response.session() else { throw SupabaseClientError.invalidResponse }
        return session
    }

    func updatePassword(_ password: String, session: SupabaseSession) async throws {
        var request = URLRequest(url: projectURL.appending(path: "auth/v1/user"))
        request.httpMethod = "PUT"
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["password": password])
        _ = try await perform(request)
    }

    func signOut(_ session: SupabaseSession) async throws {
        var request = URLRequest(url: projectURL.appending(path: "auth/v1/logout"))
        request.httpMethod = "POST"
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        _ = try await perform(request)
    }

    func loadSession() -> SupabaseSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(SupabaseSession.self, from: data)
    }

    func saveSession(_ session: SupabaseSession?) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]

        guard let session else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw SupabaseClientError.server("Could not clear the saved sign-in. Please try again.")
            }
            return
        }

        let data = try JSONEncoder().encode(session)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            attributes.forEach { addQuery[$0.key] = $0.value }
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw SupabaseClientError.server("Could not securely save your sign-in. Please try again.")
            }
        } else if status != errSecSuccess {
            throw SupabaseClientError.server("Could not securely save your sign-in. Please try again.")
        }
    }

    private func authRequest(path: String, body: [String: Any]) async throws -> SupabaseTokenResponse {
        try await authRequest(url: projectURL.appending(path: path), body: body)
    }

    private func authRequest(url: URL, body: [String: Any]) async throws -> SupabaseTokenResponse {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await perform(request)
        do {
            return try JSONDecoder().decode(SupabaseTokenResponse.self, from: data)
        } catch {
            throw SupabaseClientError.invalidResponse
        }
    }

    func perform(_ request: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse else {
                throw SupabaseClientError.invalidResponse
            }
            guard (200..<300).contains(response.statusCode) else {
                let details = try? JSONDecoder().decode(SupabaseErrorResponse.self, from: data)
                throw SupabaseClientError.server(details?.readableMessage ?? "Request failed (\(response.statusCode)).")
            }
            return data
        } catch let error as SupabaseClientError {
            throw error
        } catch {
            throw SupabaseClientError.server("Could not reach the server. Check your connection and try again.")
        }
    }
}
