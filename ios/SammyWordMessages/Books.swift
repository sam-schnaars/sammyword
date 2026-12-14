import Foundation
import Combine

/// Book Club: great free books, one short part (~7 minutes) a day, read
/// together. Models, the `/api/books` client, and the club's state. Mirrors
/// `src/books.js`. No UIKit here.

struct Book: Codable, Identifiable, Equatable {
    let id: Int
    let title: String
    let author: String
    let year: Int
    let blurb: String
    let color: String   // "#1f6f78"

    var colorHex: UInt { UInt(color.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x5A4A8A }
    var yearText: String { year < 0 ? "\(-year) BC" : year < 1000 ? "\(year) AD" : String(year) }
}

/// One daily part of a book.
struct BookPart: Decodable, Equatable {
    struct Info: Decodable, Equatable { let id: Int; let title: String; let author: String }
    /// A heading (`h`) or a paragraph (`p`; verse keeps its line breaks).
    struct Block: Decodable, Equatable { let h: String?; let p: String? }

    let book: Info
    let part: Int
    let parts: Int
    let chapter: String?
    let words: Int
    let minutes: Int
    let blocks: [Block]
}

struct ClubMember: Codable, Equatable {
    let reader: String
    var name: String
    var part: Int
    var streak: Int
    var best: Int
    var today: Bool
}

/// The club as `/api/books?club=` answers it (or the on-device copy).
struct ClubState: Codable, Equatable {
    let configured: Bool
    var book: Int?
    var since: Int?
    var streak: Int?
    var best: Int?
    var readToday: Int?
    var you: ClubMember?
    var members: [ClubMember]?
}

/// Client for `api/books.js`.
enum BookAPI {
    static let endpoint = URL(string: "https://sammyword.vercel.app/api/books")!

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct Shelf: Decodable { let books: [Book] }
    private struct ErrorBody: Decodable { let error: String?; let message: String? }

    static func shelf() async throws -> [Book] {
        let books = try await get(Shelf.self, [:]).books
        if let data = try? JSONEncoder().encode(books) { UserDefaults.standard.set(data, forKey: "sw-book-shelf") }
        return books
    }

    /// The last shelf we saw, for opening offline.
    static var cachedShelf: [Book] {
        guard let data = UserDefaults.standard.data(forKey: "sw-book-shelf") else { return [] }
        return (try? JSONDecoder().decode([Book].self, from: data)) ?? []
    }

    static func part(book: Int, _ n: Int) async throws -> BookPart {
        try await get(BookPart.self, ["book": String(book), "part": String(n)])
    }

    static func club(_ room: String, name: String) async throws -> ClubState {
        try await get(ClubState.self, ["club": room, "clientId": DailyStore.clientId,
                                       "day": String(Daily.number()), "name": name])
    }

    static func act(_ room: String, _ action: String, _ body: [String: Any], name: String) async throws -> ClubState {
        var all = body
        all["action"] = action
        all["club"] = room
        all["clientId"] = DailyStore.clientId
        all["day"] = Daily.number()
        all["name"] = name
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: all)
        return try await send(ClubState.self, req)
    }

    /// Fold another club into this one (two phones whose chat tokens converged).
    static func merge(from: String, into room: String) async {
        _ = try? await act(room, "merge", ["from": from],
                           name: DailyStore.playerName.trimmingCharacters(in: .whitespaces))
    }

    private static func get<T: Decodable>(_ type: T.Type, _ query: [String: String]) async throws -> T {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        return try await send(type, URLRequest(url: c.url!))
    }

    private static func send<T: Decodable>(_ type: T.Type, _ request: URLRequest) async throws -> T {
        var req = request
        req.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let e = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw Failure(message: e?.message ?? (status == 429 ? "Slow down a little." : "Something went wrong (\(status))."))
        }
        return try JSONDecoder().decode(type, from: data)
    }
}

/// The Book Club screen's state: the shelf, the club, and the part being read.
/// Used from the main thread only (the view, and `@MainActor` methods).
final class BookClub: ObservableObject {
    @Published var shelf: [Book] = BookAPI.cachedShelf
    @Published var shelfError: String?
    @Published var club: ClubState?
    @Published var lengths: [Int: Int] = [:]
    @Published var part: BookPart?
    @Published var partError: String?
    @Published var busy = false

    let room: String

    init(room: String) {
        self.room = room
    }

