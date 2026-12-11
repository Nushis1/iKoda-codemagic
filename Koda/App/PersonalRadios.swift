import Foundation
import KodaCore
import Security

/// The Personal Radios, kept in the Keychain: it survives deleting the app, so a radio the listener
/// taught is still there after a reinstall (the songs themselves are only ids and names; covers load again).
nonisolated enum RadioLedger {
    private static let service = "ivors.Koda.personalRadios"
    private static let account = "radios"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func read() -> [PersonalRadio] {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let packed = result as? Data,
              let data = try? (packed as NSData).decompressed(using: .lzfse) as Data else { return [] }
        return (try? JSONDecoder().decode([PersonalRadio].self, from: data)) ?? []
    }

    @discardableResult
    static func write(_ radios: [PersonalRadio]) -> Bool {
        guard let json = try? JSONEncoder().encode(radios),
              let data = try? (json as NSData).compressed(using: .lzfse) as Data else { return false }
        var query = query
        let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }
}

/// The listener's Personal Radios: making them, teaching them, playing them.
@MainActor
@Observable
final class PersonalRadios {
    private(set) var radios: [PersonalRadio] = RadioLedger.read()

    static let maxRadios = 8

    @ObservationIgnored private var downloads: Downloads?
    @ObservationIgnored private var music: YouTubeMusic?
    @ObservationIgnored private var toppingUp = false
    @ObservationIgnored private weak var player: Player?
    @ObservationIgnored private weak var library: Library?
    /// The radio now playing, and what it offered: song id → whether its sound passed the check (nil: not checked).
    @ObservationIgnored private var active: UUID?
    @ObservationIgnored private var offered: [String: Bool?] = [:]
    @ObservationIgnored private var heard: [String: TimeInterval] = [:]
    @ObservationIgnored private var playing: Song?
    @ObservationIgnored private var candidateProfiles: [String: AudioProfile?] = [:]

    /// Wires the radios to downloads and to what the player does; called once by the app.
    func attach(downloads: Downloads, player: Player, library: Library, music: YouTubeMusic) {
        self.music = music
        self.downloads = downloads
        self.player = player
        self.library = library
        let started = player.onSongStarted
        player.onSongStarted = { [weak self] song in
            started?(song)
            self?.started(song)
        }
        let listened = player.onListened
        player.onListened = { [weak self] song, seconds in
            listened?(song, seconds)
            self?.heard[song.id, default: 0] += seconds
        }
    }

    var canMakeAnother: Bool { radios.count < Self.maxRadios }

    func radio(_ id: UUID) -> PersonalRadio? { radios.first { $0.id == id } }

