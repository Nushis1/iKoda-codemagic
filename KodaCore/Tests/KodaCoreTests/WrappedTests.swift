import Foundation
import Testing
@testable import KodaCore

@Suite struct WrappedTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func song(_ id: String, by artist: String = "A") -> Song {
        Song(id: id, title: id, artistLine: artist)
    }

    @Test func monthsCountFromTheStartDayAndTouch() {
        let origin = date(2026, 1, 31, 18)
        let first = WrappedPeriod(index: 0, origin: origin, calendar: calendar)
        let second = WrappedPeriod(index: 1, origin: origin, calendar: calendar)
        #expect(first.start == date(2026, 1, 31, 0))
        #expect(first.end == second.start)
        #expect(second.end == date(2026, 3, 31, 0))
    }

    @Test func aPeriodIsFinishedOnlyOnceItsMonthHasPassed() {
        let origin = date(2026, 11, 6)
        #expect(WrappedPeriod.finished(origin: origin, now: date(2026, 12, 5), calendar: calendar).isEmpty)
        #expect(WrappedPeriod.finished(origin: origin, now: date(2026, 12, 6, 12), calendar: calendar).map(\.index) == [0])
        #expect(WrappedPeriod.finished(origin: origin, now: date(2027, 2, 20), calendar: calendar).map(\.index) == [2, 1, 0])
    }

    @Test func aMonthWithoutPlaysHasNoWrapped() {
        let period = WrappedPeriod(index: 0, origin: date(2026, 11, 1), calendar: calendar)
        #expect(KodaWrapped.make(period: period, history: [PlayEvent(song: song("a"), date: date(2027, 1, 1))],
                                 dailyListening: [:], calendar: calendar) == nil)
    }

    @Test func countsTheTopsAndOnlyThePeriodsOwnPlays() throws {
        let period = WrappedPeriod(index: 0, origin: date(2026, 11, 1), calendar: calendar)
        var history = [PlayEvent(song: song("old"), date: date(2026, 10, 30))]
        for day in 1...3 { history.append(PlayEvent(song: song("a", by: "X"), date: date(2026, 11, day, 20))) }
        history.append(PlayEvent(song: song("b", by: "Y"), date: date(2026, 11, 2, 21)))
        history.append(PlayEvent(song: song("c", by: "X"), date: date(2026, 11, 9, 21)))
        let daily = [Library.dayKey(date(2026, 11, 1), calendar: calendar): 600.0, Library.dayKey(date(2026, 11, 2), calendar: calendar): 300.0]
        let wrapped = try #require(KodaWrapped.make(period: period, history: history, dailyListening: daily, calendar: calendar))
        #expect(wrapped.plays == 5)
        #expect(wrapped.distinctSongs == 3)
        #expect(wrapped.topSongs.first?.song.id == "a")
        #expect(wrapped.topSongs.first?.plays == 3)
        #expect(wrapped.topArtists.first?.name == "X")
        #expect(wrapped.topArtists.first?.plays == 4)
        #expect(wrapped.seconds == 900)
        #expect(wrapped.activeDays == 4)
        #expect(wrapped.busiestDayPlays == 2)
        #expect(wrapped.peakHour == 21 || wrapped.peakHour == 20)
    }

    @Test func oneSongOnRepeatMakesALoyalistAndLateNightsAnOwl() throws {
        let period = WrappedPeriod(index: 0, origin: date(2026, 11, 1), calendar: calendar)
        let repeated = (0..<6).map { PlayEvent(song: song("a"), date: date(2026, 11, 1 + $0, 15)) }
            + (0..<4).map { PlayEvent(song: song("b\($0)"), date: date(2026, 11, 10 + $0, 15)) }
        #expect(try #require(KodaWrapped.make(period: period, history: repeated, dailyListening: [:], calendar: calendar)).personality == .loyalist)
        let late = (0..<10).map { PlayEvent(song: song("s\($0)"), date: date(2026, 11, 1 + $0, 23)) }
        #expect(try #require(KodaWrapped.make(period: period, history: late, dailyListening: [:], calendar: calendar)).personality == .nightOwl)
    }

    @Test func withoutListeningStatsTheSongsLengthsStandIn() throws {
        let period = WrappedPeriod(index: 0, origin: date(2026, 11, 1), calendar: calendar)
        let long = Song(id: "l", title: "l", artistLine: "A", duration: 100)
        let wrapped = try #require(KodaWrapped.make(period: period, history: [PlayEvent(song: long, date: date(2026, 11, 2))],
                                                    dailyListening: [:], calendar: calendar))
        #expect(wrapped.seconds == 100)
    }

    @Test func dayPlaysHasACellPerDayAndAddsUpToThePlays() throws {
        let period = WrappedPeriod(index: 0, origin: date(2026, 3, 1, 0), calendar: calendar)
        let history = [
            PlayEvent(song: song("a"), date: date(2026, 3, 1, 10)),
            PlayEvent(song: song("b"), date: date(2026, 3, 1, 11)),
            PlayEvent(song: song("c"), date: date(2026, 3, 5, 9)),
        ]
        let wrapped = try #require(KodaWrapped.make(period: period, history: history, dailyListening: [:], calendar: calendar))
        #expect(wrapped.dayPlays.count == wrapped.totalDays)
        #expect(wrapped.dayPlays.reduce(0, +) == 3)
        #expect(wrapped.dayPlays[0] == 2 && wrapped.dayPlays[4] == 1)
    }
}
