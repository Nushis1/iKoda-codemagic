import Foundation
import KodaCore
import Security

/// When the listener started, and the last Koda Wrapped they saw, kept in the Keychain.
///
/// Deleting the app on iOS deletes its files but not the Keychain items it made, so after a
/// reinstall the months still count from the first day, and a Wrapped that came due while the
/// app was gone is there when it comes back (the plays themselves return with the automatic
/// library copy, see AutomaticBackup).
nonisolated enum WrappedLedger {
    struct Entry: Codable, Equatable, Sendable {
        /// The day of the first play on this device.
        var start: Date
        /// The newest Wrapped period the listener has opened; -1 for none.
        var seen: Int
    }

    private static let service = "ivors.Koda.wrapped"
    private static let account = "ledger"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func read() -> Entry? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Entry.self, from: data)
    }

    @discardableResult
    static func write(_ entry: Entry) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entry) else { return false }
        var query = query
        let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }
        query[kSecValueData as String] = data
        // After the first unlock so it can be read in the background; this device only, so it never syncs.
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }
}

/// Which Koda Wrapped is ready, and which the listener has seen.
@MainActor
@Observable
final class WrappedModel {
    private(set) var entry: WrappedLedger.Entry? = WrappedLedger.read()

    /// Notes the first play: the months count from the oldest play there is. Nothing is saved
    /// until there is one.
    func refresh(history: [PlayEvent]) {
        guard entry == nil, let oldest = history.last?.date else { return }
        let fresh = WrappedLedger.Entry(start: Calendar.current.startOfDay(for: oldest), seen: -1)
        entry = fresh
        WrappedLedger.write(fresh)
    }

    /// Periods that are over, newest first.
    var finished: [WrappedPeriod] {
        guard let entry else { return [] }
        return WrappedPeriod.finished(origin: entry.start)
    }

    /// The newest finished month the listener hasn't opened and played something in.
    func pending(in library: Library) -> KodaWrapped? {
        guard let seen = entry?.seen else { return nil }
        for period in finished where period.index > seen {
            if let wrapped = library.wrapped(for: period) { return wrapped }
        }
        return nil
    }

    /// The month still going, so far: what the settings' preview shows. nil before the first play.
    func current(in library: Library) -> KodaWrapped? {
        guard let entry else { return nil }
        let period = WrappedPeriod(index: WrappedPeriod.finished(origin: entry.start).count, origin: entry.start)
        return library.wrapped(for: period)
    }

    /// Every finished month with something played in it, newest first.
    func archive(in library: Library) -> [KodaWrapped] {
        finished.compactMap { library.wrapped(for: $0) }
    }

    func markSeen(_ period: WrappedPeriod) {
        guard var entry, period.index > entry.seen else { return }
        entry.seen = period.index
        self.entry = entry
        WrappedLedger.write(entry)
    }
}
