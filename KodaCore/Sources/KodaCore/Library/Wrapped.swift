import Foundation

/// One month of Koda Wrapped. Months count from the day the listener started (`origin`), not from
/// the calendar: month 0 runs from that day to the same day a month later, and so on.
public struct WrappedPeriod: Hashable, Identifiable, Sendable {
    public let index: Int
    public let start: Date
    /// Where the next period starts; this one is over once it has come.
    public let end: Date

    public var id: Int { index }

    public init(index: Int, origin: Date, calendar: Calendar = .current) {
        self.index = index
        let first = calendar.startOfDay(for: origin)
        start = calendar.date(byAdding: .month, value: index, to: first) ?? first
        end = calendar.date(byAdding: .month, value: index + 1, to: first) ?? start
    }

    /// The periods that are over by `now`, newest first.
    public static func finished(origin: Date, now: Date = Date(), calendar: Calendar = .current) -> [WrappedPeriod] {
        let first = calendar.startOfDay(for: origin)
        let months = max(0, calendar.dateComponents([.month], from: first, to: now).month ?? 0)
        return (0..<months).reversed().map { WrappedPeriod(index: $0, origin: origin, calendar: calendar) }
    }
}

/// What a month of listening came to: the numbers behind the Wrapped stories.
public struct KodaWrapped: Sendable {
    public struct SongEntry: Sendable {
        public let song: Song
        public let plays: Int
    }

    public struct ArtistEntry: Sendable {
        public let name: String
        public let artwork: Artwork?
        public let plays: Int
    }

    public enum Personality: String, Sendable {
        /// Most plays late at night.
        case nightOwl
        /// Most plays early in the morning.
        case earlyBird
        /// One song carried the month.
        case loyalist
        /// Nearly every play was a different song.
        case explorer
        case steady
    }

    public let period: WrappedPeriod
    public let plays: Int
    public let seconds: TimeInterval
    public let distinctSongs: Int
    public let distinctArtists: Int
    public let topSongs: [SongEntry]
    public let topArtists: [ArtistEntry]
    /// Days with at least one play, and the length of the period in days.
    public let activeDays: Int
    public let totalDays: Int
    /// Plays on each day of the period, from its first day: one cell per day of the calendar view.
    public let dayPlays: [Int]
    /// The day with the most plays.
    public let busiestDay: Date?
    public let busiestDayPlays: Int
    /// The hour of the day (0...23) with the most plays.
    public let peakHour: Int?
    public let personality: Personality

    /// nil when nothing was played in the period.
    public static func make(period: WrappedPeriod, history: [PlayEvent], dailyListening: [String: TimeInterval],
                            calendar: Calendar = .current) -> KodaWrapped? {
        let events = history.filter { $0.date >= period.start && $0.date < period.end }
        guard !events.isEmpty else { return nil }

        var songs: [String: (song: Song, plays: Int)] = [:]
        var artists: [String: (artwork: Artwork?, plays: Int)] = [:]
        var perDay: [String: (date: Date, plays: Int)] = [:]
        var perHour = [Int](repeating: 0, count: 24)
        for event in events {
            songs[event.song.id, default: (song: event.song, plays: 0)].plays += 1
            let artist = Taste.leadArtist(event.song)
            if !artist.isEmpty {
                var entry = artists[artist] ?? (artwork: event.song.artwork, plays: 0)
                if entry.artwork == nil { entry.artwork = event.song.artwork }
                entry.plays += 1
                artists[artist] = entry
            }
            let key = Library.dayKey(event.date, calendar: calendar)
            perDay[key, default: (date: calendar.startOfDay(for: event.date), plays: 0)].plays += 1
            perHour[calendar.component(.hour, from: event.date)] += 1
        }

        let topSongs = songs.values
            .sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.song.title < $1.song.title }
            .prefix(5).map { SongEntry(song: $0.song, plays: $0.plays) }
        let topArtists = artists
            .sorted { $0.value.plays != $1.value.plays ? $0.value.plays > $1.value.plays : $0.key < $1.key }
            .prefix(5).map { ArtistEntry(name: $0.key, artwork: $0.value.artwork, plays: $0.value.plays) }

        // Listening time is what was heard; if the stats were reset, fall back to the songs' lengths.
        var seconds: TimeInterval = 0
        var day = calendar.startOfDay(for: period.start)
        var totalDays = 0
        var dayPlays: [Int] = []
        while day < period.end, totalDays < 400 {
            let key = Library.dayKey(day, calendar: calendar)
            seconds += dailyListening[key] ?? 0
            dayPlays.append(perDay[key]?.plays ?? 0)
            totalDays += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        if seconds == 0 { seconds = events.reduce(0) { $0 + ($1.song.duration ?? 210) } }

        let busiest = perDay.values.max { $0.plays != $1.plays ? $0.plays < $1.plays : $0.date > $1.date }
        let peak = perHour.enumerated().max { $0.element != $1.element ? $0.element < $1.element : $0.offset > $1.offset }
        let share = { (hours: [Int]) in Double(hours.reduce(0) { $0 + perHour[$1] }) / Double(events.count) }
        let personality: Personality
        if let top = topSongs.first, top.plays >= 5, Double(top.plays) / Double(events.count) >= 0.15 {
            personality = .loyalist
        } else if share([22, 23, 0, 1, 2, 3]) >= 0.4 {
            personality = .nightOwl
        } else if share([5, 6, 7, 8, 9]) >= 0.4 {
            personality = .earlyBird
        } else if events.count >= 20, Double(songs.count) / Double(events.count) >= 0.75 {
            personality = .explorer
        } else {
            personality = .steady
        }

        return KodaWrapped(period: period, plays: events.count, seconds: seconds, distinctSongs: songs.count,
                           distinctArtists: artists.count, topSongs: Array(topSongs), topArtists: Array(topArtists),
                           activeDays: perDay.count, totalDays: totalDays, dayPlays: dayPlays, busiestDay: busiest?.date,
                           busiestDayPlays: busiest?.plays ?? 0, peakHour: peak?.offset, personality: personality)
    }
}

extension Library {
    /// The Koda Wrapped of one period, nil if nothing was played in it.
    public func wrapped(for period: WrappedPeriod, calendar: Calendar = .current) -> KodaWrapped? {
        KodaWrapped.make(period: period, history: history, dailyListening: dailyListening, calendar: calendar)
    }
}
