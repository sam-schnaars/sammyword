import CryptoKit
import Foundation

/// Synillion: samarei.com's daily synonym game, played in Sammy Word. Ported
/// from src/Pages/Synillion.tsx in sam-schnaars/samarei and mirrored by the
/// web app's src/synillion.js. Three words at a time: name a synonym for each,
/// and the rarer it is, the more it scores (out of 100). The first set is the day's, the
/// same for everyone; four more sets go deeper.
///
/// Listed answers arrive as short hashes with their depth, so most guesses
/// are checked right here, instantly. A guess that isn't on the list goes to
/// samarei's judge (60 a day per player).
enum Synillion {
    static let api = URL(string: "https://www.samarei.com/api/synillion")!
    static let site = URL(string: "https://www.samarei.com/synillion")!
    static let tries = 3

    struct Answer: Decodable { let h: String; let d: Int; let g: Int? }
    struct Word: Decodable { let word: String; let clue: String; let total: Int; let answers: [Answer] }
    struct Puzzle: Decodable { let day: String; let note: String; let rounds: [[Word]] }
    struct RevealAnswer: Decodable { let text: String; let depth: Int; let gem: Bool }
    struct RevealWord: Decodable { let word: String; let synillion: String; let answers: [RevealAnswer] }
    private struct Reveal: Decodable { let words: [RevealWord] }
    private struct Verdict: Decodable { let ok: Bool?; let depth: Int?; let error: String? }
    private struct Problem: Decodable { let error: String? }

    /// One word's outcome. `guess` nil = no answer (skipped or out of tries).
    /// Same JSON as samarei.com's localStorage.
    struct Result: Codable, Equatable {
        var guess: String?
        var depth: Int
        var gem: Bool
        var misses: [String]
    }

    /// Results by set: "0" -> [r, r, r] (nil while unanswered).
    typealias Saved = [String: [Result?]]

    // MARK: Text

    /// Same as samarei's `normalize`: no accents, lowercase, letters, spaces
    /// and hyphens only, runs of spaces/hyphens become one space.
    static func normalize(_ s: String) -> String {
        let stripped = s.decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { !(0x300...0x36F).contains($0.value) }
        var out = ""
        var gap = false
        for ch in String(String.UnicodeScalarView(stripped)).lowercased() {
            if ch >= "a" && ch <= "z" {
                if gap && !out.isEmpty { out.append(" ") }
                gap = false
                out.append(ch)
            } else if ch == "-" || ch.isWhitespace {
                gap = true
            }
        }
        return out
    }

    /// The guess plus its other likely forms, so "strolling" still matches "stroll".
    static func variants(_ g: String) -> [String] {
        var out = [g]
        func add(_ s: String) { if !out.contains(s) { out.append(s) } }
        if g.contains(" ") || g.count < 4 { return out }
        var stems = [g]
        func stem(_ s: String) { if !stems.contains(s) { stems.append(s) } }
        for suf in ["ing", "ed", "d", "es", "s", "ly", "ily", "er", "est", "ness"]
        where g.hasSuffix(suf) && g.count - suf.count >= 3 {
            let base = String(g.dropLast(suf.count))
            stem(base)
            stem(base + "e")
            if suf == "ily" { stem(base + "y") }
            let chars = Array(base)
            if chars.count >= 2, chars[chars.count - 1] == chars[chars.count - 2] { stem(String(base.dropLast())) }
        }
        for st in stems {
            add(st)
            for suf in ["ed", "d", "s", "ing", "ly"] { add(st + suf) }
            if st.hasSuffix("e") { add(String(st.dropLast()) + "ing") }
            if st.hasSuffix("ure") { add(String(st.dropLast(3)) + "ed") }
        }
        return out
    }

    /// First 16 hex digits of sha256("day|round|slot|normalized").
    static func hash(day: String, round: Int, slot: Int, _ text: String) -> String {
        let digest = SHA256.hash(data: Data("\(day)|\(round)|\(slot)|\(normalize(text))".utf8))
        return String(digest.map { String(format: "%02x", $0) }.joined().prefix(16))
    }

    static func mark(_ r: Result?) -> String {
        guard let r else { return "·" }
        guard r.guess != nil else { return "⬜" }
        if r.gem { return "💎" }
        if r.depth >= 3000 { return "⬛" }
        if r.depth >= 800 { return "🟪" }
        if r.depth >= 200 { return "🟦" }
        return "🟩"
    }

    /// Scoring out of 100 (Sam, 2026-12-26), same as `TIERS` in src/synillion.js:
    /// the Synillion gem 100, ultra rare (3000 m+) 85, rare (800 m+) 60,
    /// common (200 m+) 30, easy 10, no answer 0. A set scores the average.
    static func tier(gem: Bool, depth: Int) -> (points: Int, label: String) {
        if gem { return (100, "Synillion") }
        if depth >= 3000 { return (85, "ultra rare") }
        if depth >= 800 { return (60, "rare") }
        if depth >= 200 { return (30, "common") }
        return (10, "easy")
    }

