import Foundation
import Security
import Testing
@testable import SamePageApp

@MainActor
struct KeychainSessionStorageTests {
    @Test
    func persistsAndReplacesOneRecord() async throws {
        let service = UUID().uuidString
        let first = KeychainSessionStorage(service: service)
        let reopened = KeychainSessionStorage(service: service)
        #expect(try await first.load() == nil)
        let original = SessionStorageStub.sample(expired: true)
        try await first.save(original)
        #expect(try await reopened.load() == original)
        let next = SessionStorageStub.sample()
        try await reopened.save(next)
        #expect(try await first.load() == next)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var items: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &items)
        #expect(status == errSecSuccess)
        #expect((items as? [[String: Any]])?.count == 1)
        try await first.delete()
        try await first.delete()
        #expect(try await reopened.load() == nil)
    }
}
