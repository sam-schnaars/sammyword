import Foundation

/// Every game in Sammy Word. Seven are ours (Word Hunt, Flag Match, Caption the
/// Meme, Space Facts, Book Club, Screenplay, Synillion from samarei.com);
/// two are daily games that live on their creators' websites, played with
/// their permission (Magnitudle, 100 of Us).
enum Game: String, Equatable, CaseIterable {
    case wordHunt = "w"      // trace words on today's letter grid, 30 s
    case flagMatch = "f"     // today's 12 flags, 60 s
    case captionMeme = "c"   // caption today's painting; friends answer with theirs
    case spaceFacts = "r"    // Space Facts: today's 8 space questions, a fact with each answer
    case screenplay = "s"    // write the chat's shared screenplay, a few lines a day
    case books = "b"         // Book Club: read a great free book, one short part a day
    case synillion = "y"     // samarei.com/synillion: name rare synonyms, sink deeper
    case randomCafe = "a"    // Random Cafe: chance picks a cafe nearby; you pick when and where to meet
    case magnitudle = "m"    // magnitudle.com/daily: one estimate a day, scored /100
    case hundredOfUs = "h"   // logicers.com/100-of-us: "of 100 people, how many…?"

    /// Our own games, in menu order.
    static let own: [Game] = [.wordHunt, .flagMatch, .captionMeme, .spaceFacts, .books, .screenplay, .synillion, .randomCafe]
    /// The daily games that live on other people's websites.
    static let web: [Game] = [.magnitudle, .hundredOfUs]

    /// Played on its creator's site rather than inside Sammy Word.
    var isWeb: Bool { Game.web.contains(self) }

    /// Has one puzzle a day.
    var isDaily: Bool { self != .randomCafe }
    /// Content that changes every day, flagged "new today" on the home screen.
    var isFresh: Bool { self == .spaceFacts }

    var title: String {
        switch self {
        case .wordHunt: return "Word Hunt"
        case .flagMatch: return "Flag Match"
        case .captionMeme: return "Caption the Art"
        case .spaceFacts: return "Space Facts"
        case .screenplay: return "Screenplay"
        case .books: return "Book Club"
        case .synillion: return "Synillion"
        case .randomCafe: return "Random Cafe"
        case .magnitudle: return "Magnitudle"
        case .hundredOfUs: return "100 of Us"
        }
    }

    var emoji: String {
        switch self {
        case .wordHunt: return "🔤"
        case .flagMatch: return "🚩"
        case .captionMeme: return "🖼️"
        case .spaceFacts: return "🪐"
        case .screenplay: return "🎬"
        case .books: return "📚"
        case .synillion: return "💠"
        case .randomCafe: return "☕"
        case .magnitudle: return "🧮"
        case .hundredOfUs: return "🌍"
        }
    }

    /// One line for the game menu.
    var blurb: String {
        switch self {
        case .wordHunt: return "Today's letter grid: drag to spell as many words as you can in 30 seconds"
        case .flagMatch: return "Today's 12 flags: name each country before the minute runs out"
        case .captionMeme: return "Today's weird old portrait, the same for everyone: write the funniest caption"
        case .spaceFacts: return "8 new space questions every day, each with a fact worth knowing"
        case .screenplay: return "Write this chat's screenplay together, a few lines a day. Keep the streak going"
        case .books: return "Great free books, 7 minutes a day. Commit with this chat and keep the streak"
        case .synillion: return "Name a synonym for each word. The rarer it is, the more it scores"
        case .randomCafe: return "Let chance pick a cafe near you, then pick a time and where to meet"
        case .magnitudle: return "One mind-bending number a day. Guess it, scored out of 100"
        case .hundredOfUs: return "Of 100 people in the world, how many…? Get closest"
        }
    }

    var invite: String {
        switch self {
        case .wordHunt: return "Hunt today's words with me"
        case .flagMatch: return "Name today's flags with me"
        case .captionMeme: return "Caption today's painting with me"
        case .spaceFacts: return "Take today's space quiz with me"
        case .screenplay: return "Write a screenplay with me, a few lines a day"
        case .books: return "Read a great book with me, one short part a day"
        case .synillion: return "Dive into today's Synillion with me"
        case .randomCafe: return "Let's get coffee somewhere random"
        case .magnitudle: return "Try today's Magnitudle question"
        case .hundredOfUs: return "Guess today's 100 of Us with me"
        }
    }

    /// Where a web game lives.
    var site: URL? {
        switch self {
        case .magnitudle: return URL(string: "https://magnitudle.com/daily")
        case .hundredOfUs: return URL(string: "https://logicers.com/100-of-us/")
        default: return nil
        }
    }

    /// Web games whose creators said yes to being played in Sammy Word, ads
    /// and all (Magnitudle, 100 of Us). Apple doesn't allow ads inside an
    /// iMessage extension, so they play in the Sammy Word app, which then
    /// offers to send the score to a chat. The rest open on their own sites.
    var playsInApp: Bool { self == .magnitudle || self == .hundredOfUs }

    /// Opens this game in the Sammy Word app: sammyword://play/<letter>.
    var appLink: URL { URL(string: "sammyword://play/\(rawValue)")! }

