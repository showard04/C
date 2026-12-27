import Foundation
import Combine
import UIKit

private func parseCloudDate(_ value: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
}

struct RemotePrompt: Decodable {
    let promptID: String
    let item: String
    let deadline: String

    enum CodingKeys: String, CodingKey {
        case promptID = "prompt_id"
        case item, deadline
    }

    var dailyPrompt: DailyPrompt? {
        guard let deadlineDate = parseCloudDate(deadline) else { return nil }
        return DailyPrompt(id: promptID, item: item, deadline: deadlineDate)
    }
}

struct CloudProfile: Decodable, Identifiable {
    let id: UUID
    let username: String
    let displayName: String

    enum CodingKeys: String, CodingKey {
        case id, username
        case displayName = "display_name"
    }
}

struct CloudSubmission: Decodable, Identifiable {
    let id: UUID
    let userID: UUID
    let promptID: String
    let item: String
    let submittedAt: String
    let photoPath: String
    let caption: String
    let profile: CloudProfile?

    enum CodingKeys: String, CodingKey {
        case id, item, caption, profiles
        case userID = "user_id"
        case promptID = "prompt_id"
        case submittedAt = "submitted_at"
        case photoPath = "photo_path"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        userID = try values.decode(UUID.self, forKey: .userID)
        promptID = try values.decode(String.self, forKey: .promptID)
        item = try values.decode(String.self, forKey: .item)
        submittedAt = try values.decode(String.self, forKey: .submittedAt)
        photoPath = try values.decode(String.self, forKey: .photoPath)
        caption = try values.decodeIfPresent(String.self, forKey: .caption) ?? ""
        profile = try values.decodeIfPresent(CloudProfile.self, forKey: .profiles)
    }

    var date: Date { parseCloudDate(submittedAt) ?? .now }
}

struct CloudFriendRequest: Decodable, Identifiable {
    let id: UUID
    let userLow: UUID
    let userHigh: UUID
    let requestedBy: UUID
    let status: String

    enum CodingKeys: String, CodingKey {
        case id, status
        case userLow = "user_low"
        case userHigh = "user_high"
        case requestedBy = "requested_by"
    }
}

struct CloudBlock: Decodable, Identifiable {
    let blockerID: UUID
    let blockedID: UUID
    var id: UUID { blockedID }

    enum CodingKeys: String, CodingKey {
        case blockerID = "blocker_id"
        case blockedID = "blocked_id"
    }
}

@MainActor
extension SupabaseClient {
    func fetchTodayPrompt(session: SupabaseSession) async throws -> DailyPrompt {
        let data = try await apiRequest(path: "rest/v1/rpc/get_today_prompt", session: session)
        let prompt = try JSONDecoder().decode([RemotePrompt].self, from: data).first?.dailyPrompt
        guard let prompt else { throw SupabaseClientError.invalidResponse }
        return prompt
    }

    func fetchSubmissions(session: SupabaseSession, promptID: String? = nil) async throws -> [CloudSubmission] {
        let pageSize = 100
        var offset = 0
        var result: [CloudSubmission] = []
        while true {
            var query = [
                URLQueryItem(name: "select", value: "id,user_id,prompt_id,item,submitted_at,photo_path,caption,profiles(id,username,display_name)"),
                URLQueryItem(name: "order", value: "submitted_at.desc"),
                URLQueryItem(name: "limit", value: String(pageSize)),
                URLQueryItem(name: "offset", value: String(offset))
            ]
            if let promptID {
                query.append(URLQueryItem(name: "prompt_id", value: "eq.\(promptID)"))
            }
            let data = try await apiRequest(
                path: "rest/v1/submissions",
                query: query,
                session: session
            )
            let page = try JSONDecoder().decode([CloudSubmission].self, from: data)
            result.append(contentsOf: page)
            if page.count < pageSize { return result }
            offset += pageSize
        }
    }

