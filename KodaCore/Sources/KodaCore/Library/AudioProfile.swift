import Foundation

/// What a song sounds like, in four numbers cheap enough to compute on a phone from
/// a minute of mono audio: how fast, how bassy, how bright, how busy.
public struct AudioProfile: Codable, Hashable, Sendable {
    /// Beats per minute, folded into 80...160 (a 70 BPM rap beat reads as 140).
    public var bpm: Double
    /// Share of the energy below about 150 Hz, 0...1.
    public var bass: Double
    /// Share of the energy in the highs (roughly above 1.5 kHz), 0...1.
    public var bright: Double
    /// Hits per second (drums, syllables): high for fast rap, low for ballads.
    public var onsets: Double

    public init(bpm: Double, bass: Double, bright: Double, onsets: Double) {
        self.bpm = bpm
        self.bass = bass
        self.bright = bright
        self.onsets = onsets
    }

    /// `samples` is mono at `sampleRate`; nil when there is under ten seconds of it or it is silent.
    public static func analyze(samples: [Float], sampleRate: Double) -> AudioProfile? {
        let hop = max(1, Int(sampleRate / 40))
        let frames = samples.count / hop
        guard frames >= 400 else { return nil }
        // One-pole low-passes: ~150 Hz for the bass; two in a row at ~1 kHz, taken off the signal, for the highs.
        let lowAlpha = Float(1 - exp(-2 * Double.pi * 150 / sampleRate))
        let midAlpha = Float(1 - exp(-2 * Double.pi * 1000 / sampleRate))
        var low: Float = 0, mid: Float = 0, mid2: Float = 0
        var total = 0.0, bassEnergy = 0.0, highEnergy = 0.0
        var envelope = [Double](repeating: 0, count: frames)
        for frame in 0..<frames {
            var sum = 0.0
            for i in frame * hop..<(frame + 1) * hop {
                let x = samples[i]
                low += lowAlpha * (x - low)
                mid += midAlpha * (x - mid)
                mid2 += midAlpha * (mid - mid2)
                let high = x - mid2
                sum += Double(x * x)
                bassEnergy += Double(low * low)
                highEnergy += Double(high * high)
            }
            total += sum
            envelope[frame] = (sum / Double(hop)).squareRoot()
        }
        guard total > 1e-6 else { return nil }
        // Onset strength: how much louder each frame is than the one before.
        var onset = [Double](repeating: 0, count: frames)
        for i in 1..<frames { onset[i] = max(0, envelope[i] - envelope[i - 1]) }
        let mean = onset.reduce(0, +) / Double(frames)
        let centred = onset.map { $0 - mean }
        let variance = centred.reduce(0) { $0 + $1 * $1 } / Double(frames)
        guard variance > 1e-12 else { return nil }
        // Tempo: the lag between 60 and 200 BPM at which the onsets best repeat themselves.
        let framesPerSecond = sampleRate / Double(hop)
        let minLag = Int(framesPerSecond * 60 / 200), maxLag = min(frames / 2, Int(framesPerSecond * 60 / 60))
        guard minLag >= 2, maxLag > minLag + 2 else { return nil }
        var acf = [Double](repeating: 0, count: maxLag + 2)
        for lag in (minLag - 1)...(maxLag + 1) {
            var sum = 0.0
            for i in lag..<frames { sum += centred[i] * centred[i - lag] }
            acf[lag] = sum / Double(frames - lag)
        }
        var best = minLag
        for lag in minLag...maxLag where acf[lag] > acf[best] { best = lag }
        var lag = Double(best)
        let (a, b, c) = (acf[best - 1], acf[best], acf[best + 1])
        let curve = a - 2 * b + c
        if curve < 0 { lag += 0.5 * (a - c) / curve }
        var bpm = 60 * framesPerSecond / lag
        while bpm < 80 { bpm *= 2 }
        while bpm > 160 { bpm /= 2 }
        // Hits: local peaks of the onset strength clearly above its average, not closer than 100 ms.
        let threshold = mean + variance.squareRoot()
        let gap = max(1, Int(framesPerSecond / 10))
        var hits = 0, last = -gap
        for i in 1..<(frames - 1) where onset[i] > threshold && onset[i] >= onset[i - 1] && onset[i] > onset[i + 1] && i - last >= gap {
            hits += 1
            last = i
        }
        return AudioProfile(bpm: bpm, bass: bassEnergy / total, bright: highEnergy / total,
                            onsets: Double(hits) / (Double(frames) / framesPerSecond))
    }

    /// The same value for each field in the middle of the profiles: robust to one odd song.
    public static func centre(of profiles: [AudioProfile]) -> AudioProfile? {
        guard !profiles.isEmpty else { return nil }
        func median(_ values: [Double]) -> Double {
            let s = values.sorted()
            return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        return AudioProfile(bpm: median(profiles.map(\.bpm)), bass: median(profiles.map(\.bass)),
                            bright: median(profiles.map(\.bright)), onsets: median(profiles.map(\.onsets)))
    }

    /// Whether `self` is within reach of `centre`, `wideness` 0 (strict) ... 1 (wide). Tempo
    /// counts half and double time as the same; one field may miss at the widest setting.
    public func fits(_ centre: AudioProfile, wideness: Double) -> Bool {
        let w = min(1, max(0, wideness))
        let folded = [bpm / 2, bpm, bpm * 2].min { abs($0 - centre.bpm) < abs($1 - centre.bpm) } ?? bpm
        let misses = [
            abs(folded - centre.bpm) / centre.bpm > 0.08 + 0.2 * w,
            abs(bass - centre.bass) > 0.1 + 0.25 * w,
            abs(bright - centre.bright) > 0.1 + 0.25 * w,
            abs(onsets - centre.onsets) > 1 + 2.5 * w,
        ].filter { $0 }.count
        return misses <= (w > 0.75 ? 1 : 0)
    }
}