    static func points(_ r: Result?) -> Int {
        guard let r, r.guess != nil else { return 0 }
        return tier(gem: r.gem, depth: r.depth).points
    }

    /// Out of 100; unanswered words count 0. Rounds like JS Math.round.
    static func setScore(_ set: [Result?]?) -> Int {
        let sum = (set ?? []).reduce(0) { $0 + points($1) }
        return Int((Double(sum) / 3).rounded(.toNearestOrAwayFromZero))
    }

    static func total(_ saved: Saved) -> Int {
        saved.values.reduce(0) { $0 + $1.reduce(0) { $0 + ($1?.depth ?? 0) } }
    }

    static func isDone(_ set: [Result?]?) -> Bool {
        guard let set, set.count == 3 else { return false }
        return set.allSatisfy { $0 != nil }
    }

    /// One line of marks per set played, in order.
    static func markLines(_ saved: Saved) -> [String] {
        saved.keys.compactMap(Int.init).sorted().map { (saved[String($0)] ?? []).map(mark).joined() }
    }

    static func shareText(day: String, _ saved: Saved) -> String {
        "Synillion \(day): \(setScore(saved["0"]))/100\n\(markLines(saved).joined(separator: "\n"))\nsamarei.com/synillion"
    }

    // MARK: Progress (same key as samarei.com)

    static func load(day: String) -> Saved {
        guard let data = UserDefaults.standard.data(forKey: "synillion2:\(day)"),
              let s = try? JSONDecoder().decode(Saved.self, from: data) else { return [:] }
        return s
    }

    static func save(_ saved: Saved, day: String) {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "synillion2:\(day)") }
    }

    // MARK: Network

    enum Failure: Error { case message(String) }

    static func puzzle() async throws -> Puzzle {
        let (data, res) = try await URLSession.shared.data(from: api)
        if (res as? HTTPURLResponse)?.statusCode != 200 {
            throw Failure.message((try? JSONDecoder().decode(Problem.self, from: data))?.error ?? "the puzzle didn't load")
        }
        return try JSONDecoder().decode(Puzzle.self, from: data)
    }

    static func reveal(round: Int) async throws -> [RevealWord] {
        var c = URLComponents(url: api, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "reveal", value: String(round))]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try JSONDecoder().decode(Reveal.self, from: data).words
    }

    enum Judgement { case yes(depth: Int), no, outOfJudging }

    /// Asks samarei's judge about a guess that isn't on the list.
    static func judge(round: Int, slot: Int, guess: String) async -> Judgement {
        var req = URLRequest(url: api)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["round": round, "slot": slot, "guess": guess])
        guard let (data, res) = try? await URLSession.shared.data(for: req) else { return .no }
        if (res as? HTTPURLResponse)?.statusCode == 429 { return .outOfJudging }
        let v = try? JSONDecoder().decode(Verdict.self, from: data)
        return v?.ok == true ? .yes(depth: v?.depth ?? 0) : .no
    }
}

/// Today's dive: the puzzle, progress, and what's been revealed. Used from
/// the main thread only (the view, and `@MainActor` methods).
final class SynillionGame: ObservableObject {
    @Published var puzzle: Synillion.Puzzle?
    @Published var problem: String?
    @Published var saved: Synillion.Saved = [:]
    @Published var round = 0
    @Published var reveals: [Int: [Synillion.RevealWord]] = [:]

    var results: [Synillion.Result?] { saved[String(round)] ?? [nil, nil, nil] }
    var setDone: Bool { Synillion.isDone(saved[String(round)]) }
    /// Today's score out of 100: the first set.
    var today: Int { Synillion.setScore(saved["0"]) }
    var setPoints: Int { Synillion.setScore(results) }
    /// Today's three are done: it counts for the streak.
    var todayDone: Bool { Synillion.isDone(saved["0"]) }

    @MainActor
    func load() async {
        do {
            let p = try await Synillion.puzzle()
            let s = Synillion.load(day: p.day)
            puzzle = p
            saved = s
            problem = nil
            round = p.rounds.indices.first { !Synillion.isDone(s[String($0)]) } ?? max(0, p.rounds.count - 1)
            await revealIfDone()
        } catch Synillion.Failure.message(let m) {
            problem = m
        } catch {
            problem = "Couldn't reach samarei.com. Check your connection."
        }
    }

    @MainActor
    func finish(slot: Int, _ r: Synillion.Result) {
        guard let p = puzzle else { return }
        var set = saved[String(round)] ?? [nil, nil, nil]
        set[slot] = r
        saved[String(round)] = set
        Synillion.save(saved, day: p.day)
        if todayDone { DailyStore.record(payload) }
        Task { await revealIfDone() }
    }

    @MainActor
    func revealIfDone() async {
        guard setDone, reveals[round] == nil else { return }
        let r = round
        if let words = try? await Synillion.reveal(round: r) { reveals[r] = words }
    }

    @MainActor
    func dive() {
        guard let p = puzzle, round + 1 < p.rounds.count else { return }
        round += 1
    }

    var payload: ScorePayload {
        ScorePayload(game: .synillion, score: today, day: Daily.number(), marks: Synillion.markLines(saved))
    }
}
