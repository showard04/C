import Foundation

enum LocalSubmissionStore {
    private static let legacyKey = "dailySubmissions"
    private static let keyPrefix = "dailySubmissions.user."

    static func load(for userID: UUID, defaults: UserDefaults = .standard) -> [PhotoSubmission] {
        let key = storageKey(for: userID)
        if defaults.object(forKey: key) == nil,
           let legacyValue = defaults.string(forKey: legacyKey) {
            // Older builds used one device-wide key. Claim it for the first signed-in
            // account, then remove the unscoped copy so it cannot appear for another.
            defaults.set(legacyValue, forKey: key)
            defaults.removeObject(forKey: legacyKey)
        }

        guard let value = defaults.string(forKey: key),
              let data = value.data(using: .utf8),
              let submissions = try? JSONDecoder().decode([PhotoSubmission].self, from: data) else {
            return []
        }
        return submissions
    }

    static func delete(for userID: UUID, defaults: UserDefaults = .standard) {
        let key = storageKey(for: userID)
        let submissions = load(for: userID, defaults: defaults)
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .standardizedFileURL

        for submission in submissions {
            let filename = submission.photoFilename
            guard !filename.isEmpty,
                  URL(fileURLWithPath: filename).lastPathComponent == filename else { continue }

            let photoURL = documentsURL.appendingPathComponent(filename).standardizedFileURL
            guard photoURL.deletingLastPathComponent() == documentsURL else { continue }
            try? FileManager.default.removeItem(at: photoURL)
        }

        defaults.removeObject(forKey: key)
        // If deletion happens before the migration task runs, do not leave the old
        // device-wide archive available to whichever account signs in next.
        defaults.removeObject(forKey: legacyKey)
    }

    private static func storageKey(for userID: UUID) -> String {
        keyPrefix + userID.uuidString.lowercased()
    }
}
