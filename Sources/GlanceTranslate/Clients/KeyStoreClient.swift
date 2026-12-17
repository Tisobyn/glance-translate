import ComposableArchitecture
import Foundation
import Security

/// Saves and reads the API keys of the cloud providers.
struct KeyStoreClient {
    var get: @Sendable (Provider) -> String?
    var exists: @Sendable (Provider) -> Bool
    /// An empty value removes the key.
    var set: @Sendable (_ key: String, Provider) -> Void
}

extension KeyStoreClient: DependencyKey {
    static let liveValue = KeyStoreClient(
        get: { KeyStoreLive.get(account: $0.rawValue) },
        exists: { KeyStoreLive.exists(account: $0.rawValue) },
        set: { KeyStoreLive.set($0, account: $1.rawValue) }
    )
    static let testValue = KeyStoreClient(
        get: unimplemented("KeyStoreClient.get", placeholder: nil),
        exists: unimplemented("KeyStoreClient.exists", placeholder: false),
        set: unimplemented("KeyStoreClient.set")
    )
}

extension DependencyValues {
    var keyStore: KeyStoreClient {
        get { self[KeyStoreClient.self] }
        set { self[KeyStoreClient.self] = newValue }
    }
}

#if APPSTORE
/// App Store edition: API keys live in the Keychain (the sandbox gives the app its own).
enum KeyStoreLive {
    private static let service = Bundle.main.bundleIdentifier ?? "com.glancetranslate.app"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func get(account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func exists(account: String) -> Bool { !(get(account: account) ?? "").isEmpty }

    static func set(_ value: String, account: String) {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(q as CFDictionary, nil)
    }
}
#else
/// API keys are saved in a private file that only your user account can read:
/// ~/Library/Application Support/Glance Translate/keys.json (permissions 600).
/// We don't use the Keychain because this app is not signed with an Apple Developer ID, so
/// macOS treats every build as a new app and asks for the Keychain password again and again.
enum KeyStoreLive {
    private static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glance Translate", isDirectory: true)
    }
    private static var file: URL { dir.appendingPathComponent("keys.json") }

    private static func readAll() -> [String: String] {
        guard let data = try? Data(contentsOf: file),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return dict
    }

    static func get(account: String) -> String? { readAll()[account] }

    static func exists(account: String) -> Bool { !(readAll()[account] ?? "").isEmpty }

    static func set(_ value: String, account: String) {
        var all = readAll()
        all[account] = value.isEmpty ? nil : value
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if all.isEmpty { try? fm.removeItem(at: file); return }
        guard let data = try? JSONEncoder().encode(all) else { return }
        // Create the file private first, then write, so the key is never readable by others.
        if !fm.fileExists(atPath: file.path) {
            fm.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try? data.write(to: file)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
#endif
