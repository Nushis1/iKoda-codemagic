import Foundation

/// A radio the listener made: named, and taught by rating a few songs. The songs liked in the
/// rating are its seeds; the radio is what their radios agree on, minus what was turned down.
public struct PersonalRadio: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// What the rating round is searched with (a genre, an artist); the name if empty.
    public var hint: String
    /// Songs liked in the rating, newest first.
    public private(set) var seeds: [Song] = []
    /// Songs turned down, newest first: never offered by this radio again.
    public private(set) var rejected: [String] = []
    /// Lead artist → how much the radio wants them: up for likes, down for turn-downs.
    public private(set) var artistScores: [String: Double] = [:]
    public var created: Date
    /// What each seed sounds like (song id → profile), once Koda has heard it.
    public private(set) var profiles: [String: AudioProfile] = [:]
    /// How far from the seeds' sound the radio may go: 0 strict ... 1 wide.
    public var wideness = 0.5

    public static let maxSeeds = 24
    static let maxRejected = 400
    /// Likes it takes before the radio can play.
    public static let minSeeds = 3
    /// A radio's artist turned down this far is no longer offered.
    static let avoidBelow = -2.0

    public init(id: UUID = UUID(), name: String, hint: String = "", created: Date = Date()) {
        self.id = id
        self.name = name
        self.hint = hint
        self.created = created
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        hint = try c.decodeIfPresent(String.self, forKey: .hint) ?? ""
        seeds = try c.decodeIfPresent([Song].self, forKey: .seeds) ?? []
        rejected = try c.decodeIfPresent([String].self, forKey: .rejected) ?? []
        artistScores = try c.decodeIfPresent([String: Double].self, forKey: .artistScores) ?? [:]
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        profiles = try c.decodeIfPresent([String: AudioProfile].self, forKey: .profiles) ?? [:]
        wideness = try c.decodeIfPresent(Double.self, forKey: .wideness) ?? 0.5
    }

    /// The seeds seen so far that are not yet heard.
    public var unprofiledSeeds: [Song] { seeds.filter { profiles[$0.id] == nil } }

    public mutating func setProfile(_ profile: AudioProfile, for song: Song) {
        guard seeds.contains(where: { $0.id == song.id }) else { return }
        profiles[song.id] = profile
    }

    /// The sound of the radio: the middle of its seeds, once two have been heard.
    public var style: AudioProfile? {
        let heard = seeds.compactMap { profiles[$0.id] }
        return heard.count >= 2 ? AudioProfile.centre(of: heard) : nil
    }

    /// Whether a candidate's sound suits the radio; true while the radio has no style yet.
    public func accepts(_ profile: AudioProfile) -> Bool {
        style.map { profile.fits($0, wideness: wideness) } ?? true
    }

    public enum Reaction: Sendable { case skipped, finished, liked }

    /// What playing the radio taught it. A skip turns the song down for good and its artist
    /// down a notch; `fitSound` (the song passed the sound check) says the check was too
    /// loose, so it tightens. Finishing or liking makes the song a seed, and if it sounded
    /// off (`fitSound == false`) the check was too tight, so it widens. Liked artists fade
    /// a little each time, so the radio follows the recent taste; turn-downs stay.
    public mutating func react(_ song: Song, _ reaction: Reaction, fitSound: Bool?) {
        artistScores = artistScores.mapValues { $0 > 0 ? $0 * 0.98 : $0 }
        switch reaction {
        case .skipped:
            guard !seeds.contains(where: { $0.id == song.id }) else { return }
            rate(song, liked: false)
            if fitSound == true { wideness = max(0, wideness - 0.03) }
        case .finished, .liked:
            rate(song, liked: true)
            if fitSound == false { wideness = min(1, wideness + 0.03) }
        }
    }

    public var isReady: Bool { seeds.count >= Self.minSeeds }

    /// The words the rating round is searched with.
    public var searchWords: String { hint.trimmingCharacters(in: .whitespaces).isEmpty ? name : hint }

    /// Whether the song has been rated, either way.
    public func hasRated(_ song: Song) -> Bool {
        rejected.contains(song.id) || seeds.contains { $0.id == song.id }
    }

    public func avoids(_ song: Song) -> Bool {
        rejected.contains(song.id) || (artistScores[Taste.leadArtist(song)] ?? 0) <= Self.avoidBelow
    }

    public mutating func rate(_ song: Song, liked: Bool) {
        guard !hasRated(song) else { return }
        let artist = Taste.leadArtist(song)
        if liked {
            seeds.insert(song, at: 0)
            if seeds.count > Self.maxSeeds { seeds.removeLast(seeds.count - Self.maxSeeds) }
        } else {
            rejected.insert(song.id, at: 0)
            if rejected.count > Self.maxRejected { rejected.removeLast(rejected.count - Self.maxRejected) }
        }
        if !artist.isEmpty { artistScores[artist, default: 0] += liked ? 2 : -1 }
    }

    /// The songs this radio plays from the radios of its seeds: the ones most radios agree on first
    /// (the closest to what was liked), the liked artists ahead of the rest on a tie, and no
    /// more than three by any one artist. Seeds, turned-down songs and artists, videos, anything
    /// `isHidden` says and anything in `known` are left out.
    public func queue(from radios: [[Song]], known: Set<String> = [], isHidden: (Song) -> Bool = { _ in false },
                      limit: Int = 30) -> [Song] {
        let ranked = PlaylistSuggester.rank(radios: radios, playlist: seeds, limit: 200)
        let order = Dictionary(uniqueKeysWithValues: ranked.enumerated().map { ($1.song.id, $0) })
        let sorted = ranked.sorted { a, b in
            if a.votes != b.votes { return a.votes > b.votes }
            let sa = artistScores[Taste.leadArtist(a.song)] ?? 0, sb = artistScores[Taste.leadArtist(b.song)] ?? 0
            if sa != sb { return sa > sb }
            return order[a.song.id]! < order[b.song.id]!
        }
        var perArtist: [String: Int] = [:]
        var out: [Song] = []
        for suggestion in sorted {
            let song = suggestion.song
            guard !song.isVideo, !known.contains(song.id), !avoids(song), !isHidden(song) else { continue }
            let artist = Taste.leadArtist(song)
            perArtist[artist, default: 0] += 1
            guard perArtist[artist]! <= 3 else { continue }
            out.append(song)
            if out.count == limit { break }
        }
        return out
    }
}
