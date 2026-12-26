import SwiftUI

/// One row on a day's leaderboard.
struct LeaderboardEntry: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let score: Int
    let bonus: Int
    let rank: Int
    let you: Bool
}

/// A game's board for one puzzle, as this device sees it.
struct LeaderboardBoard: Decodable, Equatable {
    let configured: Bool
    var lowerWins: Bool?
    var count: Int?
    var entries: [LeaderboardEntry]?
    var rank: Int?
    var yourScore: Int?
}

/// Client for the daily leaderboards (`api/leaderboard.js` on the sammyword
/// Vercel project). Everyone plays the same puzzle each day and only the first
/// round counts. Mirrors `src/leaderboard.js`.
enum LeaderboardAPI {
    static let endpoint = URL(string: "https://sammyword.vercel.app/api/leaderboard")!

    /// Which games have a board: everything with a score to beat (not Caption
    /// the Art, Screenplay or Book Club, which are written or read, not scored).
    static func hasBoard(_ game: Game) -> Bool { game != .captionMeme && game != .screenplay && game != .books && game != .synillion && game != .randomCafe }

    /// UTC `YYYY-MM-DD`, the key of the date-seeded boards (Word Hunt, Flag Match).
    static func utcKey(_ date: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? cal.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 1, c.day ?? 1)
    }

    /// The puzzle a daily result belongs to, or nil for practice rounds and
    /// results without a puzzle number.
    static func day(for result: ScorePayload) -> String? {
        guard hasBoard(result.game), result.score != nil, let day = result.day else { return nil }
        switch result.game {
        case .wordHunt, .flagMatch: return utcKey()
        default: return String(day)
        }
    }

    static func board(game: Game, day: String) async throws -> LeaderboardBoard {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "game", value: game.rawValue),
                        URLQueryItem(name: "day", value: day),
                        URLQueryItem(name: "clientId", value: DailyStore.clientId)]
        return try await send(URLRequest(url: c.url!))
    }

    @discardableResult
    static func post(game: Game, day: String, score: Int, bonus: Int = 0) async throws -> LeaderboardBoard {
        let name = DailyStore.playerName.trimmingCharacters(in: .whitespaces)
        return try await write(["game": game.rawValue, "day": day, "score": score, "bonus": bonus, "name": name])
    }

    static func report(game: Game, day: String, id: String) async throws -> LeaderboardBoard {
        try await write(["action": "report", "game": game.rawValue, "day": day, "id": id])
    }

    private static func write(_ fields: [String: Any]) async throws -> LeaderboardBoard {
        var body = fields
        body["clientId"] = DailyStore.clientId
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(req)
    }

    private static func send(_ request: URLRequest) async throws -> LeaderboardBoard {
        var req = request
        req.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(LeaderboardBoard.self, from: data)
    }
}

extension Notification.Name {
    /// The player changed their name (the leaderboard re-posts it).
    static let swNameChanged = Notification.Name("sw-name-changed")
}

/// "Who else played today": the day's top scores, your rank and how many
/// played. Shown when a daily round is over, on every game with a score.
struct LeaderboardPanel: View {
    let game: Game
    let day: String
    /// Your score and tie-breaker, posted (again) so a name change shows up.
    var score: Int?
    var bonus: Int = 0

