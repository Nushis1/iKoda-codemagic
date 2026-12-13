import KodaCore
import SwiftUI

/// The player's two looks on the phone: Classic, and Modern with pills across the top, the
/// cover as a rounded square, a thumbs row with a waveform below the transport.
enum PlayerStyle: String, CaseIterable, Identifiable {
    case classic, modern

    var id: Self { self }
    var title: String { self == .classic ? "Classic" : "Modern" }
}

/// Bars that move while music plays and rest when it stops: the Modern player's decoration.
struct PlayerWaveform: View {
    let isPlaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !isPlaying || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<27, id: \.self) { index in
                    let centre = 1 - abs(Double(index) - 13) / 13.5
                    let wobble = isPlaying ? (sin(t * 4 + Double(index) * 0.9) + 1) / 2 : 0.5
                    Capsule()
                        .fill(.white.opacity(0.35 + 0.45 * centre))
                        .frame(width: 3, height: 4 + 30 * centre * (0.35 + 0.65 * wobble))
                }
            }
            .frame(height: 38)
        }
        .accessibilityHidden(true)
    }
}

/// A small drawing of a player, for choosing between the looks in Settings.
struct PlayerStylePreview: View {
    let style: PlayerStyle

    var body: some View {
        VStack(spacing: 7) {
            if style == .modern {
                HStack(spacing: 4) {
                    Circle().fill(.white.opacity(0.25)).frame(width: 12, height: 12)
                    Spacer()
                    ForEach(["Queue", "Lyrics"], id: \.self) { name in
                        Text(name).font(.system(size: 6, weight: .semibold))
                            .padding(.horizontal, 5).padding(.vertical, 2.5)
                            .background(.white.opacity(0.22), in: .capsule)
                    }
                    Spacer()
                    Circle().fill(.white.opacity(0.25)).frame(width: 12, height: 12)
                }
            } else {
                Capsule().fill(.white.opacity(0.4)).frame(width: 26, height: 3).padding(.top, 2)
            }
            RoundedRectangle(cornerRadius: style == .modern ? 9 : 6, style: .continuous)
                .fill(LinearGradient(colors: [.orange, .red.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .aspectRatio(1, contentMode: .fit)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(.white).frame(width: 46, height: 4)
                    Capsule().fill(.white.opacity(0.5)).frame(width: 30, height: 3)
                }
                Spacer()
                if style == .modern { Image(systemName: "plus").font(.system(size: 7)) }
                Image(systemName: "heart").font(.system(size: 7))
            }
            Capsule().fill(.white.opacity(0.3)).frame(height: 2.5)
            HStack(spacing: 10) {
                if style == .modern { Image(systemName: "shuffle").font(.system(size: 6)) }
                Image(systemName: "backward.fill").font(.system(size: 8))
                Circle().fill(.white).frame(width: 18, height: 18)
                    .overlay { Image(systemName: "pause.fill").font(.system(size: 7)).foregroundStyle(.black) }
                Image(systemName: "forward.fill").font(.system(size: 8))
                if style == .modern { Image(systemName: "repeat").font(.system(size: 6)) }
            }
            if style == .modern {
                HStack {
                    Image(systemName: "hand.thumbsdown").font(.system(size: 7))
                    Spacer()
                    HStack(spacing: 1.5) {
                        ForEach(0..<13, id: \.self) { i in
                            Capsule().fill(.white.opacity(0.6)).frame(width: 1.5, height: 3 + CGFloat(8 - abs(i - 6)))
                        }
                    }
                    Spacer()
                    Image(systemName: "hand.thumbsup").font(.system(size: 7))
                }
            } else {
                HStack {
                    Image(systemName: "quote.bubble")
                    Spacer()
                    Image(systemName: "airplayaudio")
                    Spacer()
                    Image(systemName: "list.bullet")
                }
                .font(.system(size: 7))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(width: 128, height: 232)
        .background(LinearGradient(colors: [Color(red: 0.55, green: 0.3, blue: 0.1), Color(red: 0.2, green: 0.08, blue: 0.05)],
                                   startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Settings → Music Player: the two looks side by side, tapped to choose.
struct PlayerStyleView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var settings = app.settings
        VStack(spacing: 24) {
            HStack(alignment: .top, spacing: 20) {
                ForEach(PlayerStyle.allCases) { style in
                    let chosen = settings.playerStyle == style
                    Button { withAnimation(.snappy) { settings.playerStyle = style } } label: {
                        VStack(spacing: 10) {
                            PlayerStylePreview(style: style)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(Color.accentColor, lineWidth: chosen ? 3 : 0)
                                }
                                .scaleEffect(chosen ? 1 : 0.95)
                            Label(style.title, systemImage: chosen ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(chosen ? Color.accentColor : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.top, 24)
            Text("Modern puts Queue and Lyrics at the top, shows the cover as a rounded square, and adds shuffle, repeat, thumbs and a waveform. A thumb up means more songs like it, a thumb down means fewer (it skips the song and keeps it out); neither adds to Liked Songs, the heart does. Classic is the player as it was. Lyrics and the queue follow the chosen look too. On the iPad and Mac the player keeps its wide layout.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .navigationTitle("Music Player")
        .navigationBarTitleDisplayMode(.inline)
    }
}
