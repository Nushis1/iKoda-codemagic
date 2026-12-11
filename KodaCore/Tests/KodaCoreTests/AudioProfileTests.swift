import Foundation
import Testing
@testable import KodaCore

@Suite struct AudioProfileTests {
    private let rate = 8000.0

    /// A decaying 1 kHz burst on every beat of `bpm`, for `seconds`.
    private func clicks(bpm: Double, seconds: Double = 30) -> [Float] {
        var out = [Float](repeating: 0, count: Int(seconds * rate))
        let period = 60 / bpm * rate
        var next = 0.0
        while Int(next) < out.count {
            for n in 0..<800 where Int(next) + n < out.count {
                out[Int(next) + n] = Float(exp(-Double(n) / 120) * sin(2 * .pi * 1000 * Double(n) / rate))
            }
            next += period
        }
        return out
    }

    private func tone(_ hz: Double, seconds: Double = 20) -> [Float] {
        (0..<Int(seconds * rate)).map { Float(sin(2 * .pi * hz * Double($0) / rate)) }
    }

    @Test func findsTheTempoOfAClickTrack() throws {
        let profile = try #require(AudioProfile.analyze(samples: clicks(bpm: 120), sampleRate: rate))
        #expect(abs(profile.bpm - 120) < 4)
    }

    @Test func slowTempoIsFoldedIntoRange() throws {
        let profile = try #require(AudioProfile.analyze(samples: clicks(bpm: 70), sampleRate: rate))
        #expect(profile.bpm >= 80 && profile.bpm <= 160)
        #expect(abs(profile.bpm - 140) < 6)
    }

    @Test func separatesBassFromBrightness() throws {
        let deep = try #require(AudioProfile.analyze(samples: tone(60) + clicks(bpm: 100, seconds: 1), sampleRate: rate))
        let thin = try #require(AudioProfile.analyze(samples: tone(3500) + clicks(bpm: 100, seconds: 1), sampleRate: rate))
        #expect(deep.bass > 0.6 && deep.bright < 0.2)
        #expect(thin.bright > 0.6 && thin.bass < 0.2)
    }

    @Test func tooShortOrSilentIsNil() {
        #expect(AudioProfile.analyze(samples: tone(100, seconds: 3), sampleRate: rate) == nil)
        #expect(AudioProfile.analyze(samples: [Float](repeating: 0, count: 20 * 8000), sampleRate: rate) == nil)
    }

    @Test func fitsFoldsHalfTimeAndWidenWithTheSlider() {
        let centre = AudioProfile(bpm: 140, bass: 0.5, bright: 0.2, onsets: 4)
        #expect(AudioProfile(bpm: 70, bass: 0.5, bright: 0.2, onsets: 4).fits(centre, wideness: 0))
        let off = AudioProfile(bpm: 140, bass: 0.5, bright: 0.2, onsets: 8)
        #expect(!off.fits(centre, wideness: 0.5))
        #expect(off.fits(centre, wideness: 1))
    }

    @Test func centreIsTheMedian() {
        let a = AudioProfile(bpm: 90, bass: 0.1, bright: 0.1, onsets: 1)
        let b = AudioProfile(bpm: 100, bass: 0.2, bright: 0.2, onsets: 2)
        let c = AudioProfile(bpm: 150, bass: 0.9, bright: 0.9, onsets: 9)
        #expect(AudioProfile.centre(of: [a, b, c]) == b)
    }
}