    @State private var board: LeaderboardBoard?
    @State private var failed = false
    @State private var reported: Set<String> = DailyStore.reportedNames
    @State private var renameTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PixelText("TODAY'S TOP", scale: 2, color: Pixel.gold)
                Spacer()
                if let n = board?.count, n > 0 {
                    PixelText("\(n) PLAYED", scale: 1.5, color: Pixel.muted, shadow: nil)
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(Pixel.row, step: 3)
        .task { await load(post: true) }
        .onReceive(NotificationCenter.default.publisher(for: .swNameChanged)) { _ in
            renameTask?.cancel()
            renameTask = Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                if !Task.isCancelled { await load(post: true) }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let board, board.configured {
            let rows = (board.entries ?? []).filter { !reported.contains($0.id) }
            if rows.isEmpty {
                Text("No scores yet today. You're first!")
                    .font(Pixel.mono(12)).foregroundColor(Pixel.muted)
            } else {
                VStack(spacing: 4) {
                    ForEach(rows.prefix(10)) { row($0) }
                }
            }
            if let rank = board.rank, let n = board.count {
                PixelText(rank == 1 ? "YOU'RE #1 TODAY!" : "YOU'RE #\(rank) OF \(n)", scale: 2,
                          color: rank == 1 ? Pixel.green : Pixel.cream)
            }
            Text("Your first round of the day counts. Hold a name to report it.")
                .font(Pixel.mono(10)).foregroundColor(Pixel.muted.opacity(0.8))
        } else if board != nil {
            EmptyView()
        } else if failed {
            Text("Couldn't load the leaderboard.")
                .font(Pixel.mono(12)).foregroundColor(Pixel.muted)
        } else {
            ProgressView().tint(Pixel.cream).frame(maxWidth: .infinity)
        }
    }

    private func row(_ e: LeaderboardEntry) -> some View {
        HStack(spacing: 10) {
            Text("\(e.rank)")
                .font(Pixel.mono(13, .bold))
                .foregroundColor(e.rank <= 3 ? Pixel.gold : Pixel.muted)
                .frame(width: 26, alignment: .trailing)
            Text(e.you ? "\(e.name) (you)" : e.name)
                .font(Pixel.mono(13, e.you ? .bold : .regular))
                .foregroundColor(Pixel.cream)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(Self.scoreText(game, e.score, e.bonus))
                .font(Pixel.mono(13, .bold))
                .foregroundColor(e.you ? Pixel.green : Pixel.cream)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(e.you ? Color(hex: 0x2E2A66) : Color.clear)
        .contextMenu {
            if !e.you {
                Button(role: .destructive) { report(e) } label: { Label("Report name", systemImage: "flag") }
            }
        }
    }

    /// "1400", "5/5 · 23s", "92/100", "off by 8".
    static func scoreText(_ game: Game, _ score: Int, _ bonus: Int) -> String {
        let base = ScorePayload(game: game, score: score).scoreText
        return game == .flagMatch && bonus > 0 ? "\(base) · \(bonus)s" : base
    }

    private func load(post: Bool) async {
        do {
            if post, let score {
                board = try await LeaderboardAPI.post(game: game, day: day, score: score, bonus: bonus)
            } else {
                board = try await LeaderboardAPI.board(game: game, day: day)
            }
            failed = false
        } catch {
            if board == nil { failed = true }
        }
    }

    private func report(_ e: LeaderboardEntry) {
        reported.insert(e.id)
        DailyStore.reportedNames = reported
        Task { _ = try? await LeaderboardAPI.report(game: game, day: day, id: e.id) }
    }
}

/// "🔥 3 DAYS IN A ROW" for one game, shown when a daily round is over.
struct StreakLine: View {
    let game: Game

    var body: some View {
        let n = DailyStore.streak(game)
        if n > 0 {
            HStack(spacing: 8) {
                PixelSprite(art: PixelSprites.flame, scale: 2)
                PixelText(n == 1 ? "DAY 1 OF A NEW STREAK" : "\(n) DAYS IN A ROW", scale: 2,
                          color: Color(hex: 0xFFB13B))
            }
        }
    }
}

/// The end-of-round extras for a daily game: your streak and today's board.
/// Shows nothing until today's round has been recorded.
struct TodayBoard: View {
    let game: Game

    var body: some View {
        VStack(spacing: 12) {
            StreakLine(game: game)
            if let day = DailyStore.boardDay(game) {
                let mine = DailyStore.boardScore(game)
                LeaderboardPanel(game: game, day: day, score: mine?.score, bonus: mine?.bonus ?? 0)
            }
        }
    }
}

/// A trophy button for the full-screen web game screens: opens today's board
/// once the round is recorded.
struct BoardButton: View {
    let game: Game
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Text("🏆").font(.system(size: 15)).padding(.horizontal, 4).padding(.vertical, 2)
        }
        .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2))
        .sheet(isPresented: $showing) {
            ScrollView {
                VStack(spacing: 14) {
                    PixelText(game.title, scale: 3)
                    TodayBoard(game: game)
                }
                .padding(18)
            }
            .background(Color(hex: 0x0B0A1F).ignoresSafeArea())
            .presentationDetents([.medium, .large])
        }
    }
}
