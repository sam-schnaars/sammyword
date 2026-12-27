import SwiftUI

/// SwiftUI entry point. Switches on the extension's presentation style. Talks
/// only to `GameSession` — no Messages/UIKit here.
struct RootView: View {
    @ObservedObject var session: GameSession
    /// Pixel or Sleek (Sleek.swift); everything redraws when it changes.
    @AppStorage(Look.key) private var look = "pixel"

    var body: some View {
        ZStack {
            Theme.background
            switch session.presentation {
            case .compact:
                CompactView(session: session)
            case .expanded:
                ExpandedView(session: session)
            }
            BurstOverlay().ignoresSafeArea()
        }
        .id(look)
    }
}

/// The small bar shown above the keyboard. On a fresh open it leads with the
/// game of the day; if opened from a friend's bubble, it's a single "tap to play".
struct CompactView: View {
    @ObservedObject var session: GameSession

    var body: some View {
        if let p = session.incoming {
            Button { session.requestExpand() } label: {
                VStack(spacing: 10) {
                    PixelSprite(art: p.game.sprite, scale: 4)
                    PixelText("SAMMY WORD", scale: 3, color: Pixel.gold, shadow: Pixel.goldDark)
                    Text(Self.tapLine(p))
                        .font(Pixel.mono(14, .semibold))
                        .foregroundColor(Pixel.cream)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            let today = Daily.game()
            let streak = DailyStore.anyStreak()
            VStack(spacing: 8) {
                HStack {
                    PixelText("SAMMY WORD", scale: 2, color: Pixel.gold, shadow: Pixel.goldDark)
                    Spacer()
                    if let fs = session.friendStreak, fs.count > 0 {
                        FriendStreakBadge(streak: fs, name: session.friendName, scale: 1.5)
                    } else if streak > 0 {
                        PixelSprite(art: PixelSprites.flame, scale: 2)
                        PixelText("\(streak)", scale: 2, color: Color(hex: 0xFFB13B))
                    }
                }
                // Ten games make three rows: scroll if the bar is too short for them.
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(Game.own + Game.web, id: \.self) { game in
                            CompactTile(game: game, featured: game == today) { session.launch(game) }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension CompactView {
    /// "Alex wrote 3 lines of the screenplay — tap to write the next bit".
    static func tapLine(_ p: ScorePayload) -> String {
        let who = p.senderName ?? "A friend"
        if p.game == .captionMeme, p.captionText != nil {
            return "\(who) captioned today's painting — tap to see it and write yours"
        }
        if p.game == .books {
            return p.score == nil
                ? "\(who) wants to read a book with you — tap to pick one"
                : "\(who) \(p.brag) of \(p.title ?? "the book") — tap to read along"
        }
        if p.game == .screenplay {
            return p.score == nil
                ? "\(who) wants to write a screenplay with you — tap to start"
                : "\(who) \(p.brag) of the screenplay — tap to write the next bit"
        }
        return p.score == nil
            ? "\(who) wants to play \(p.game.title) — tap to play"
            : "\(who) \(p.brag) on \(p.game.title) — tap to beat it"
    }
}

/// One game in the compact picker: its sprite and name, gold when it's the
/// game of the day, with a tick once it's done today.
struct CompactTile: View {
    let game: Game
    let featured: Bool
    let action: () -> Void

    var body: some View {
        let done = DailyStore.played(game) != nil
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    PixelSprite(art: game.sprite, scale: 3)
                        .frame(maxWidth: .infinity)
                    if done { PixelText("✓", scale: 1.5, color: Pixel.green, shadow: nil) }
                }
                Text(game.title)
                    .font(Pixel.mono(11, .bold))
                    .foregroundColor(Pixel.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                PixelText(featured ? "TODAY" : " ", scale: 1.2, color: Pixel.gold, shadow: nil)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PixelButtonStyle(palette: featured ? Pixel.featured : Pixel.row, step: 2))
    }
}

/// The expanded sheet: the home screen, or one game's site.
struct ExpandedView: View {
    @ObservedObject var session: GameSession

    enum Screen: Equatable { case menu, play(Game) }
    @State private var screen: Screen = .menu
    @State private var kicked = false

    var body: some View {
        Group {
            switch screen {
            case .menu:
                GameMenu(friend: session.friendStreak, friendName: session.friendName) { screen = .play($0) }
            case let .play(game):
                GameScreen(game: game,
                           incoming: session.incoming.flatMap { $0.game == game ? $0 : nil },
                           session: session,
                           onHome: { screen = .menu })
                    .id(game)
            }
        }
        .onAppear(perform: begin)
        // A bubble tapped while the app is already open must still jump to its
        // game; without this the open screen stayed put and the tap looked dead.
        .onChange(of: session.incoming) { _ in routeIncoming() }
    }

    private func begin() {
        guard !kicked else { return }
        kicked = true
        if !routeIncoming(), let game = session.launchMode {
            screen = .play(game)
        }
        session.launchMode = nil
    }

    /// A tapped bubble jumps straight into its game. Returns whether it did.
    @discardableResult
    private func routeIncoming() -> Bool {
        guard let p = session.incoming else { return false }
        screen = .play(p.game)
        return true
    }
}

/// One game's screen. Web games open on their creators' sites in App Store
/// builds; TestFlight builds (HOSTED_EMBED) play them inside Messages.
struct GameScreen: View {
    let game: Game
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    var body: some View {
        switch game {
        case .wordHunt: WordHuntView(incoming: incoming, session: session, onHome: onHome)
        case .flagMatch: FlagMatchView(incoming: incoming, session: session, onHome: onHome)
        case .captionMeme: CaptionView(incoming: incoming, session: session, onHome: onHome)
        case .spaceFacts: SpaceFactsView(incoming: incoming, session: session, onHome: onHome)
        case .screenplay: ScreenplayView(incoming: incoming, session: session, onHome: onHome)
        case .books: BooksView(incoming: incoming, session: session, onHome: onHome)
        case .synillion: SynillionView(incoming: incoming, session: session, onHome: onHome)
        case .randomCafe: RandomCafeView(incoming: incoming, session: session, onHome: onHome)
        default:
            #if HOSTED_EMBED
            // TestFlight: the sites play inside Messages.
            WebGameView(game: game, incoming: incoming, session: session, onHome: onHome)
            #else
            if game.playsInApp {
                InAppGameView(game: game, incoming: incoming, session: session, onHome: onHome)
            } else {
                ExternalGameView(game: game, incoming: incoming, session: session, onHome: onHome)
            }
            #endif
        }
    }
}

/// Home screen: today's featured game up top, the rest below.
struct GameMenu: View {
    var friend: FriendStreak? = nil
    var friendName: String? = nil
    let onPick: (Game) -> Void
    var today = Date()

    var body: some View {
        ScrollView { content }
    }

    var content: some View {
        let featured = Daily.game(for: today)
        let streak = DailyStore.anyStreak(today: today)
        return VStack(spacing: 20) {
            VStack(spacing: 10) {
                PixelText("SAMMY WORD", scale: 4, color: Pixel.gold, shadow: Pixel.goldDark)
                PixelText("DAY \(Daily.number(today)) · \(Daily.label(today))",
                          scale: 2, color: Pixel.muted, shadow: nil)
            }
            .padding(.top, 2)

            if let friend, friend.configured { FriendStreakCard(streak: friend, name: friendName) }

            hero(featured)

            if streak > 0 {
                HStack(spacing: 8) {
                    PixelSprite(art: PixelSprites.flame, scale: 3)
                    PixelText("\(streak) DAY STREAK", scale: 2, color: Color(hex: 0xFFB13B))
                }
                Text("Days in a row you finished at least one game.")
                    .font(Pixel.mono(11)).foregroundColor(Pixel.muted)
            }

            section("OUR GAMES", nil, Game.own.filter { $0 != featured })
            section("MORE DAILY GAMES", Self.webNote, Game.web.filter { $0 != featured })
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 60)
    }

    private func hero(_ game: Game) -> some View {
        let score = DailyStore.played(game, on: today)
        return VStack(spacing: 14) {
            HStack(spacing: 8) {
                PixelText("★", scale: 2, color: Pixel.gold)
                PixelText("GAME OF THE DAY", scale: 2, color: Pixel.gold)
                PixelText("★", scale: 2, color: Pixel.gold)
            }
            ZStack {
                PixelDisc(cells: 16, scale: 6, color: Color(hex: game.glow).opacity(0.28))
                PixelDisc(cells: 13, scale: 6, color: Color(hex: game.glow).opacity(0.22))
                PixelSprite(art: game.sprite, scale: 6)
            }
            PixelText(game.title, scale: game.title.count > 12 ? 3 : 4)
            Text(game.blurb)
                .font(Pixel.mono(13))
                .foregroundColor(Pixel.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let score {
                PixelText("✓ TODAY: \(score)", scale: 2, color: Pixel.green)
            }
            Button { onPick(game) } label: {
                PixelText(score == nil ? "▶ PLAY" : "▶ PLAY AGAIN", scale: 3)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(PixelButtonStyle(step: 4))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .pixelBox(Pixel.featured, step: 4)
    }

    #if HOSTED_EMBED
    static let webNote = "Made by their own creators."
    #else
    static let webNote = "Made by their own creators. Magnitudle and 100 of Us play in the Sammy Word app; the others open on their websites."
    #endif

    private func section(_ title: String, _ note: String?, _ games: [Game]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelText(title, scale: 2, color: Pixel.muted, shadow: nil)
                .padding(.leading, 2)
            if let note {
                Text(note).font(Pixel.mono(11)).foregroundColor(Pixel.muted.opacity(0.8)).padding(.leading, 2)
            }
            ForEach(games, id: \.self) { row($0) }
        }
    }

    private func row(_ game: Game) -> some View {
        let score = DailyStore.played(game, on: today)
        return Button { onPick(game) } label: {
            HStack(spacing: 14) {
                PixelSprite(art: game.sprite, scale: 3)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        PixelText(game.title, scale: 2)
                        if game.isFresh && score == nil { NewTodayTag() }
                    }
                    Text(game.isDaily ? (score.map { "Done today · \($0)" } ?? game.blurb) : game.blurb)
                        .font(Pixel.mono(11))
                        .foregroundColor(score == nil ? Pixel.muted : Pixel.green)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                let run = DailyStore.streak(game, today: today)
                if run > 1 {
                    HStack(spacing: 3) {
                        PixelSprite(art: PixelSprites.flame, scale: 1.5)
                        PixelText("\(run)", scale: 1.5, color: Color(hex: 0xFFB13B), shadow: nil)
                    }
                }
                PixelText(score == nil ? "▶" : "✓", scale: 2, color: score == nil ? Pixel.gold : Pixel.green)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PixelButtonStyle(palette: Pixel.row))
    }
}

/// "🔥3 W/ ALEX" — the streak shared with the friend in this chat.
struct FriendStreakBadge: View {
    let streak: FriendStreak
    let name: String?
    var scale: CGFloat = 2

    var body: some View {
        HStack(spacing: 4) {
            PixelSprite(art: PixelSprites.flame, scale: scale + 0.5)
            PixelText("\(streak.count)", scale: scale + 0.5, color: Color(hex: 0xFFB13B))
            PixelText(name.map { "W/ \($0.uppercased().prefix(10))" } ?? "TOGETHER", scale: scale,
                      color: Pixel.cream, shadow: nil)
        }
    }
}

/// Home-screen card for this chat's friend streak: the count, and whether
/// today is done (you both played) or what's still needed.
struct FriendStreakCard: View {
    let streak: FriendStreak
    let name: String?

    var body: some View {
        let who = name ?? "your friend"
        let note: String
        if streak.countedToday {
            note = "You both played today. See you tomorrow!"
        } else if streak.you == true {
            note = "You played today. Waiting on \(who) to keep it going."
        } else if (streak.today ?? 0) > 0 {
            note = "\(who.prefix(1).uppercased() + who.dropFirst()) played today. Your turn to keep it going!"
        } else if streak.count > 0 {
            note = "Both play a game today to keep it going."
        } else {
            note = "Play a daily game here on the same day as \(who) to start a streak."
        }
        return HStack(spacing: 12) {
            PixelSprite(art: PixelSprites.flame, scale: 4)
            VStack(alignment: .leading, spacing: 5) {
                PixelText(streak.count > 0 ? "\(streak.count) DAY STREAK" : "NO STREAK YET", scale: 2.5,
                          color: Color(hex: 0xFFB13B))
                PixelText(name.map { "WITH \($0.uppercased().prefix(14))" } ?? "IN THIS CHAT", scale: 1.5,
                          color: Pixel.cream, shadow: nil)
                Text(note)
                    .font(Pixel.mono(11))
                    .foregroundColor(Pixel.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .pixelBox(Pixel.row, step: 3)
    }
}

/// "NEW TODAY" on games whose content changes every day (Space Facts).
/// Mirrors `.td-new` in src/today.css.
struct NewTodayTag: View {
    var body: some View {
        Text("NEW TODAY")
            .font(.system(size: 9, weight: .semibold))
            .kerning(1.1)
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Clean.gradient))
            .accessibilityLabel("New questions today")
    }
}
