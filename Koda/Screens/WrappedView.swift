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

/// A page's content comes in piece by piece when the page is the one on screen.
private extension View {
    func reveal(_ active: Bool, _ order: Double = 0) -> some View {
        opacity(active ? 1 : 0)
            .offset(y: active ? 0 : 24)
            .scaleEffect(active ? 1 : 0.95)
            .animation(.spring(response: 0.65, dampingFraction: 0.82).delay(active ? 0.12 * order : 0), value: active)
    }
}

/// Koda Wrapped: a month of listening as full-screen pages, swiped through like stories.
struct WrappedView: View {
    let wrapped: KodaWrapped
    /// Shown early, from the settings: the month is still going.
    var isPreview = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var shareImage: Image?
    @State private var minutes = 0

    /// Three colours a page, spread over a moving mesh.
    private static let palettes: [[Color]] = [
        [.indigo, .purple, .pink], [.pink, .orange, .purple], [.teal, .green, .blue], [.blue, .indigo, .teal],
        [.orange, .pink, .indigo], [.purple, .indigo, .black], [.indigo, .purple, .pink],
    ]
    private let pageCount = 7

    var body: some View {
        ZStack {
            backdrop
            TabView(selection: $page) {
                intro.tag(0)
                time.tag(1)
                artist.tag(2)
                songs.tag(3)
                calendar.tag(4)
                habits.tag(5)
                summary.tag(6)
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
                .animation(.snappy, value: page)
                HStack {
                    if isPreview {
                        Text("Preview · month in progress")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.white.opacity(0.2), in: .capsule)
                            .padding(.leading, 16)
                    }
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
        .onChange(of: page) { _, now in
            if now == 1 {
                minutes = 0
                withAnimation(reduceMotion ? nil : .easeOut(duration: 1.6)) { minutes = Int(wrapped.seconds / 60) }
            } else {
                minutes = 0
            }
        }
        .task {
            let renderer = ImageRenderer(content: WrappedCard(wrapped: wrapped).environment(\.colorScheme, .dark))
            renderer.scale = 3
            if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
        }
    }

    private var backdrop: some View {
        let c = Self.palettes[page % Self.palettes.count]
        return TimelineView(.animation(minimumInterval: 1.0 / 15, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let a = Float(sin(t * 0.4)) * 0.12, b = Float(cos(t * 0.3)) * 0.12
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + a * 0.5, 0], [1, 0],
                [0, 0.5 + b * 0.5], [0.5 + a, 0.5 + b], [1, 0.5 - a * 0.5],
                [0, 1], [0.5 - b * 0.5, 1], [1, 1],
            ], colors: [c[0], c[1], c[2], c[2], c[0], c[1], c[1], c[2], c[0]])
        }
        .overlay(Color.black.opacity(0.18))
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: page)
    }

    private func slide(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 18) { content() }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var intro: some View {
        let on = page == 0
        return slide {
            Image(systemName: "sparkles").font(.system(size: 56))
                .symbolEffect(.pulse, isActive: on && !reduceMotion)
                .reveal(on)
            VStack(spacing: -4) {
                Text("KODA").font(.system(size: 22, weight: .bold, design: .rounded)).tracking(8).foregroundStyle(.white.opacity(0.8))
                Text("Wrapped").font(.system(size: 68, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            }
            .reveal(on, 1)
            Text(wrapped.monthName).font(.title.weight(.semibold)).reveal(on, 2)
            Text(wrapped.range).foregroundStyle(.white.opacity(0.7)).reveal(on, 3)
            Label("Swipe", systemImage: "chevron.right").font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6)).padding(.top, 40).reveal(on, 5)
        }
    }

    private var time: some View {
        let on = page == 1
        let albums = Int(wrapped.seconds / 60 / 45)
        return slide {
            Text("This month you listened for").font(.title3).reveal(on)
            VStack(spacing: 0) {
                Text(minutes, format: .number)
                    .font(.system(size: 104, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .contentTransition(.numericText(value: Double(minutes)))
                Text("minutes").font(.title2.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            }
            .reveal(on, 1)
            if albums >= 2 {
                Text("That is \(albums) albums back to back.").font(.headline).foregroundStyle(.white.opacity(0.85)).reveal(on, 2)
            }
            HStack(spacing: 12) {
                statChip("\(wrapped.plays)", "plays")
                statChip("\(wrapped.distinctSongs)", "songs")
                statChip("\(wrapped.distinctArtists)", "artists")
            }
            .padding(.top, 14)
            .reveal(on, 3)
        }
    }

    private func statChip(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.heavy).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .frame(minWidth: 84)
        .padding(.vertical, 12)
        .background(.white.opacity(0.16), in: .rect(cornerRadius: 18, style: .continuous))
    }

    private var artist: some View {
        let on = page == 2
        return slide {
            if let top = wrapped.topArtists.first {
                Text("Your top artist").font(.title3).reveal(on)
                ZStack {
                    Circle().strokeBorder(.white.opacity(0.18), lineWidth: 2).frame(width: 300, height: 300)
                    Circle().strokeBorder(.white.opacity(0.1), lineWidth: 2).frame(width: 350, height: 350)
                    ArtworkView(artwork: top.artwork, size: 240, circle: true)
                        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                }
                .frame(height: 300)
                .reveal(on, 1)
                Text(top.name).font(.system(size: 40, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(2).reveal(on, 2)
                Text(top.plays == 1 ? "1 play" : "\(top.plays) plays").font(.headline).foregroundStyle(.white.opacity(0.85)).reveal(on, 3)
                if wrapped.topArtists.count > 1 {
                    Text("Then " + wrapped.topArtists.dropFirst().prefix(3).map(\.name).joined(separator: ", "))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(2).padding(.top, 4).reveal(on, 4)
                }
            }
        }
    }

    private var songs: some View {
        let on = page == 3
        let most = max(1, wrapped.topSongs.first?.plays ?? 1)
        return slide {
            Text("Your top songs").font(.title2.weight(.bold)).reveal(on)
            if let first = wrapped.topSongs.first {
                VStack(spacing: 6) {
                    ArtworkView(artwork: first.song.artwork, size: 160)
                        .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                    Text(first.song.title).font(.title3.weight(.heavy)).lineLimit(1)
                    Text("\(first.song.artistLine) · \(first.plays == 1 ? "1 play" : "\(first.plays) plays")")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
                .reveal(on, 1)
            }
            VStack(spacing: 10) {
                ForEach(Array(wrapped.topSongs.enumerated().dropFirst()), id: \.element.song.id) { index, entry in
                    HStack(spacing: 12) {
                        Text("\(index + 1)").font(.headline.weight(.heavy).monospacedDigit()).frame(width: 22)
                        ArtworkView(artwork: entry.song.artwork, size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Capsule().fill(.white.opacity(0.75))
                                .frame(width: on ? max(12, 150 * CGFloat(entry.plays) / CGFloat(most)) : 12, height: 4)
                                .animation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.5), value: on)
                        }
                        Spacer(minLength: 0)
                        Text("\(entry.plays)").font(.subheadline.monospacedDigit()).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .reveal(on, 2)
        }
    }

    /// The month as a calendar, a square a day, brighter for the days with more plays.
    private var calendar: some View {
        let on = page == 4
        let cal = Calendar.current
        let lead = (cal.component(.weekday, from: wrapped.period.start) + 5) % 7
        let most = max(1, wrapped.dayPlays.max() ?? 1)
        return slide {
            Text("Your month in days").font(.title2.weight(.bold)).reveal(on)
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(Array("MTWTFSS".enumerated()), id: \.offset) { _, letter in
                        Text(String(letter)).font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(0..<lead, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
                    ForEach(Array(wrapped.dayPlays.enumerated()), id: \.offset) { index, plays in
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(.white.opacity(plays == 0 ? 0.1 : 0.3 + 0.7 * Double(plays) / Double(most)))
                            .aspectRatio(1, contentMode: .fit)
                            .scaleEffect(on ? 1 : 0.3)
                            .opacity(on ? 1 : 0)
                            .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(Double(index) * 0.015), value: on)
                    }
                }
            }
            .padding(.horizontal, 6)
            Text("You played music on \(wrapped.activeDays) of \(wrapped.totalDays) days.").font(.headline).reveal(on, 2)
            if let day = wrapped.busiestDay {
                Text("Busiest: \(day.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(wrapped.busiestDayPlays) plays.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.8)).reveal(on, 3)
            }
        }
    }

    private var habits: some View {
        let on = page == 5
        return slide {
            Image(systemName: wrapped.personalitySymbol).font(.system(size: 60))
                .frame(width: 130, height: 130)
                .background(.white.opacity(0.16), in: .circle)
                .symbolEffect(.bounce, value: on)
                .reveal(on)
            Text("You are").font(.title3).foregroundStyle(.white.opacity(0.8)).reveal(on, 1)
            Text(wrapped.personalityTitle).font(.system(size: 42, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1).reveal(on, 1)
            Text(wrapped.personalityLine).font(.headline).foregroundStyle(.white.opacity(0.85)).reveal(on, 2)
            if let hour = wrapped.peakHourText {
                Text("You played the most around \(hour).").font(.subheadline).foregroundStyle(.white.opacity(0.75)).padding(.top, 10).reveal(on, 3)
            }
        }
    }

    private var summary: some View {
        let on = page == 6
        return slide {
            WrappedCard(wrapped: wrapped).scaleEffect(0.78)
                .frame(height: 470)
                .reveal(on)
            if let shareImage {
                ShareLink(item: shareImage, preview: SharePreview("My Koda Wrapped", image: shareImage)) {
                    Label("Share", systemImage: "square.and.arrow.up").font(.headline).padding(.horizontal, 28).padding(.vertical, 12)
                        .background(.white, in: .capsule).foregroundStyle(.black)
                }
                .reveal(on, 2)
            }
        }
    }
}

/// The card a Wrapped is shared as: its numbers on one page, a fixed size so it looks the same wherever it goes.
struct WrappedCard: View {
    let wrapped: KodaWrapped

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("KODA WRAPPED").font(.footnote.weight(.heavy)).tracking(3)
                Spacer()
                Text(wrapped.monthName).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.white.opacity(0.85))
            if let song = wrapped.topSongs.first {
                HStack(spacing: 14) {
                    ArtworkView(artwork: song.song.artwork, size: 104)
                        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Top song").font(.caption).foregroundStyle(.white.opacity(0.7))
                        Text(song.song.title).font(.headline).lineLimit(2)
                        Text(song.song.artistLine).font(.footnote).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                    }
                }
            }
            if let top = wrapped.topArtists.first {
                HStack(spacing: 12) {
                    ArtworkView(artwork: top.artwork, size: 52, circle: true)
                    VStack(alignment: .leading) {
                        Text("Top artist").font(.caption).foregroundStyle(.white.opacity(0.7))
                        Text(top.name).font(.headline).lineLimit(1)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Top songs").font(.caption).foregroundStyle(.white.opacity(0.7))
                ForEach(Array(wrapped.topSongs.prefix(5).enumerated()), id: \.element.song.id) { index, entry in
                    HStack(spacing: 10) {
                        Text("\(index + 1)").font(.footnote.weight(.heavy).monospacedDigit()).frame(width: 16)
                        Text(entry.song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Int(wrapped.seconds / 60), format: .number).font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit()
                    Text("minutes listened").font(.caption).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Label(wrapped.personalityTitle, systemImage: wrapped.personalitySymbol).font(.footnote.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.white.opacity(0.2), in: .capsule)
                    Text("\(wrapped.plays) plays").font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 340, height: 560, alignment: .topLeading)
        .background {
            ZStack {
                LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.orange.opacity(0.55), .clear], center: .topTrailing, startRadius: 0, endRadius: 320)
                RadialGradient(colors: [.teal.opacity(0.4), .clear], center: .bottomLeading, startRadius: 0, endRadius: 300)
            }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
        }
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

/// Settings → Koda Wrapped: this month so far, ahead of time, and every month before.
struct WrappedSettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @State private var preview: KodaWrapped?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                previewCard
                WrappedArchive()
            }
            .padding(.vertical, 16)
        }
        .navigationTitle("Koda Wrapped")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $preview) { WrappedView(wrapped: $0, isPreview: true) }
    }

    @ViewBuilder
    private var previewCard: some View {
        if let current = app.wrapped.current(in: library) {
            Button { preview = current } label: {
                HStack(spacing: 14) {
                    Image(systemName: "eye.fill").font(.title)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Preview this month's Wrapped").font(.headline)
                        Text("So far, since \(current.period.start.formatted(.dateTime.day().month(.abbreviated)))")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8))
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
        } else {
            Text("Play some music and you can preview this month's Wrapped here before it is ready.")
                .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
        }
    }
}
