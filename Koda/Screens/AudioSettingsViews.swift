import KodaCore
import SwiftUI

extension StreamQuality {
    var title: String {
        switch self {
        case .high: "High Quality"
        case .dataSaver: "Data Saver"
        }
    }

    var detail: String {
        switch self {
        case .high: "AAC 128 kbps"
        case .dataSaver: "HE-AAC 48 kbps, about a third of the data"
        }
    }
}

/// Settings → Equalizer: the presets as one list with a checkmark, as Music's EQ page is.
struct EqualizerSettingsView: View {
    @Environment(Player.self) private var player

    var body: some View {
        List {
            Section { BassBoostSlider() }
            Section {
                ForEach(EqualizerPreset.allCases.filter { $0 != .custom }) { preset in
                    Button {
                        player.equalizer = preset
                    } label: {
                        HStack {
                            Text(preset.title).foregroundStyle(.primary)
                            Spacer()
                            if player.equalizer == preset {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .accessibilityAddTraits(player.equalizer == preset ? .isSelected : [])
                }
            } footer: {
                Text("The equalizer shapes every song you play, from the next moment of the one playing. Songs that are boosted are played a little quieter, so loud ones never distort.")
            }
        }
        .sensoryFeedback(.selection, trigger: player.equalizer)
        .navigationTitle("Equalizer")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings → Audio Quality: what to stream on Wi‑Fi and on mobile data, as Music splits it.
struct AudioQualitySettingsView: View {
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var player = player
        Form {
            Section {
                picker("Wi‑Fi Streaming", selection: $player.unmeteredQuality)
                picker("Mobile Data Streaming", selection: $player.meteredQuality)
            } footer: {
                Text("Data Saver streams use about a third of the data. In Low Data Mode, Koda always uses Data Saver. Downloads and songs kept as you play them are always High Quality, so a Data Saver stream isn't kept.")
            }
        }
        .navigationTitle("Audio Quality")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func picker(_ title: String, selection: Binding<StreamQuality>) -> some View {
        Picker(title, selection: selection) {
            ForEach(StreamQuality.allCases, id: \.self) { quality in
                VStack(alignment: .leading) {
                    Text(quality.title)
                    Text(quality.detail).font(.caption).foregroundStyle(.secondary)
                }
                .tag(quality)
            }
        }
        .pickerStyle(.navigationLink)
    }
}

/// One slider at the top of the Equalizer: how much bass is added. Moving it plays the Bass Boost curve
/// (the Custom preset); all the way down turns the equalizer off again.
struct BassBoostSlider: View {
    @Environment(Player.self) private var player
    /// The lows' curve a full boost follows: the Bass Booster preset's shape, doubled.
    private static let shape: [Float] = [5.5, 4.5, 3.5, 2.5, 1]

    var body: some View {
        let amount = Binding<Double>(
            get: { player.equalizer == .custom ? Double(max(0, player.customEqualizer[0]) / (Self.shape[0] * 2)) : 0 },
            set: { value in
                var bands = Array(repeating: Float(0), count: player.customEqualizer.count)
                for (index, gain) in Self.shape.enumerated() { bands[index] = gain * 2 * Float(value) }
                player.customEqualizer = bands
                player.equalizer = value == 0 ? .off : .custom
            })
        VStack(alignment: .leading) {
            HStack {
                Label("Bass Boost", systemImage: "speaker.wave.3.fill")
                Spacer()
                Text("\(Int((amount.wrappedValue * 100).rounded()))%").foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: amount, in: 0...1, step: 0.05)
        }
    }
}

/// Playback speeds, for the Now Playing menu and the Mac's settings.
enum PlaybackSpeedView {
    static let presets: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2]

    static func label(_ speed: Double) -> String {
        (speed == speed.rounded() ? String(Int(speed)) : String(format: "%g", speed)) + "×"
    }
}

/// Playback Speed in the Now Playing menu.
struct PlaybackSpeedMenu: View {
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var player = player
        Picker(selection: $player.playbackSpeed) {
            ForEach(PlaybackSpeedView.presets, id: \.self) { Text(PlaybackSpeedView.label($0)).tag($0) }
        } label: {
            Label("Playback Speed", systemImage: "gauge.with.needle")
        }
        .pickerStyle(.menu)
    }
}
