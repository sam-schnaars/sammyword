import Foundation

/// A chat's shared streak, as the server (`api/streaks.js`) sees it.
struct FriendStreak: Decodable, Equatable {
    let configured: Bool
    var streak: Int?
    var best: Int?
    /// How many people in the chat have played today.
    var today: Int?
    /// Whether this device has played today in this chat.
    var you: Bool?

    var count: Int { streak ?? 0 }
    var countedToday: Bool { (today ?? 0) >= 2 }

    /// What the streak will be once this device's round today is in.
    var afterMyRound: Int {
        guard you != true, !countedToday, (today ?? 0) >= 1 else { return count }
        return count + 1
    }
}

/// Friend streaks: days in a row that you and a friend in the same chat both
/// finished a daily game. Each chat gets a random token, sent along in every
/// bubble (`ps=`) so both phones use the same one; the server counts a day
/// once two different devices have played it. Keyed locally by the chat's
/// participant id (unique to this device and conversation).
enum FriendStreaks {
    static let endpoint = URL(string: "https://sammyword.vercel.app/api/streaks")!
    private static let defaults = UserDefaults.standard

    private static func map(_ key: String) -> [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    private static func set(_ key: String, _ chat: String, _ value: String) {
        var all = map(key)
        all[chat] = value
        defaults.set(all, forKey: key)
    }

    static func knownToken(chat: String) -> String? { map("sw-pair")[chat] }

    /// This chat's token, made up the first time it's needed.
    static func token(chat: String) -> String {
        if let t = knownToken(chat: chat) { return t }
        let t = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        set("sw-pair", chat, t)
        return t
    }

    /// Take the token from a friend's bubble. If both phones made one before
    /// seeing each other's, both settle on the smaller, so they converge.
    /// Returns true when this chat's token changed.
    @discardableResult
    static func adopt(_ token: String, chat: String) -> Bool {
        guard token.count >= 12, token.allSatisfy({ $0.isLetter || $0.isNumber }) else { return false }
        if let mine = knownToken(chat: chat), mine <= token { return false }
        set("sw-pair", chat, token)
        return true
    }

    /// The friend's name, from the last bubble they sent in this chat.
    static func friendName(chat: String) -> String? { map("sw-pair-name")[chat] }
    static func setFriendName(_ name: String, chat: String) { set("sw-pair-name", chat, name) }

    /// The last Sammy Word day this device played in this chat.
    static func lastPlayed(chat: String) -> Int? { map("sw-pair-day")[chat].flatMap(Int.init) }

    static func fetch(chat: String) async -> FriendStreak? {
        guard let token = knownToken(chat: chat) else { return nil }
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "pair", value: token),
                        URLQueryItem(name: "clientId", value: DailyStore.clientId),
                        URLQueryItem(name: "day", value: String(Daily.number()))]
        return try? await send(URLRequest(url: c.url!))
    }

    /// Mark today as played in this chat.
    static func played(chat: String) async -> FriendStreak? {
        let token = token(chat: chat)
        set("sw-pair-day", chat, String(Daily.number()))
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "pair": token, "clientId": DailyStore.clientId, "day": Daily.number(),
        ])
        return try? await send(req)
    }

    private static func send(_ request: URLRequest) async throws -> FriendStreak {
        var req = request
        req.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(FriendStreak.self, from: data)
    }
}
