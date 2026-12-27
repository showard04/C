import Foundation

struct PhotoSubmission: Codable, Identifiable {
    let id: UUID
    let promptID: String
    let item: String
    let submittedAt: Date
    let photoFilename: String
    var caption: String? = nil

    private enum CodingKeys: String, CodingKey {
        case id, item, submittedAt, photoFilename, caption
        case promptID = "challengeID"
    }
}