    /// The game an app link points at, if any.
    static func from(appLink url: URL) -> Game? {
        guard url.scheme == "sammyword", url.host == "play" else { return nil }
        return Game(rawValue: url.lastPathComponent).flatMap { $0.playsInApp ? $0 : nil }
    }

    /// The most a round can score, when there's a ceiling.
    var maxScore: Int? {
        switch self {
        case .flagMatch: return Flags.questions
        case .spaceFacts: return SpaceFacts.perDay
        case .magnitudle: return 100
        case .hundredOfUs: return 100
        default: return nil
        }
    }
}

/// A result (or an invite, when `score` is nil) traded in chat.
///
/// `score` is each game's headline number: Word Hunt points, Flag Match flags
/// right out of 12,
/// Magnitudle points out of 100, and for 100 of Us how
/// far off the guess was (lower wins). Caption the Meme has no score: the
/// caption itself (`captionText`) is the result.
struct ScorePayload: Equatable {
    var game: Game
    var score: Int?
    var day: Int?             // puzzle number (ours: Sammy Word day; web: the site's own)
    var marks: [String] = []  // detail: Word Hunt best words; 100 of Us [guess, answer]; Book Club [streak];
                              // Synillion one line of marks per set ("💎🟩🟦")
    var senderName: String?
    var captionText: String?  // Caption the Meme: the caption written for day `day`
    var pairToken: String?    // the chat's friend-streak token (`ps`)
    var pairStreak: Int?      // the friend streak this result makes (`pn`)
    var meetup: Meetup?       // Random Cafe: the plan (`mc` `ma` `mla` `mlo` `mt` `mw`); `mr=in` = "I'm in"
    var title: String?        // `st`. Screenplay: the script's title (`score` = lines you wrote today,
                              // `captionText` = your latest line). Book Club: the book's title
                              // (`score` = the part you just finished; `marks` = [your reading streak]).

    /// "1400", "4/5", "92/100", "off by 8", "captioned".
    var scoreText: String {
        guard let score else { return "" }
        switch game {
        case .wordHunt: return String(score)
        case .captionMeme: return "captioned"
        case .screenplay: return score == 1 ? "1 line" : "\(score) lines"
        case .books: return "part \(score)"
        case .synillion: return "\(score)/100"
        case .randomCafe: return ""
        case .spaceFacts: return "\(score)/\(SpaceFacts.perDay)"
        case .flagMatch: return "\(score)/\(Flags.questions)"
        case .magnitudle: return "\(score)/100"
        case .hundredOfUs: return score == 0 ? "spot on" : "off by \(score)"
        }
    }

    /// "scored 92/100" / "was off by 8" / "captioned today's painting".
    var brag: String {
        switch game {
        case .hundredOfUs: return score == 0 ? "nailed it" : "was \(scoreText)"
        case .captionMeme: return "captioned today's painting"
        case .flagMatch: return "named \(scoreText) flags"
        case .spaceFacts: return "got \(scoreText)"
        case .screenplay: return "wrote \(scoreText)"
        case .books: return "read \(scoreText)"
        case .synillion: return "scored \(scoreText)"
        default: return "scored \(scoreText)"
        }
    }

    /// Bubble caption, with the chat's friend streak when there is one.
    var caption: String {
        guard let n = pairStreak, n >= 2 else { return baseCaption }
        return "\(baseCaption) · 🔥\(n) days in a row"
    }

    private var baseCaption: String {
        let who = senderName ?? "I"
        if game == .captionMeme {
            guard let text = captionText else { return game.invite }
            return "\(who) captioned today's painting: \u{201C}\(text)\u{201D} Your turn"
        }
        if game == .randomCafe {
            guard let m = meetup else { return game.invite }
            if m.going { return "\(senderName.map { "\($0) is" } ?? "I'm") in ☕ See you at \(m.cafe), \(m.whenText)" }
            return "\(who) picked a random cafe ☕ \(m.cafe), \(m.whenText).\(m.spot.isEmpty ? "" : " Meet: \(m.spot).") You in?"
        }
        if game == .screenplay {
            guard score != nil else { return game.invite }
            let name = title.flatMap { $0.isEmpty ? nil : "\u{201C}\($0)\u{201D}" } ?? "our screenplay"
            return "\(who) \(brag) of \(name) today. Your scene"
        }
        if game == .books {
            guard score != nil else { return game.invite }
            let name = title.flatMap { $0.isEmpty ? nil : "\u{201C}\($0)\u{201D}" } ?? "our book"
            let flame = marks.first.flatMap { Int($0) }.map { $0 > 1 ? " 🔥\($0)" : "" } ?? ""
            return "\(who) \(brag) of \(name) today\(flame). Read along"
        }
        guard score != nil else { return game.invite }
        return "\(who) \(brag) on \(game.title)\(day.map { " #\($0)" } ?? "") — your turn"
    }
}

enum GameMessage {
    /// Query keys: g = game letter, ks = score, kd = puzzle number,
    /// kr = detail ("."-joined), cn = sender name,
    /// ct = Caption the Meme caption / Screenplay latest line, st = Screenplay or Book Club title,
    /// ps = friend-streak token (also the chat's Screenplay room), pn = friend streak.
    static func encode(_ payload: ScorePayload) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "sammyword.app"
        components.path = "/play"
        var items = [URLQueryItem(name: "g", value: payload.game.rawValue)]
        if let score = payload.score { items.append(URLQueryItem(name: "ks", value: String(score))) }
        if let day = payload.day { items.append(URLQueryItem(name: "kd", value: String(day))) }
        if !payload.marks.isEmpty {
            items.append(URLQueryItem(name: "kr", value: payload.marks.joined(separator: ".")))
        }
        if let name = payload.senderName, !name.isEmpty {
            items.append(URLQueryItem(name: "cn", value: name))
        }
        if let text = payload.captionText { items.append(URLQueryItem(name: "ct", value: text)) }
        if let title = payload.title, !title.isEmpty { items.append(URLQueryItem(name: "st", value: title)) }
        if let t = payload.pairToken { items.append(URLQueryItem(name: "ps", value: t)) }
        if let n = payload.pairStreak { items.append(URLQueryItem(name: "pn", value: String(n))) }
        if let m = payload.meetup { items += m.queryItems }
        components.queryItems = items
        return components.url ?? URL(string: "https://sammyword.app/play")!
    }

