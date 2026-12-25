import Foundation
import Security

/// The Notion key pasted in Settings. It lives in this phone's Keychain, never in the build, so
/// anyone else with the app gets a gym log that stays on their phone.
enum NotionKey {
    private static var query: [String: Any] { [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "bento.notion",
        kSecAttrAccount as String: "key",
    ] }

    static var current: String? {
        var result: CFTypeRef?
        let read = query.merging([kSecReturnData as String: true]) { $1 }
        guard SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    /// Replaces the saved key; false if the Keychain refused it
    static func save(_ key: String) -> Bool {
        remove()
        let item = query.merging([
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func remove() {
        SecItemDelete(query as CFDictionary)
    }

    /// nil if the key opens Bento's gym log, else what's wrong
    static func problem(with key: String) async -> String? {
        guard let db = NotionAPI.database("GymLogDatabase") else { return "This build has no database ids." }
        var req = URLRequest(url: URL(string: "https://api.notion.com/v1/databases/\(db)")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("2022-06-28", forHTTPHeaderField: "Notion-Version")
        guard let (_, response) = try? await URLSession.shared.data(for: req) else { return "Couldn't reach Notion." }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return nil
        case 401: return "Notion doesn't recognize that key."
        case 403, 404: return "That key works, but it can't see Bento's databases."
        case let code: return "Notion error \(code). Try again."
        }
    }
}