    @discardableResult
    func create(name: String, hint: String) -> PersonalRadio? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, canMakeAnother else { return nil }
        let radio = PersonalRadio(name: name, hint: hint.trimmingCharacters(in: .whitespacesAndNewlines))
        radios.insert(radio, at: 0)
        save()
        return radio
    }

    func rate(_ song: Song, liked: Bool, in id: UUID) {
        guard let index = radios.firstIndex(where: { $0.id == id }) else { return }
        radios[index].rate(song, liked: liked)
        save()
        // Liked songs are kept on the device, so they can be listened to for their sound.
        if liked { downloads?.download([song]) }
    }

    /// Radio setting: how far from the seeds' sound it goes.
    func setWideness(_ value: Double, for id: UUID) {
        guard let index = radios.firstIndex(where: { $0.id == id }) else { return }
        radios[index].wideness = min(1, max(0, value))
        save()
    }

    /// Listens to the seeds that are downloaded and not yet heard. True when a new sound was learned.
    @discardableResult
    func learnSounds(of id: UUID) async -> Bool {
        guard let radio = radio(id), let store = downloads?.store else { return false }
        var learned = false
        for song in radio.unprofiledSeeds {
            guard let url = store.completeFileURL(song.id),
                  let profile = await RadioAnalysis.profile(ofFile: url, skipping: true),
                  let index = radios.firstIndex(where: { $0.id == id }) else { continue }
            radios[index].setProfile(profile, for: song)
            learned = true
        }
        if learned { save() }
        return learned
    }

    // MARK: Learning from playing

    /// A song started: the one before it, if the radio offered it, has been judged.
    private func started(_ song: Song) {
        if let id = active, let before = playing, before.id != song.id { judge(before, in: id) }
        // Anything but the radio's own refill clears the player's source: the radio is no longer playing.
        if player?.radioSource == nil { active = nil; offered = [:] }
        playing = song
        heard[song.id] = 0
        topUp()
    }

    /// The last 100 songs played or queued: a radio does not repeat what was just heard.
    private func recent() -> Set<String> {
        var ids = Set(library?.history.prefix(100).map(\.song.id) ?? [])
        ids.formUnion(player?.queue.items.suffix(100).map(\.song.id) ?? [])
        return ids
    }

    /// Keeps the queue stocked while the radio plays: under six songs left, more of the radio's style are added.
    private func topUp() {
        guard let id = active, !toppingUp, let player, let library, let music, player.radioSource != nil,
              player.queue.upcoming.count < 6 else { return }
        toppingUp = true
        Task {
            defer { toppingUp = false }
            let more = await songs(for: id, music: music, library: library, known: recent())
            guard active == id, player.radioSource != nil else { return }
            let known = recent()
            let fresh = more.filter { !known.contains($0.id) }.prefix(10)
            if !fresh.isEmpty { player.addToQueue(Array(fresh)) }
        }
    }

    private func judge(_ song: Song, in id: UUID) {
        guard let fit = offered[song.id], let index = radios.firstIndex(where: { $0.id == id }) else { return }
        let listened = heard[song.id] ?? 0
        let length = song.duration ?? player?.duration ?? 0
        let reaction: PersonalRadio.Reaction?
        if library?.isLiked(song) == true { reaction = .liked }
        else if listened < 20 && (length <= 0 || listened < length * 0.3) { reaction = .skipped }
        else if length > 0, listened >= length * 0.8 { reaction = .finished }
        else { reaction = nil }
        guard let reaction else { return }
        radios[index].react(song, reaction, fitSound: fit)
        save()
        if reaction != .skipped { downloads?.download([song]) }
    }

    func delete(_ id: UUID) {
        radios.removeAll { $0.id == id }
        save()
    }

    private func save() { RadioLedger.write(radios) }

    // MARK: Playing

    /// Songs for the radio from the radios of a few of its seeds, a different few each time.
    func songs(for id: UUID, music: YouTubeMusic, library: Library, known: Set<String> = []) async -> [Song] {
        guard radio(id)?.isReady == true else { return [] }
        await learnSounds(of: id)
        guard let radio = radio(id) else { return [] }
        let picked = Array(radio.seeds.shuffled().prefix(5))
        let found = await withTaskGroup(of: [Song].self) { group in
            for seed in picked {
                group.addTask { [music] in ((try? await music.radio(for: seed.id))?.songs ?? []).filter { $0.id != seed.id } }
            }
            var all: [[Song]] = []
            for await list in group { all.append(list) }
            return all
        }
        let queue = radio.queue(from: found, known: known, isHidden: { library.isHidden($0) },
                                limit: radio.style == nil ? 30 : 14)
        guard radio.style != nil else {
            for song in queue { offered[song.id] = .some(nil) }
            return queue
        }
        // Listen to the candidates' openings, four at a time, and keep those that sound like the seeds;
        // a song that cannot be heard passes, and so does everything when too few fit.
        let missing = queue.filter { candidateProfiles[$0.id] == nil }
        await withTaskGroup(of: (String, AudioProfile?).self) { group in
            var pending = missing[...]
            func next() { if let song = pending.popFirst() { group.addTask { [music] in (song.id, await RadioAnalysis.profile(ofCandidate: song, music: music)) } } }
            for _ in 0..<4 { next() }
            while let (id, profile) = await group.next() {
                candidateProfiles[id] = .some(profile)
                next()
            }
        }
        let verdicts = queue.map { song -> (Song, Bool?) in
            guard let profile = candidateProfiles[song.id] ?? nil else { return (song, nil) }
            return (song, radio.accepts(profile))
        }
        let fitting = verdicts.filter { $0.1 != false }
        let chosen = fitting.count >= 3 ? fitting : verdicts
        for (song, verdict) in chosen { offered[song.id] = .some(verdict) }
        return chosen.map(\.0)
    }

    /// Plays the radio, and keeps it going from its seeds when the queue runs out.
    func play(_ id: UUID, player: Player, music: YouTubeMusic, library: Library) async -> Bool {
        let first = await songs(for: id, music: music, library: library, known: Set(library.history.prefix(100).map(\.song.id)))
        guard !first.isEmpty else { return false }
        active = id
        player.play(first)
        player.radioSource = { [weak self, weak player] in
            guard let self else { return [] }
            return await self.songs(for: id, music: music, library: library, known: self.recent())
        }
        return true
    }
}