    func fetchFriendRequests(session: SupabaseSession) async throws -> [CloudFriendRequest] {
        let data = try await apiRequest(
            path: "rest/v1/friend_requests",
            query: [
                URLQueryItem(name: "select", value: "id,user_low,user_high,requested_by,status"),
                URLQueryItem(name: "status", value: "eq.pending"),
                URLQueryItem(name: "order", value: "created_at.desc")
            ],
            session: session
        )
        return try JSONDecoder().decode([CloudFriendRequest].self, from: data)
    }

    func fetchFriendships(session: SupabaseSession) async throws -> [CloudFriendRequest] {
        let data = try await apiRequest(
            path: "rest/v1/friend_requests",
            query: [
                URLQueryItem(name: "select", value: "id,user_low,user_high,requested_by,status"),
                URLQueryItem(name: "status", value: "eq.accepted")
            ],
            session: session
        )
        return try JSONDecoder().decode([CloudFriendRequest].self, from: data)
    }

    func fetchProfiles(session: SupabaseSession) async throws -> [CloudProfile] {
        let data = try await apiRequest(
            path: "rest/v1/profiles",
            query: [URLQueryItem(name: "select", value: "id,username,display_name")],
            session: session
        )
        return try JSONDecoder().decode([CloudProfile].self, from: data)
    }

    func fetchBlocks(session: SupabaseSession) async throws -> [CloudBlock] {
        let data = try await apiRequest(
            path: "rest/v1/blocks",
            query: [URLQueryItem(name: "select", value: "blocker_id,blocked_id")],
            session: session
        )
        return try JSONDecoder().decode([CloudBlock].self, from: data)
    }

    func unblock(userID: UUID, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/blocks",
            query: [URLQueryItem(name: "blocked_id", value: "eq.\(userID.uuidString)")],
            method: "DELETE",
            session: session
        )
    }

    func findProfile(username: String, session: SupabaseSession) async throws -> CloudProfile? {
        let data = try await apiRequest(
            path: "rest/v1/rpc/find_profile_by_username",
            method: "POST",
            body: ["search_username": username],
            session: session
        )
        return try JSONDecoder().decode([CloudProfile].self, from: data).first
    }

    func sendFriendRequest(username: String, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/rpc/send_friend_request",
            method: "POST",
            body: ["search_username": username],
            session: session
        )
    }

    func respondToFriendRequest(id: UUID, accept: Bool, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/rpc/respond_to_friend_request",
            method: "POST",
            body: ["request_id": id.uuidString, "accept_request": accept],
            session: session
        )
    }

    func removeFriend(id: UUID, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/friend_requests",
            query: [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")],
            method: "DELETE",
            session: session
        )
    }

    func block(userID: UUID, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/blocks",
            method: "POST",
            body: ["blocker_id": session.user.id.uuidString, "blocked_id": userID.uuidString],
            session: session
        )
    }

    func report(submission: CloudSubmission, reason: String, session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "rest/v1/reports",
            method: "POST",
            body: [
                "reporter_id": session.user.id.uuidString,
                "reported_user_id": submission.userID.uuidString,
                "submission_id": submission.id.uuidString,
                "reason": reason
            ],
            session: session
        )
    }

    func deleteAccount(session: SupabaseSession) async throws {
        _ = try await apiRequest(
            path: "functions/v1/delete-account",
            method: "POST",
            body: [:],
            session: session
        )
    }

    func submit(photoData: Data, prompt: DailyPrompt, caption: String, session: SupabaseSession) async throws {
        let path = "\(session.user.id.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg"
        let uploadURL = storageURL(operation: "object", path: path)
        var upload = authorizedRequest(url: uploadURL, session: session)
        upload.httpMethod = "POST"
        upload.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        upload.setValue("false", forHTTPHeaderField: "x-upsert")
        upload.httpBody = photoData
        _ = try await perform(upload)

        do {
            _ = try await apiRequest(
                path: "rest/v1/submissions",
                method: "POST",
                body: [
                    "user_id": session.user.id.uuidString,
                    "prompt_id": prompt.id,
                    "item": prompt.item,
                    "photo_path": path,
                    "caption": caption.trimmingCharacters(in: .whitespacesAndNewlines)
                ],
                session: session,
                extraHeaders: ["Prefer": "return=minimal"]
            )
        } catch {
            var remove = authorizedRequest(url: storageURL(operation: "object", path: path), session: session)
            remove.httpMethod = "DELETE"
            _ = try? await perform(remove)
            throw error
        }
    }

    func downloadPhoto(path: String, session: SupabaseSession) async throws -> Data {
        try await perform(authorizedRequest(url: storageURL(operation: "object/authenticated", path: path), session: session))
    }

    private func apiRequest(
        path: String,
        query: [URLQueryItem] = [],
        method: String = "GET",
        body: [String: Any]? = nil,
        session: SupabaseSession,
        extraHeaders: [String: String] = [:]
    ) async throws -> Data {
        var url = projectURL
        for component in path.split(separator: "/") {
            url.append(path: String(component))
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw SupabaseClientError.invalidResponse
        }
        components.queryItems = query.isEmpty ? nil : query
        guard let finalURL = components.url else { throw SupabaseClientError.invalidResponse }
        var request = authorizedRequest(url: finalURL, session: session)
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        extraHeaders.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        return try await perform(request)
    }

    private func authorizedRequest(url: URL, session: SupabaseSession) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func storageURL(operation: String, path: String) -> URL {
        var url = projectURL
        for component in ("storage/v1/\(operation)/moments/" + path).split(separator: "/") {
            url.append(path: String(component))
        }
        return url
    }
}

