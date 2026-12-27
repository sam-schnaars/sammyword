import Foundation

/// Space Facts: a daily 8-question space quiz. Every answer, right or wrong,
/// comes with a fact. Pure rules and data, no UI.
///
/// The bank is `Resources/spacefacts.json`, byte-identical to the web's
/// `src/spacefacts.json`; each entry lists its right answer first. Same day
/// numbers, seeds and shuffles as `src/spacefacts.js`, so everyone gets the
/// same questions in the same order.
struct SpaceQuestion {
    let q: String
    let fact: String
    let options: [String]
    let answer: Int
}

enum SpaceFacts {
    /// Questions a day (also `perDay` in the JSON).
    static let perDay = 8

    private struct Bank: Decodable {
        let perDay: Int
        let questions: [Raw]
    }

    private struct Raw: Decodable {
        let q: String
        let options: [String]
        let fact: String
    }

    private static let bank: [Raw] = {
        guard let url = Bundle.main.url(forResource: "spacefacts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bank = try? JSONDecoder().decode(Bank.self, from: data)
        else { return [] }
        return bank.questions
    }()

    /// Fisher–Yates over 0..<n, the same steps as `shuffle` in spacefacts.js.
    private static func shuffle(_ n: Int, _ rng: inout SeededRNG) -> [Int] {
        var order = Array(0..<n)
        var i = n - 1
        while i > 0 {
            let j = rng.int(i + 1)
            order.swapAt(i, j)
            i -= 1
        }
        return order
    }

    /// One fixed shuffle of the whole bank; each day takes the next 8.
    private static let order: [Int] = {
        var rng = SeededRNG(seed: hashStr("spacefacts-order"))
        return shuffle(bank.count, &rng)
    }()

    static func quiz(day: Int) -> [SpaceQuestion] {
        let n = bank.count
        guard n > 0 else { return [] }
        var rng = SeededRNG(seed: hashStr("spacefacts-\(day)"))
        let start = (((day - 1) * perDay) % n + n) % n
        return (0..<perDay).map { k in
            let item = bank[order[(start + k) % n]]
            let o = shuffle(item.options.count, &rng)
            return SpaceQuestion(q: item.q, fact: item.fact, options: o.map { item.options[$0] },
                                 answer: o.firstIndex(of: 0) ?? 0)
        }
    }

    /// Time until the next day's questions (local midnight): "5h 12m".
    static func untilNext(now: Date = Date()) -> String {
        let cal = Calendar.current
        let next = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now)!)
        let mins = max(1, Int((next.timeIntervalSince(now) / 60).rounded(.up)))
        return mins >= 60 ? "\(mins / 60)h \(mins % 60)m" : "\(mins)m"
    }

    // MARK: Today's result ("10110111": right/wrong per question)

    private static let key = "sw-space"

    static func savedMarks(day: Int) -> String? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[String(day)]
    }

    static func save(marks: String, day: Int) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        all[String(day)] = marks
        UserDefaults.standard.set(all, forKey: key)
    }
}
