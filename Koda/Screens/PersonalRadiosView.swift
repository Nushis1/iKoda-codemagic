import KodaCore
import SwiftUI

/// Library → Personal Radios: radios the listener taught by rating songs.
struct PersonalRadiosView: View {
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var creating = false
    @State private var rating: RatingTarget?
    @State private var tuning: RatingTarget?
    @State private var starting: UUID?
    @State private var failed = false

    struct RatingTarget: Identifiable { let id: UUID }

    private var radios: PersonalRadios { app.radios }

    var body: some View {
        List {
            ForEach(radios.radios) { radio in
                HStack(spacing: 14) {
                    RadioMark(name: radio.name).frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(radio.name).font(.headline)
                        Text(radio.isReady ? "\(radio.seeds.count) liked songs" + (radio.style == nil ? "" : " · sound learned") : "Rate songs to start it")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if starting == radio.id {
                        ProgressView()
                    } else if radio.isReady {
                        Button("Play", systemImage: "play.fill") { play(radio) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                    } else {
                        Button("Rate") { rating = RatingTarget(id: radio.id) }
                            .buttonStyle(.glass)
                    }
                }
                .contentShape(.rect)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { radios.delete(radio.id) }
                    Button("Sound", systemImage: "slider.horizontal.3") { tuning = RatingTarget(id: radio.id) }
                }
                .contextMenu {
                    Button("Rate More Songs", systemImage: "hand.thumbsup") { rating = RatingTarget(id: radio.id) }
                    Button("Strict or Wide", systemImage: "slider.horizontal.3") { tuning = RatingTarget(id: radio.id) }
                    Button("Delete Radio", systemImage: "trash", role: .destructive) { radios.delete(radio.id) }
                }
            }
        }
        .overlay {
            if radios.radios.isEmpty {
                ContentUnavailableView {
                    Label("No Personal Radios", systemImage: "dot.radiowaves.left.and.right")
                } description: {
                    Text("Name a radio, rate a few songs, and Koda plays more like the ones you liked.")
                } actions: {
                    Button("New Radio") { creating = true }.buttonStyle(.glass)
                }
            }
        }
        .navigationTitle("Personal Radios")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Radio", systemImage: "plus") { creating = true }
                    .disabled(!radios.canMakeAnother)
            }
        }
        .sheet(isPresented: $creating) {
            NewRadioSheet { radio in rating = RatingTarget(id: radio.id) }
        }
        .sheet(item: $rating) { target in
            RadioRatingView(radioID: target.id).appEnvironment(app)
        }
        .sheet(item: $tuning) { target in
            RadioSoundSheet(radioID: target.id)
        }
        .alert("Couldn't Start the Radio", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Koda found no songs for it right now. Check your connection, or rate more songs.")
        }
    }

    private func play(_ radio: PersonalRadio) {
        starting = radio.id
        Task {
            let started = await radios.play(radio.id, player: player, music: app.music, library: library)
            starting = nil
            if started { app.isNowPlayingPresented = true } else { failed = true }
        }
    }
}