    /// The club for a chat: the chat's friend-streak token, so everyone in the
    /// conversation is in it. Outside Messages, this device's own.
    static func room(chat: String?) -> String {
        if let chat { return FriendStreaks.token(chat: chat) }
        let defaults = UserDefaults.standard
        if let r = defaults.string(forKey: "sw-club-room") { return r }
        let r = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        defaults.set(r, forKey: "sw-club-room")
        return r
    }

    private var name: String { DailyStore.playerName.trimmingCharacters(in: .whitespaces) }
    var local: Bool { club?.configured == false }
    var you: ClubMember? { club?.you }
    func book(_ id: Int?) -> Book? { id.flatMap { id in shelf.first { $0.id == id } } }
    var current: Book? { book(club?.book) }

    /// The part to read next in a book: one past your place (the club's book).
    func nextPart(_ id: Int) -> Int {
        let read = club?.book == id ? (you?.part ?? 0) : 0
        if let total = lengths[id] { return max(1, min(read + 1, total)) }
        return read + 1
    }

    // MARK: Loading

    @MainActor
    func load() async {
        await loadShelf()
        await refresh()
    }

    @MainActor
    func loadShelf() async {
        do {
            shelf = try await BookAPI.shelf()
            shelfError = nil
        } catch {
            if shelf.isEmpty { shelfError = "Couldn't load the shelf. Check your connection and try again." }
        }
    }

    @MainActor
    func refresh() async {
        do {
            let c = try await BookAPI.club(room, name: name)
            club = c.configured ? c : localState()
        } catch {
            if club == nil || local { club = localState() }
        }
        if let id = club?.book { await learnLength(id) }
    }

    /// A book's part count, from its first part.
    @MainActor
    func learnLength(_ id: Int) async {
        guard lengths[id] == nil, let p = try? await BookAPI.part(book: id, 1) else { return }
        lengths[id] = p.parts
    }

    @MainActor
    func open(_ id: Int, _ n: Int) async {
        part = nil
        partError = nil
        do {
            let p = try await BookAPI.part(book: id, n)
            part = p
            lengths[id] = p.parts
        } catch {
            partError = (error as? BookAPI.Failure)?.message ?? "Couldn't load this part. Check your connection."
        }
    }

    // MARK: Committing and reading

    /// Start (or switch) the club's book.
    @MainActor
    func commit(_ id: Int) async throws {
        try await act("book", ["book": id])
    }

    /// Mark part `n` of `book` read today; returns your streak.
    @MainActor
    func markRead(book: Int, part n: Int) async throws -> Int {
        if club?.book != book { try await act("book", ["book": book]) }
        try await act("read", ["part": n])
        DailyStore.record(ScorePayload(game: .books, score: n, day: Daily.number()))
        return you?.streak ?? 1
    }

    @MainActor
    private func act(_ action: String, _ body: [String: Any]) async throws {
        busy = true
        defer { busy = false }
        if local {
            club = localAction(action, body)
            return
        }
        club = try await BookAPI.act(room, action, body, name: name)
    }

    // MARK: On-device club (no server)

    private struct LocalClub: Codable {
        var book: Int?
        var since: Int?
        var parts: [String: Int] = [:]
        var last = 0
        var run = 0
        var best = 0
    }

    private var localKey: String { "sw-club-\(room)" }

    private func loadLocal() -> LocalClub {
        guard let data = UserDefaults.standard.data(forKey: localKey),
              let s = try? JSONDecoder().decode(LocalClub.self, from: data) else { return LocalClub() }
        return s
    }

    private func localState() -> ClubState {
        let s = loadLocal()
        let day = Daily.number()
        let streak = s.last >= day - 1 ? s.run : 0
        let part = s.book.flatMap { s.parts[String($0)] } ?? 0
        let you = ClubMember(reader: "me", name: name, part: part, streak: streak, best: s.best, today: s.last == day)
        return ClubState(configured: false, book: s.book, since: s.since, streak: streak, best: s.best,
                         readToday: you.today ? 1 : 0, you: you, members: [you])
    }

    private func localAction(_ action: String, _ body: [String: Any]) -> ClubState {
        var s = loadLocal()
        let day = Daily.number()
        if action == "book", let id = body["book"] as? Int {
            s.book = id
            s.since = day
        } else if action == "read", let id = s.book, let n = body["part"] as? Int {
            s.parts[String(id)] = max(s.parts[String(id)] ?? 0, n)
            if day > s.last {
                s.run = s.last == day - 1 ? s.run + 1 : 1
                s.last = day
                s.best = max(s.best, s.run)
            }
        }
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: localKey) }
        return localState()
    }
}
