import AVFoundation
import KodaCore

/// Listens to songs for a Personal Radio: decodes a minute of one to mono samples and asks
/// `AudioProfile` what it sounds like. Anything it cannot read gives nil, never an error.
nonisolated enum RadioAnalysis {
    private static let rate = 11_025.0
    private static let seconds = 50.0

    /// A song's file held whole (a seed, downloaded): the minute from a third of the way in.
    static func profile(ofFile url: URL, skipping: Bool) async -> AudioProfile? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let length = try? await asset.load(.duration).seconds, length.isFinite, length > 0,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let start = skipping && length > 120 ? length / 3 : 0
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                       duration: CMTime(seconds: seconds, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            AVNumberOfChannelsKey: 1, AVSampleRateKey: rate,
        ])
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        var samples: [Float] = []
        while let buffer = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(buffer) {
            let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            var chunk = [Float](repeating: 0, count: count)
            guard CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size,
                                             destination: &chunk) == kCMBlockBufferNoErr else { break }
            samples += chunk
            if Double(samples.count) >= rate * seconds { break }
        }
        return AudioProfile.analyze(samples: samples, sampleRate: rate)
    }

    /// A song not held: the opening of its light stream, which is enough for tempo and tone.
    static func profile(ofCandidate song: Song, music: YouTubeMusic) async -> AudioProfile? {
        guard let stream = try? await music.stream(for: song.id, quality: .dataSaver) else { return nil }
        var request = URLRequest(url: stream.url, timeoutInterval: 15)
        request.setValue("bytes=0-499999", forHTTPHeaderField: "Range")
        request.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode, status == 206 || status == 200 else { return nil }
        let file = FileManager.default.temporaryDirectory.appending(path: "radio-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? data.prefix(500_000).write(to: file)) != nil else { return nil }
        return await profile(ofFile: file, skipping: false)
    }
}
