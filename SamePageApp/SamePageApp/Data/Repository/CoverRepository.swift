import Foundation
import CoreGraphics

struct CoverRepository: CoverRepositoryProtocol {
    let client: APIClient
    let sessions: SessionService
    let storage: CurrentBookStorage

    func image(id: UUID, thumbnail: Bool) async -> CGImage? {
        let session = sessions.sessionID
        guard let data = await load(id: id, thumbnail: thumbnail) else { return nil }
        let image = await CoverImage.render(data, thumbnail: thumbnail)
        return sessions.sessionID == session ? image : nil
    }

    func load(id: UUID, thumbnail: Bool) async -> Data? {
        guard let user = try? await sessions.currentUserID() else { return nil }
        let session = sessions.sessionID
        let size = thumbnail ? "thumbnail" : "full"
        let key = "\(id)-\(size)"
        if let local = storage.cover(userID: user, serverID: id) { return local }
        let cache = sessions.coverCache
        if let data = await cache.read(user: user, key: key) {
            return sessions.sessionID == session ? data : nil
        }
        if thumbnail, let full = await cache.read(user: user, key: "\(id)-full") {
            return sessions.sessionID == session ? full : nil
        }
        guard sessions.sessionID == session else { return nil }
        // Build the authenticated URL only on our API origin.
        let request = APIRequest(method: .get, path: "books/\(id)/cover",
                                 query: [URLQueryItem(name: "size", value: size)], userID: user)
        guard let data = try? await client.data(for: request),
              await CoverImage.render(data, thumbnail: true) != nil,
              sessions.sessionID == session else { return nil }
        try? await cache.write(data, user: user, key: key)
        guard sessions.sessionID == session else { return nil }
        if !thumbnail, let source = try? storage.localSource(),
           source.userID == user, source.serverBookID == id {
            storage.saveCover(data, localID: source.id, serverID: id)
        }
        return data
    }

    static func upload(_ data: Data, id: UUID, user: UUID, client: APIClient) async throws {
        let boundary = UUID().uuidString
        let ext = data.first == 0x89 ? "png" : "jpeg"
        var body = Data("--\(boundary)\r\n".utf8)
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"cover.\(ext)\"\r\n".utf8))
        body.append(Data("Content-Type: image/\(ext)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        try await client.send(APIRequest(
            method: .put, path: "books/\(id)/cover",
            headers: ["Content-Type": "multipart/form-data; boundary=\(boundary)"],
            multipart: body, userID: user
        ))
    }
}