/// How far from the liked songs' sound the radio may go.
private struct RadioSoundSheet: View {
    let radioID: UUID
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Slider(value: Binding(get: { app.radios.radio(radioID)?.wideness ?? 0.5 },
                                          set: { app.radios.setWideness($0, for: radioID) }), in: 0...1) {
                        Text("Strict or Wide")
                    } minimumValueLabel: { Text("Strict") } maximumValueLabel: { Text("Wide") }
                } footer: {
                    Text("Strict plays only songs that sound like the ones you liked: tempo, bass, brightness. Wide lets more through. The radio also nudges this itself when you skip or finish songs, and songs you skip early are never played again.")
                }
            }
            .navigationTitle(app.radios.radio(radioID)?.name ?? "Radio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

/// A radio's cover: a soft gradient from its name, with its first letter.
struct RadioMark: View {
    let name: String

    var body: some View {
        let hue = Double(name.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.9),
                                          Color(hue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.6)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Text(name.prefix(1).uppercased())
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .accessibilityHidden(true)
    }
}

/// The Radio tab's shelf of the listener's own radios: tap one to play it, "New" to make another.
struct PersonalRadiosShelf: View {
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var starting: UUID?
    @State private var failed = false
    @State private var rating: PersonalRadiosView.RatingTarget?
    @State private var creating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Personal Radios", strapline: "Taught by the songs you like", seeAll: .personalRadios)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(app.radios.radios) { radio in
                        Button { open(radio) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                RadioMark(name: radio.name)
                                    .frame(width: 128, height: 128)
                                    .overlay { if starting == radio.id { ProgressView().tint(.white) } }
                                Text(radio.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(radio.isReady ? "\(radio.seeds.count) songs" : "Rate songs")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            .frame(width: 128, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    if app.radios.canMakeAnother {
                        Button { creating = true } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                                    .frame(width: 128, height: 128)
                                    .overlay { Image(systemName: "plus").font(.title2).foregroundStyle(.secondary) }
                                Text("New Radio").font(.subheadline.weight(.semibold))
                                Text(" ").font(.footnote)
                            }
                            .frame(width: 128, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, Platform.isMac ? 0 : 20, for: .scrollContent)
            .padding(.horizontal, Platform.isMac ? 0 : -20)
        }
        .sheet(isPresented: $creating) {
            NewRadioSheet { radio in rating = PersonalRadiosView.RatingTarget(id: radio.id) }
        }
        .sheet(item: $rating) { target in
            RadioRatingView(radioID: target.id).appEnvironment(app)
        }
        .alert("Couldn't Start the Radio", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Koda found no songs for it right now. Check your connection, or rate more songs.")
        }
    }

    private func open(_ radio: PersonalRadio) {
        guard radio.isReady else { rating = PersonalRadiosView.RatingTarget(id: radio.id); return }
        starting = radio.id
        Task {
            let started = await app.radios.play(radio.id, player: player, music: app.music, library: library)
            starting = nil
            if started { app.isNowPlayingPresented = true } else { failed = true }
        }
    }
}

struct NewRadioSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var hint = ""
    let created: (PersonalRadio) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, such as Street Rap", text: $name)
                    TextField("Search words (optional)", text: $hint)
                } footer: {
                    Text("Koda finds a few songs with these words for you to rate. Without them it uses the name.")
                }
            }
            .navigationTitle("New Radio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        if let radio = app.radios.create(name: name, hint: hint) {
                            dismiss()
                            created(radio)
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Rating

/// The songs of the rating round: from a search of the radio's words at first, then from the
/// radios of the songs liked so far.
@MainActor
@Observable
final class RadioRatingModel {
    private(set) var deck: [TasteModel.Card] = []
    private(set) var failed = false
    private let radioID: UUID
    @ObservationIgnored private var refilling = false
    @ObservationIgnored private var inDeck = Set<String>()

    init(radioID: UUID) {
        self.radioID = radioID
    }

    var current: TasteModel.Card? { deck.first }
    var next: TasteModel.Card? { deck.count > 1 ? deck[1] : nil }

    func start(app: AppModel, library: Library) async {
        guard deck.isEmpty else { return }
        await refill(app: app, library: library)
    }

    func answer(liked: Bool, app: AppModel, library: Library) {
        guard let card = deck.first else { return }
        app.radios.rate(card.song, liked: liked, in: radioID)
        deck.removeFirst()
        if deck.count < 5 { Task { await refill(app: app, library: library) } }
    }

    private func refill(app: AppModel, library: Library) async {
        guard !refilling, let radio = app.radios.radio(radioID) else { return }
        refilling = true
        failed = false
        defer { refilling = false }
        let music = app.music
        var lists: [[Song]] = []
        if radio.seeds.isEmpty {
            let found = (try? await music.search(radio.searchWords, filter: .songs).songs) ?? []
            lists.append(found)
            for song in found.prefix(2) {
                lists.append(((try? await music.radio(for: song.id))?.songs ?? []).filter { $0.id != song.id })
            }
        } else {
            for seed in radio.seeds.shuffled().prefix(3) {
                lists.append(((try? await music.radio(for: seed.id))?.songs ?? []).filter { $0.id != seed.id })
            }
        }
        // The radio may have taken more answers while the songs were coming.
        let current = app.radios.radio(radioID) ?? radio
        var perArtist: [String: Int] = [:]
        let fresh = TasteModel.interleave(lists).filter { song in
            guard !song.isVideo, !current.hasRated(song), !current.avoids(song), !library.isHidden(song),
                  inDeck.insert(song.id).inserted else { return false }
            let artist = Taste.leadArtist(song)
            perArtist[artist, default: 0] += 1
            return perArtist[artist]! <= 2
        }.prefix(12)
        deck += fresh.map { TasteModel.Card(song: $0, reason: radio.seeds.isEmpty ? radio.searchWords : "Like your \(radio.name) songs") }
        failed = deck.isEmpty
    }
}

/// Rate songs for a radio: right if it fits, left if it doesn't. A few seconds of the top song play.
struct RadioRatingView: View {
    let radioID: UUID
    @Environment(AppModel.self) private var app
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: RadioRatingModel
    @State private var preview: TastePreview?
    @State private var drag: CGSize = .zero
    @State private var cardArea: CGSize = .zero

    private static let threshold: CGFloat = 110

    init(radioID: UUID) {
        self.radioID = radioID
        _model = State(initialValue: RadioRatingModel(radioID: radioID))
    }

    private var radio: PersonalRadio? { app.radios.radio(radioID) }
    private var cardWidth: CGFloat {
        cardArea == .zero ? 0 : max(160, min(cardArea.width, cardArea.height - 170))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(progress).font(.footnote).foregroundStyle(.secondary)
                if let card = model.current {
                    cards(top: card)
                        .frame(width: cardWidth)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { cardArea = $0 }
                    HStack(spacing: 40) {
                        DeckButton(systemImage: "xmark", label: "Not for this radio", tint: .secondary) { answer(liked: false) }
                        DeckButton(systemImage: "heart.fill", label: "Fits this radio", tint: .pink, large: true) { answer(liked: true) }
                    }
                } else if model.failed {
                    ContentUnavailableView("No Songs Right Now", systemImage: "wifi.slash",
                                           description: Text("Check your connection and try again."))
                } else {
                    ProgressView("Finding songs…").frame(maxHeight: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .navigationTitle(radio?.name ?? "Radio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(radio?.isReady != true)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task {
            if preview == nil { preview = TastePreview(music: app.music) }
            await model.start(app: app, library: library)
            playTop()
        }
        .onChange(of: model.current?.id) { playTop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { preview?.stop() } }
        .onDisappear { preview?.stop() }
    }

    private var progress: String {
        let liked = radio?.seeds.count ?? 0
        if liked >= PersonalRadio.minSeeds { return "\(liked) liked. Rate more for a better radio, or tap Done." }
        return "Like \(PersonalRadio.minSeeds - liked) more to start the radio"
    }

    private func playTop() {
        guard scenePhase == .active else { return }
        preview?.play(model.current?.song, pausing: player)
    }

    private func cards(top card: TasteModel.Card) -> some View {
        ZStack {
            if let upcoming = model.next {
                DeckCardView(card: upcoming, state: .waiting)
                    .scaleEffect(0.94).offset(y: 14).opacity(0.6)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            DeckCardView(card: card, state: preview?.playingID == card.id ? (preview?.isLoading == true ? .loading : .playing) : .waiting)
                .overlay(alignment: .topLeading) { stamp("heart.fill", .pink).opacity(strength(positive: true)) }
                .overlay(alignment: .topTrailing) { stamp("xmark", .red).opacity(strength(positive: false)) }
                .offset(drag)
                .rotationEffect(.degrees(Double(drag.width / 22)), anchor: .bottom)
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation }
                        .onEnded { value in
                            let width = value.translation.width, predicted = value.predictedEndTranslation.width
                            if width > Self.threshold || predicted > Self.threshold * 1.4 { fly(liked: true) }
                            else if width < -Self.threshold || predicted < -Self.threshold * 1.4 { fly(liked: false) }
                            else { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { drag = .zero } }
                        }
                )
                .id(card.id)
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Fits this radio") { answer(liked: true) }
                .accessibilityAction(named: "Not for this radio") { answer(liked: false) }
        }
    }

    private func strength(positive: Bool) -> Double {
        let amount = positive ? max(0, drag.width) : max(0, -drag.width)
        return Double(min(1, amount / Self.threshold))
    }

    private func stamp(_ systemImage: String, _ color: Color) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 60, height: 60)
            .background(color, in: .circle)
            .padding(18)
            .accessibilityHidden(true)
    }

    private func fly(liked: Bool) {
        withAnimation(.smooth(duration: 0.22)) { drag = CGSize(width: liked ? 700 : -700, height: drag.height + 60) } completion: {
            answer(liked: liked)
        }
    }

    private func answer(liked: Bool) {
        guard model.current != nil else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { drag = .zero }
        withAnimation(.snappy) { model.answer(liked: liked, app: app, library: library) }
    }
}