@MainActor
final class CloudModel: ObservableObject {
    private enum PendingRefresh {
        case all(SupabaseSession)
        case friendFeed(SupabaseSession)
    }

    @Published private(set) var prompt: DailyPrompt?
    @Published private(set) var submissions: [CloudSubmission] = []
    @Published private(set) var friendRequests: [CloudFriendRequest] = []
    @Published private(set) var friendships: [CloudFriendRequest] = []
    @Published private(set) var profiles: [UUID: CloudProfile] = [:]
    @Published private(set) var blocks: [CloudBlock] = []
    @Published private(set) var photos: [UUID: UIImage] = [:]
    @Published private(set) var loadingPhotoIDs: Set<UUID> = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSavingMoment = false
    @Published private(set) var submittedPromptIDs: Set<String> = []
    @Published private(set) var errorMessage: String?
    @Published var infoMessage: String?

    private let client = SupabaseClient()
    private var pendingRefresh: PendingRefresh?

    func refresh(session: SupabaseSession?) async {
        guard let session, let client else { return }
        guard !isLoading else {
            queueRefresh(.all(session))
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            prompt = try await client.fetchTodayPrompt(session: session)
            submissions = try await client.fetchSubmissions(session: session)
            submittedPromptIDs = Set(submissions.filter { $0.userID == session.user.id }.map(\.promptID))
            friendRequests = try await client.fetchFriendRequests(session: session)
            friendships = try await client.fetchFriendships(session: session)
            pruneSubmissions(for: session.user.id)
            blocks = try await client.fetchBlocks(session: session)
            let fetchedProfiles = try await client.fetchProfiles(session: session)
            profiles = Dictionary(uniqueKeysWithValues: fetchedProfiles.map { ($0.id, $0) })
        } catch {
            errorMessage = error.localizedDescription
        }
        await finishRefresh()
    }

    func clearError() { errorMessage = nil }

    func refreshFriendFeed(session: SupabaseSession?) async {
        guard let session, let client else { return }
        guard !isLoading else {
            queueRefresh(.friendFeed(session))
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            let today = try await client.fetchTodayPrompt(session: session)
            prompt = today
            let todaysSubmissions = try await client.fetchSubmissions(session: session, promptID: today.id)
            submissions = todaysSubmissions + submissions.filter { $0.promptID != today.id }
            submittedPromptIDs = Set(submissions.filter { $0.userID == session.user.id }.map(\.promptID))
            friendRequests = try await client.fetchFriendRequests(session: session)
            friendships = try await client.fetchFriendships(session: session)
            pruneSubmissions(for: session.user.id)
            blocks = try await client.fetchBlocks(session: session)
            let fetchedProfiles = try await client.fetchProfiles(session: session)
            profiles = Dictionary(uniqueKeysWithValues: fetchedProfiles.map { ($0.id, $0) })
        } catch {
            errorMessage = error.localizedDescription
        }
        await finishRefresh()
    }