    /// Unknown or older bubbles decode to nil, which simply opens the app fresh.
    static func decode(_ url: URL?) -> ScorePayload? {
        guard let url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems
        else { return nil }
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        guard let game = value("g").flatMap(Game.init(rawValue:)) else { return nil }
        return ScorePayload(
            game: game,
            score: value("ks").flatMap { Int($0) },
            day: value("kd").flatMap { Int($0) },
            marks: value("kr")?.split(separator: ".").map(String.init) ?? [],
            senderName: value("cn"),
            captionText: value("ct").map(Caption.clean).flatMap { $0.isEmpty ? nil : $0 },
            pairToken: value("ps").map { String($0.filter { $0.isLetter || $0.isNumber }.prefix(40)) },
            pairStreak: value("pn").flatMap { Int($0) },
            meetup: Meetup(value),
            title: value("st").map { String($0.prefix(60)) }
        )
    }
}

/// Synillion depth: "5,097 m" (en-US grouping, like samarei.com).
func depthMeters(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return "\(f.string(from: NSNumber(value: n)) ?? String(n)) m"
}

/// A Random Cafe plan, carried in the bubble's URL (same fields as the web's
/// `#meet=` links in src/cafe.js).
struct Meetup: Equatable {
    var cafe: String
    var address: String
    var lat: Double
    var lng: Double
    var time: Date
    var spot: String          // where to meet: optional free text, "" if left blank
    /// This bubble is a friend's "I'm in" reply.
    var going = false

    init(cafe: String, address: String, lat: Double, lng: Double, time: Date, spot: String, going: Bool = false) {
        self.cafe = cafe
        self.address = address
        self.lat = lat
        self.lng = lng
        self.time = time
        self.spot = spot
        self.going = going
    }

    init?(_ value: (String) -> String?) {
        guard let cafe = value("mc"), !cafe.isEmpty,
              let lat = value("mla").flatMap(Double.init), let lng = value("mlo").flatMap(Double.init),
              let t = value("mt").flatMap(Double.init)
        else { return nil }
        self.cafe = String(cafe.prefix(80))
        self.address = String((value("ma") ?? "").prefix(120))
        self.lat = lat
        self.lng = lng
        self.time = Date(timeIntervalSince1970: t)
        self.spot = String((value("mw") ?? "").prefix(60))
        self.going = value("mr") == "in"
    }

    var queryItems: [URLQueryItem] {
        var items = [
            URLQueryItem(name: "mc", value: cafe),
            URLQueryItem(name: "mla", value: String(lat)),
            URLQueryItem(name: "mlo", value: String(lng)),
            URLQueryItem(name: "mt", value: String(Int(time.timeIntervalSince1970))),
        ]
        if !spot.isEmpty { items.append(URLQueryItem(name: "mw", value: spot)) }
        if !address.isEmpty { items.append(URLQueryItem(name: "ma", value: address)) }
        if going { items.append(URLQueryItem(name: "mr", value: "in")) }
        return items
    }

    /// "Today · 3:30 PM", "Tomorrow · 9:00 AM", "Sat, Dec 27 · 3:30 PM".
    var whenText: String {
        let cal = Calendar.current
        let tf = DateFormatter()
        tf.locale = Locale(identifier: "en_US")
        tf.dateFormat = "h:mm a"
        let day: String
        if cal.isDateInToday(time) { day = "Today" }
        else if cal.isDateInTomorrow(time) { day = "Tomorrow" }
        else {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US")
            df.dateFormat = "EEE, MMM d"
            day = df.string(from: time)
        }
        return "\(day) · \(tf.string(from: time))"
    }

    /// Apple Maps, pinned on the cafe.
    var mapsURL: URL? {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [URLQueryItem(name: "ll", value: "\(lat),\(lng)"), URLQueryItem(name: "q", value: cafe)]
        return c.url
    }
}
