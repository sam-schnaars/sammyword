import Foundation

/// Local, per-device persistence: the player's display name, shown on the
/// result bubbles they send, and which games they've finished each day.
enum DailyStore {
    private static let defaults = UserDefaults.standard
    private static let nameKey = "sw-name"
    private static let playedKey = "sw-played"   // ["2026-11-18|k": "465"]; Screenplay ("s") counts a day you wrote, Book Club ("b") a day you finished a part

    /// A random id for this device, sent to the caption board so it can allow
    /// one caption and one vote a day. Not tied to the player in any other way.
    static var clientId: String {
        if let id = defaults.string(forKey: "sw-cid") { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: "sw-cid")
        return id
    }

    /// Caption authors this player reported; their captions stay hidden here.
    static var mutedAuthors: Set<String> {
        get { Set(defaults.stringArray(forKey: "sw-muted") ?? []) }
        set { defaults.set(Array(newValue), forKey: "sw-muted") }
    }

    /// Leaderboard names this player reported; they stay hidden here.
    static var reportedNames: Set<String> {
        get { Set(defaults.stringArray(forKey: "sw-reported-names") ?? []) }
        set { defaults.set(Array(newValue), forKey: "sw-reported-names") }
    }

    static var playerName: String {
        get { defaults.string(forKey: nameKey) ?? "" }
        set {
            defaults.set(newValue, forKey: nameKey)
            NotificationCenter.default.post(name: .swNameChanged, object: nil)
        }
    }

    /// The leaderboard puzzle today's round of `game` was posted to.
    static func boardDay(_ game: Game, on date: Date = Date()) -> String? {
        let all = defaults.dictionary(forKey: "sw-lbday") as? [String: String] ?? [:]
        return all["\(Daily.stamp(date))|\(game.rawValue)"]
    }

    /// Today's score and tie-breaker for `game`'s board, as posted.
    static func boardScore(_ game: Game, on date: Date = Date()) -> (score: Int, bonus: Int)? {
        let all = defaults.dictionary(forKey: "sw-lbscore") as? [String: [Int]] ?? [:]
        guard let v = all["\(Daily.stamp(date))|\(game.rawValue)"], v.count == 2 else { return nil }
        return (v[0], v[1])
    }

    /// The score text of `game` finished on `date`, or nil if not played.
    static func played(_ game: Game, on date: Date = Date()) -> String? {
        let all = defaults.dictionary(forKey: playedKey) as? [String: String] ?? [:]
        return all["\(Daily.stamp(date))|\(game.rawValue)"]
    }

    /// Remember today's result (keeps about a year, for streaks) and post it to the
    /// game's daily leaderboard. Only the first round of a day reaches the
    /// board; `bonus` breaks ties (Flag Match: seconds left).
    static func record(_ result: ScorePayload, bonus: Int = 0, on date: Date = Date()) {
        let key = "\(Daily.stamp(date))|\(result.game.rawValue)"
        let cutoff = Daily.stamp(Daily.calendar.date(byAdding: .day, value: -400, to: date) ?? date)
        var all = defaults.dictionary(forKey: playedKey) as? [String: String] ?? [:]
        let first = all[key] == nil
        all[key] = result.scoreText
        defaults.set(all.filter { $0.key >= cutoff }, forKey: playedKey)

        guard first, let day = LeaderboardAPI.day(for: result), let score = result.score else { return }
        var days = defaults.dictionary(forKey: "sw-lbday") as? [String: String] ?? [:]
        days[key] = day
        defaults.set(days.filter { $0.key >= cutoff }, forKey: "sw-lbday")
        var scores = defaults.dictionary(forKey: "sw-lbscore") as? [String: [Int]] ?? [:]
        scores[key] = [score, bonus]
        defaults.set(scores.filter { $0.key >= cutoff }, forKey: "sw-lbscore")
        Task { try? await LeaderboardAPI.post(game: result.game, day: day, score: score, bonus: bonus) }
    }

    /// Days in a row `game` was finished, up to today. Today not being played
    /// yet doesn't break the run.
    static func streak(_ game: Game, today: Date = Date()) -> Int {
        Daily.run(today) { played(game, on: $0) != nil }
    }

    /// Days in a row at least one daily game was finished.
    static func anyStreak(today: Date = Date()) -> Int {
        Daily.run(today) { date in Game.allCases.contains { played($0, on: date) != nil } }
    }
}

/// Game of the day: Sammy Word features one of its games each day, in turn.
enum Daily {
    static var calendar: Calendar { Calendar.current }

    /// Day 1 = 18 Nov 2026, the day the game of the day started.
    static func number(_ date: Date = Date()) -> Int {
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 18)) ?? date
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return days + 1
    }

    /// The games that take turns being featured. App Store builds feature only
    /// our own games (the web ones are listed below them); TestFlight builds
    /// rotate through the web games too.
    #if HOSTED_EMBED
    static let rotation: [Game] = [.wordHunt, .krillion, .flagMatch, .magnitudle, .hundredOfUs, .eraly]
    #else
    static let rotation: [Game] = [.wordHunt, .flagMatch]
    #endif

    static func game(for date: Date = Date()) -> Game {
        let all = rotation
        let i = ((number(date) - 1) % all.count + all.count) % all.count
        return all[i]
    }

    /// "TUE NOV 18".
    static func label(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.dateFormat = "EEE MMM d"
        return f.string(from: date).uppercased()
    }

    /// Days in a row `done` holds, counting back from today (or yesterday,
    /// when today isn't done yet).
    static func run(_ today: Date = Date(), _ done: (Date) -> Bool) -> Int {
        var day = today
        if !done(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var n = 0
        while n < 400, done(day) {
            n += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return n
    }

    /// "2026-11-18" in the local calendar (sorts as text).
    static func stamp(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
