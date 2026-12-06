import KodaCore
import SwiftUI

/// The Wrapped's story pages and its share card.
private extension KodaWrapped {
    var monthName: String {
        period.start.addingTimeInterval(period.end.timeIntervalSince(period.start) / 2).formatted(.dateTime.month(.wide))
    }

    var range: String {
        let last = period.end.addingTimeInterval(-1)
        return "\(period.start.formatted(.dateTime.day().month(.abbreviated))) – \(last.formatted(.dateTime.day().month(.abbreviated)))"
    }

    var personalityTitle: String {
        switch personality {
        case .nightOwl: "Night Owl"
        case .earlyBird: "Early Bird"
        case .loyalist: "The Loyalist"
        case .explorer: "The Explorer"
        case .steady: "Steady Listener"
        }
    }

    var personalityLine: String {
        switch personality {
        case .nightOwl: "Most of your music played after dark."
        case .earlyBird: "Your music started with the morning."
        case .loyalist: "One song carried your month, and you never let go."
        case .explorer: "Nearly every play was something different."
        case .steady: "Music was part of your days, all month long."
        }
    }

    var personalitySymbol: String {
        switch personality {
        case .nightOwl: "moon.stars.fill"
        case .earlyBird: "sunrise.fill"
        case .loyalist: "repeat"
        case .explorer: "safari.fill"
        case .steady: "waveform"
        }
    }

    var peakHourText: String? {
        guard let peakHour else { return nil }
        return String(format: "%02d:00", peakHour)
    }
}

/// Koda Wrapped: a month of listening as full-screen pages, swiped through like stories.
struct WrappedView: View {
    let wrapped: KodaWrapped
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var shareImage: Image?

    private static let palettes: [[Color]] = [
        [.indigo, .purple], [.pink, .orange], [.teal, .green], [.blue, .indigo], [.purple, .pink], [.black, .indigo],
    ]
    private let pageCount = 6

    var body: some View {
        ZStack {
            LinearGradient(colors: Self.palettes[page % Self.palettes.count], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.5), value: page)
            TabView(selection: $page) {
                intro.tag(0)
                time.tag(1)
                artist.tag(2)
                songs.tag(3)
                habits.tag(4)
                summary.tag(5)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            VStack {
                HStack(spacing: 4) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Capsule().fill(.white.opacity(index <= page ? 0.95 : 0.3)).frame(height: 3)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                HStack {
                    Spacer()
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(.black.opacity(0.25), in: .circle)
                        .padding(.trailing, 16)
                }
                Spacer()
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .task {
            let renderer = ImageRenderer(content: WrappedCard(wrapped: wrapped).environment(\.colorScheme, .dark))
            renderer.scale = 3
            if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
        }
    }

    private func slide(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 18) { content() }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var intro: some View {
        slide {
            Image(systemName: "sparkles").font(.system(size: 54))
            Text("Your Koda Wrapped").font(.system(size: 40, weight: .heavy, design: .rounded))
            Text(wrapped.monthName).font(.title.weight(.semibold))
            Text(wrapped.range).foregroundStyle(.white.opacity(0.7))
            Text("Swipe").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.6)).padding(.top, 40)
        }
    }