    private func pruneSubmissions(for userID: UUID) {
        var visibleUserIDs = Set(friendships.flatMap { [$0.userLow, $0.userHigh] })
        visibleUserIDs.insert(userID)
        submissions.removeAll { !visibleUserIDs.contains($0.userID) }

        let visibleSubmissionIDs = Set(submissions.map(\.id))
        for id in Array(photos.keys) where !visibleSubmissionIDs.contains(id) {
            photos[id] = nil
        }
    }

    private func queueRefresh(_ request: PendingRefresh) {
        if let pendingRefresh, case .all = pendingRefresh, case .friendFeed = request {
            return
        }
        pendingRefresh = request
    }

    private func finishRefresh() async {
        isLoading = false
        guard let pendingRefresh else { return }
        self.pendingRefresh = nil
        switch pendingRefresh {
        case .all(let session):
            await refresh(session: session)
        case .friendFeed(let session):
            await refreshFriendFeed(session: session)
        }
    }

    func loadPhoto(for submission: CloudSubmission, session: SupabaseSession?) async {
        guard let session, let client,
              photos[submission.id] == nil,
              !loadingPhotoIDs.contains(submission.id) else { return }
        loadingPhotoIDs.insert(submission.id)
        defer { loadingPhotoIDs.remove(submission.id) }
        do {
            let data = try await client.downloadPhoto(path: submission.photoPath, session: session)
            if let image = UIImage(data: data) { photos[submission.id] = image }
        } catch { }
    }

    func saveMoment(image: UIImage, caption: String, prompt: DailyPrompt, session: SupabaseSession?) async -> Bool {
        guard !isSavingMoment else { return false }
        guard let session, let client else {
            errorMessage = "The photo could not be prepared. Please try again."
            return false
        }
        isSavingMoment = true
        defer { isSavingMoment = false }
        guard let data = await PhotoUploadEncoder.jpegData(from: image) else {
            errorMessage = "The photo could not be prepared. Please try again."
            return false
        }
        do {
            try await client.submit(photoData: data, prompt: prompt, caption: caption, session: session)
            submittedPromptIDs.insert(prompt.id)
            await refresh(session: session)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func sendRequest(username: String, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.sendFriendRequest(username: username, session: session)
            infoMessage = "Friend request sent."
            await refresh(session: session)
        } catch { errorMessage = error.localizedDescription }
    }

    func respond(to request: CloudFriendRequest, accept: Bool, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.respondToFriendRequest(id: request.id, accept: accept, session: session)
            await refresh(session: session)
        } catch { errorMessage = error.localizedDescription }
    }

    func removeFriend(_ friendship: CloudFriendRequest, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.removeFriend(id: friendship.id, session: session)
            await refresh(session: session)
        } catch { errorMessage = error.localizedDescription }
    }

    func block(_ submission: CloudSubmission, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.block(userID: submission.userID, session: session)
            infoMessage = "This account is blocked and its moments are hidden."
            await refresh(session: session)
        } catch { errorMessage = error.localizedDescription }
    }

    func unblock(_ block: CloudBlock, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.unblock(userID: block.blockedID, session: session)
            await refresh(session: session)
        } catch { errorMessage = error.localizedDescription }
    }

    func report(_ submission: CloudSubmission, reason: String, session: SupabaseSession?) async {
        guard let session, let client else { return }
        do {
            try await client.report(submission: submission, reason: reason, session: session)
            infoMessage = "Thanks. Your report was sent."
        } catch { errorMessage = error.localizedDescription }
    }
}
