import Foundation
import Testing
@testable import KodaCore

@Suite struct PersonalRadioTests {
    private func song(_ id: String, by artist: String = "A") -> Song {
        Song(id: id, title: id, artistLine: artist)
    }

    @Test func likesBecomeSeedsAndTurnDownsAreRememberedOnce() {
        var radio = PersonalRadio(name: "Rap")
        radio.rate(song("a", by: "X"), liked: true)
        radio.rate(song("b", by: "Y"), liked: false)
        radio.rate(song("b", by: "Y"), liked: true)
        #expect(radio.seeds.map(\.id) == ["a"])
        #expect(radio.rejected == ["b"])
        #expect(radio.hasRated(song("b")))
        #expect(!radio.isReady)
    }

    @Test func aRadioIsReadyAfterEnoughLikes() {
        var radio = PersonalRadio(name: "Rap")
        for index in 0..<PersonalRadio.minSeeds { radio.rate(song("s\(index)"), liked: true) }
        #expect(radio.isReady)
    }

    @Test func twoTurnDownsStopAnArtist() {
        var radio = PersonalRadio(name: "Rap")
        radio.rate(song("a", by: "X"), liked: false)
        #expect(!radio.avoids(song("other", by: "X")))
        radio.rate(song("b", by: "X"), liked: false)
        #expect(radio.avoids(song("other", by: "X")))
    }

    @Test func theQueueLeavesOutSeedsRejectedHiddenAndKnownAndPutsAgreementFirst() {
        var radio = PersonalRadio(name: "Rap")
        radio.rate(song("seed"), liked: true)
        radio.rate(song("no", by: "N"), liked: false)
        let radios = [
            [song("seed"), song("one", by: "B"), song("no", by: "N"), song("hid", by: "H"), song("known", by: "K")],
            [song("two", by: "C"), song("one", by: "B")],
        ]
        let queue = radio.queue(from: radios, known: ["known"], isHidden: { $0.id == "hid" })
        #expect(queue.map(\.id) == ["one", "two"])
    }

    @Test func noMoreThanThreeFromOneArtist() {
        let radio = PersonalRadio(name: "Rap")
        let radios = [(0..<6).map { song("s\($0)", by: "Same") } + [song("other", by: "Else")]]
        let queue = radio.queue(from: radios)
        #expect(queue.filter { Taste.leadArtist($0) == "Same" }.count == 3)
        #expect(queue.contains { $0.id == "other" })
    }

    @Test func aRadioFromAnOlderSaveStillDecodes() throws {
        let id = UUID()
        let json = "{\"id\":\"\(id.uuidString)\",\"name\":\"Old\"}"
        let radio = try JSONDecoder().decode(PersonalRadio.self, from: Data(json.utf8))
        #expect(radio.name == "Old" && radio.seeds.isEmpty && radio.searchWords == "Old")
    }

    @Test func reactionsTeachTheRadio() {
        var radio = PersonalRadio(name: "Rap")
        radio.react(song("skip", by: "X"), .skipped, fitSound: true)
        #expect(radio.rejected == ["skip"])
        #expect(radio.wideness < 0.5)
        radio.react(song("ok", by: "Y"), .finished, fitSound: false)
        #expect(radio.seeds.map(\.id) == ["ok"])
        #expect(abs(radio.wideness - 0.5) < 0.001)
        radio.react(song("skip2", by: "X"), .skipped, fitSound: nil)
        #expect(radio.avoids(song("other", by: "X")))
    }

    @Test func aRadioWithoutStyleAcceptsAnything() {
        var radio = PersonalRadio(name: "Rap")
        let odd = AudioProfile(bpm: 90, bass: 0, bright: 1, onsets: 0)
        #expect(radio.accepts(odd))
        for id in ["a", "b"] {
            radio.rate(song(id), liked: true)
            radio.setProfile(AudioProfile(bpm: 140, bass: 0.5, bright: 0.2, onsets: 4), for: song(id))
        }
        #expect(!radio.accepts(odd))
    }
}
