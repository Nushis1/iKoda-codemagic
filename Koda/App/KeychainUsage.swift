import Foundation
import Security

/// How much of the Keychain Koda uses, by what it keeps there: for the backup settings.
nonisolated enum KeychainUsage {
    struct Row: Identifiable, Equatable {
        let service: String
        let items: Int
        let bytes: Int
        var id: String { service }

        var title: String {
            switch service {
            case "ivors.Koda.automaticBackup": "Library backup"
            case "ivors.Koda.wrapped": "Koda Wrapped"
            case "ivors.Koda.personalRadios": "Personal Radios"
            default: service.replacing("ivors.Koda.", with: "").replacing("ivors.", with: "")
            }
        }
    }

    /// Every generic password Koda can see, grouped by its service, largest first.
    static func read() -> [Row] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        var grouped: [String: (items: Int, bytes: Int)] = [:]
        for item in items {
            let service = item[kSecAttrService as String] as? String ?? "Other"
            let bytes = (item[kSecValueData as String] as? Data)?.count ?? 0
            grouped[service, default: (0, 0)].items += 1
            grouped[service, default: (0, 0)].bytes += bytes
        }
        return grouped.map { Row(service: $0.key, items: $0.value.items, bytes: $0.value.bytes) }
            .sorted { $0.bytes > $1.bytes }
    }
}
