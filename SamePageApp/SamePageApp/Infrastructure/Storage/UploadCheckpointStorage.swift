import Foundation

struct UploadCheckpointStorage {
    let defaults: UserDefaults

    func load(userID: UUID) -> UploadCheckpoint? {
        guard let data = defaults.data(forKey: key(userID)) else { return nil }
        return try? JSONDecoder().decode(UploadCheckpoint.self, from: data)
    }

    func save(_ checkpoint: UploadCheckpoint?, userID: UUID) {
        if let checkpoint, let data = try? JSONEncoder().encode(checkpoint) {
            defaults.set(data, forKey: key(userID))
        } else {
            defaults.removeObject(forKey: key(userID))
        }
    }

    private func key(_ userID: UUID) -> String {
        "SamePage.UploadSummary." + userID.uuidString
    }
}