    private var time: some View {
        slide {
            Text("You listened for").font(.title3)
            Text(wrapped.seconds.listeningText).font(.system(size: 52, weight: .heavy, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
            Text("\(wrapped.plays) plays · \(wrapped.distinctSongs) different songs · \(wrapped.distinctArtists) artists")
                .font(.headline).foregroundStyle(.white.opacity(0.85))
        }
    }

    private var artist: some View {
        slide {
            if let top = wrapped.topArtists.first {
                Text("Your top artist").font(.title3)
                ArtworkView(artwork: top.artwork, size: 220, circle: true)
                    .shadow(radius: 20)
                Text(top.name).font(.system(size: 36, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(2)
                Text(top.plays == 1 ? "1 play" : "\(top.plays) plays").foregroundStyle(.white.opacity(0.8))
                if wrapped.topArtists.count > 1 {
                    Text("Then " + wrapped.topArtists.dropFirst().prefix(3).map(\.name).joined(separator: ", "))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(2).padding(.top, 8)
                }
            }
        }
    }

    private var songs: some View {
        slide {
            Text("Your top songs").font(.title2.weight(.bold))
            VStack(spacing: 12) {
                ForEach(Array(wrapped.topSongs.enumerated()), id: \.element.song.id) { index, entry in
                    HStack(spacing: 12) {
                        Text("\(index + 1)").font(.title3.weight(.heavy).monospacedDigit()).frame(width: 26)
                        ArtworkView(artwork: entry.song.artwork, size: index == 0 ? 72 : 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.song.title).font(index == 0 ? .headline : .subheadline.weight(.semibold)).lineLimit(1)
                            Text("\(entry.song.artistLine) · \(entry.plays == 1 ? "1 play" : "\(entry.plays) plays")")
                                .font(.caption).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private var habits: some View {
        slide {
            Image(systemName: wrapped.personalitySymbol).font(.system(size: 54))
            Text(wrapped.personalityTitle).font(.system(size: 36, weight: .heavy, design: .rounded))
            Text(wrapped.personalityLine).font(.headline).foregroundStyle(.white.opacity(0.85))
            VStack(spacing: 6) {
                Text("You played music on \(wrapped.activeDays) of \(wrapped.totalDays) days.")
                if let day = wrapped.busiestDay {
                    Text("Your busiest day was \(day.formatted(.dateTime.weekday(.wide).day().month(.wide))), with \(wrapped.busiestDayPlays) plays.")
                }
                if let hour = wrapped.peakHourText { Text("You played the most around \(hour).") }
            }
            .font(.subheadline).foregroundStyle(.white.opacity(0.8)).padding(.top, 12)
        }
    }

    private var summary: some View {
        slide {
            WrappedCard(wrapped: wrapped).scaleEffect(0.78)
                .frame(height: 520)
            if let shareImage {
                ShareLink(item: shareImage, preview: SharePreview("My Koda Wrapped", image: shareImage)) {
                    Label("Share", systemImage: "square.and.arrow.up").font(.headline).padding(.horizontal, 28).padding(.vertical, 12)
                        .background(.white, in: .capsule).foregroundStyle(.black)
                }
            }
        }
    }
}

/// The card a Wrapped is shared as: its numbers on one page, a fixed size so it looks the same wherever it goes.
struct WrappedCard: View {
    let wrapped: KodaWrapped

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Koda Wrapped").font(.title3.weight(.heavy))
                Spacer()
                Text(wrapped.monthName).font(.subheadline.weight(.semibold))
            }
            if let top = wrapped.topArtists.first {
                HStack(spacing: 12) {
                    ArtworkView(artwork: top.artwork, size: 64, circle: true)
                    VStack(alignment: .leading) {
                        Text("Top artist").font(.caption).foregroundStyle(.white.opacity(0.7))
                        Text(top.name).font(.headline).lineLimit(1)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Top songs").font(.caption).foregroundStyle(.white.opacity(0.7))
                ForEach(Array(wrapped.topSongs.prefix(5).enumerated()), id: \.element.song.id) { index, entry in
                    Text("\(index + 1)  \(entry.song.title)").font(.subheadline.weight(.semibold)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            HStack {
                VStack(alignment: .leading) {
                    Text(wrapped.seconds.listeningText).font(.title2.weight(.heavy))
                    Text("listened").font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(wrapped.personalityTitle).font(.headline)
                    Text("\(wrapped.plays) plays").font(.caption).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 340, height: 520, alignment: .topLeading)
        .background(LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 28))
    }
}

/// A card on Home when a new Koda Wrapped is ready.
struct WrappedBanner: View {
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @State private var presented: KodaWrapped?

    var body: some View {
        Group {
            if let ready = app.wrapped.pending(in: library) {
                Button { presented = ready } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.title)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your Koda Wrapped is ready").font(.headline)
                            Text(ready.range).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(16)
                    .background(LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
        .fullScreenCover(item: $presented, onDismiss: nil) { wrapped in
            WrappedView(wrapped: wrapped)
                .onDisappear { app.wrapped.markSeen(wrapped.period) }
        }
    }
}

/// Stats → Koda Wrapped: every month so far.
struct WrappedArchive: View {
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @State private var presented: KodaWrapped?

    var body: some View {
        let months = app.wrapped.archive(in: library)
        let first = app.wrapped.entry.flatMap { Calendar.current.date(byAdding: .month, value: 1, to: $0.start) } ?? .now
        VStack(alignment: .leading, spacing: 10) {
            Text("Koda Wrapped").font(.title3.weight(.bold))
            if months.isEmpty {
                Text(app.wrapped.entry == nil
                     ? "Play some music. Your first Wrapped arrives a month after you start."
                     : "Your first Wrapped arrives a month after your first play, on \(first.formatted(.dateTime.day().month(.wide))), then every month.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(months, id: \.period.id) { month in
                    Button { presented = month } label: {
                        HStack {
                            Image(systemName: "sparkles").foregroundStyle(.tint)
                            VStack(alignment: .leading) {
                                Text(month.monthName).font(.headline)
                                Text("\(month.range) · \(month.seconds.listeningText)").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
        .fullScreenCover(item: $presented) { wrapped in
            WrappedView(wrapped: wrapped)
                .onDisappear { app.wrapped.markSeen(wrapped.period) }
        }
    }
}

extension KodaWrapped: @retroactive Identifiable {
    public var id: Int { period.id }
}
