import Foundation
import Combine
import CryptoKit

/// Screenplay: the chat's shared, Google-Docs-style screenplay, written
/// together a few lines a day. Rules, the server client (`api/scripts.js`) and
/// the editor's state. Mirrors `src/screenplay.js` (same kinds, Enter/Tab
/// rules, auto-detection, author colors). No UIKit here.

/// One screenplay element. In Tab order.
enum ScriptKind: String, CaseIterable, Codable {
    case scene = "s", action = "a", character = "c", parenthetical = "p", dialogue = "d", transition = "t"

    var label: String {
        switch self {
        case .scene: return "Scene"
        case .action: return "Action"
        case .character: return "Character"
        case .parenthetical: return "Parenthetical"
        case .dialogue: return "Dialogue"
        case .transition: return "Transition"
        }
    }

    /// Toolbar label.
    var short: String {
        switch self {
        case .scene: return "SCENE"
        case .action: return "ACTION"
        case .character: return "CHAR"
        case .parenthetical: return "PAREN"
        case .dialogue: return "DIALOG"
        case .transition: return "TRANS"
        }
    }

    var placeholder: String {
        switch self {
        case .scene: return "INT. LOCATION - DAY"
        case .action: return "What we see."
        case .character: return "NAME"
        case .parenthetical: return "(quietly)"
        case .dialogue: return "What they say."
        case .transition: return "CUT TO:"
        }
    }

    /// What Return makes after a line of this kind.
    var next: ScriptKind {
        switch self {
        case .scene, .action: return .action
        case .character, .parenthetical: return .dialogue
        case .dialogue: return .character
        case .transition: return .scene
        }
    }

    /// Shown in capitals on the page.
    var caps: Bool { self == .scene || self == .character || self == .transition }

    func cycled(back: Bool = false) -> ScriptKind {
        let all = ScriptKind.allCases
        let i = all.firstIndex(of: self) ?? 0
        return all[(i + (back ? all.count - 1 : 1)) % all.count]
    }
}

struct ScriptLine: Codable, Identifiable, Equatable {
    let id: String
    var kind: String
    var text: String
    var name: String?
    var author: String?
    var day: Int?

    var element: ScriptKind { ScriptKind(rawValue: kind) ?? .action }
}

struct ScriptPresence: Decodable, Equatable {
    let author: String
    var name: String?
    var focus: String?
}

/// What `/api/scripts` answers.
struct ScriptResponse: Decodable {
    let configured: Bool
    var v: Int?
    var title: String?
    var lines: [ScriptLine]?
    var same: Bool?
    var prompt: String?
    var streak: Int?
    var best: Int?
    var writersToday: Int?
    var youToday: Bool?
    var here: [ScriptPresence]?
}

enum Screenplay {
    static let maxText = 300
    static let maxTitle = 60

    /// Typing "INT. "/"EXT. " in an action or character line makes it a scene
    /// heading, and a line ending in "TO:" (all caps, or any case on a character
    /// line) a transition.
    static func autoKind(_ kind: ScriptKind, _ text: String) -> ScriptKind {
        guard kind == .action || kind == .character else { return kind }
        if text.range(of: #"^(INT|EXT|EST|INT\.?/EXT|I/E)[.\s]"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return .scene
        }
        let t = text.trimmingCharacters(in: .whitespaces)
        if (kind == .character ? t.uppercased() : t).range(of: #"^[A-Z][A-Z\s]*TO:$"#, options: .regularExpression) != nil {
            return .transition
        }
        return kind
    }

    /// One color per writer (same list and rule as the web app).
    static let authorColors: [UInt] = [0xFF6AD5, 0x7AB8F5, 0x7BE89A, 0xFFC94A, 0xFF8A65, 0xB18CFF, 0x3FC9B0, 0xF07A84]
    static func color(_ author: String?) -> UInt {
        let n = Int(String((author ?? "0").prefix(2)), radix: 16) ?? 0
        return authorColors[n % authorColors.count]
    }

    /// The short hash the server tags this device's lines with.
    static var me: String {
        let digest = SHA256.hash(data: Data("sp|\(DailyStore.clientId)".utf8))
        return String(digest.map { String(format: "%02x", $0) }.joined().prefix(10))
    }

    /// The script for a chat: the chat's friend-streak token, so everyone in
    /// the conversation writes the same one. Outside Messages (the preview
    /// app), this device's own.
    static func room(chat: String?) -> String {
        if let chat { return FriendStreaks.token(chat: chat) }
        let defaults = UserDefaults.standard
        if let r = defaults.string(forKey: "sw-script-room") { return r }
        let r = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        defaults.set(r, forKey: "sw-script-room")
        return r
    }

    static func newLineId() -> String {
        "l-" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased()
    }
}

/// Client for `api/scripts.js`.
enum ScriptAPI {
    static let endpoint = URL(string: "https://sammyword.vercel.app/api/scripts")!

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func fetch(room: String, name: String, focus: String?, since: Int?) async throws -> ScriptResponse {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        var q = [URLQueryItem(name: "room", value: room),
                 URLQueryItem(name: "clientId", value: DailyStore.clientId),
                 URLQueryItem(name: "day", value: String(Daily.number())),
                 URLQueryItem(name: "name", value: name)]
        if let focus { q.append(URLQueryItem(name: "focus", value: focus)) }
        if let since { q.append(URLQueryItem(name: "since", value: String(since))) }
        c.queryItems = q
        return try await send(URLRequest(url: c.url!))
    }

    static func write(room: String, action: String, body: [String: Any], name: String) async throws -> ScriptResponse {
        var all = body
        all["action"] = action
        all["room"] = room
        all["clientId"] = DailyStore.clientId
        all["day"] = Daily.number()
        all["name"] = name
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: all)
        return try await send(req)
    }

    /// Fold another script into this one (two phones that started apart).
    static func merge(from: String, into room: String) async {
        _ = try? await write(room: room, action: "merge", body: ["from": from],
                             name: DailyStore.playerName.trimmingCharacters(in: .whitespaces))
    }

    private struct ErrorBody: Decodable { let error: String?; let message: String? }

    private static func send(_ request: URLRequest) async throws -> ScriptResponse {
        var req = request
        req.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let e = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw Failure(message: e?.message ?? (status == 429 ? "Slow down a little." : "Couldn't save (\(status))."))
        }
        return try JSONDecoder().decode(ScriptResponse.self, from: data)
    }
}

/// The editor's state: the lines, the server view, and saving. Edits show at
/// once and go to the server one at a time, in order; the server's copy (other
/// people's edits) is taken in whenever nothing of ours is still unsaved.
/// Used from the main thread only (the view, and `@MainActor` tasks).
final class ScriptEditor: ObservableObject {
    enum Mode: Equatable { case loading, live, offline }
    enum Status: Equatable { case saved, saving, failed(String) }

    @Published var title = ""
    @Published var lines: [ScriptLine] = []
    @Published var mode: Mode = .loading
    @Published var status: Status = .saved
    @Published var prompt: String?
    @Published var streak = 0
    @Published var best = 0
    @Published var writersToday = 0
    @Published var youToday = false
    @Published var here: [ScriptPresence] = []

    let room: String
    let me = Screenplay.me
    var focus: String?

    private var version: Int?
    private var inFlight = 0
    private var pending: [String: Task<Void, Never>] = [:]
    private var chain: Task<Void, Never>?

    init(room: String) {
        self.room = room
    }

    private var name: String { DailyStore.playerName.trimmingCharacters(in: .whitespaces) }
    private var idle: Bool { inFlight == 0 && pending.isEmpty }

    // MARK: Server

    @MainActor
    func load() async {
        do {
            apply(try await ScriptAPI.fetch(room: room, name: name, focus: nil, since: nil))
        } catch {
            goOffline()
        }
    }

    /// Poll every few seconds while the screen is up.
    @MainActor
    func run() async {
        await load()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard mode == .live, !Task.isCancelled else { continue }
            if let r = try? await ScriptAPI.fetch(room: room, name: name, focus: focus, since: version) { apply(r) }
        }
    }

    private func apply(_ r: ScriptResponse) {
        prompt = r.prompt ?? prompt
        guard r.configured else { goOffline(); return }
        mode = .live
        streak = r.streak ?? 0
        best = r.best ?? 0
        writersToday = r.writersToday ?? 0
        youToday = r.youToday ?? false
        here = r.here ?? []
        if let l = r.lines, idle {
            version = r.v
            lines = l
            title = r.title ?? ""
        }
    }

    private func goOffline() {
        guard mode != .offline else { return }
        mode = .offline
        if let data = UserDefaults.standard.data(forKey: "sw-script-\(room)"),
           let saved = try? JSONDecoder().decode(LocalScript.self, from: data) {
            title = saved.title
            lines = saved.lines
        }
    }

    private struct LocalScript: Codable { var title: String; var lines: [ScriptLine] }

    private func saveLocal() {
        if let data = try? JSONEncoder().encode(LocalScript(title: title, lines: lines)) {
            UserDefaults.standard.set(data, forKey: "sw-script-\(room)")
        }
    }

    /// Send one change; changes go out in order.
    private func send(_ action: String, _ body: [String: Any], counts: Bool = false) {
        guard mode == .live else {
            saveLocal()
            if counts { countToday() }
            return
        }
        inFlight += 1
        status = .saving
        let previous = chain
        let room = self.room, name = self.name
        chain = Task { @MainActor [weak self] in
            await previous?.value
            do {
                let r = try await ScriptAPI.write(room: room, action: action, body: body, name: name)
                guard let self else { return }
                self.inFlight -= 1
                self.status = .saved
                self.apply(r)
                if counts { self.countToday() }
            } catch {
                guard let self else { return }
                self.inFlight -= 1
                self.status = .failed((error as? ScriptAPI.Failure)?.message ?? "Couldn't save.")
            }
        }
    }

    /// Run `work` after a short pause, unless more typing comes first.
    private func debounce(_ key: String, seconds: Double = 0.45, _ work: @escaping () -> Void) {
        pending[key]?.cancel()
        pending[key] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.pending[key] = nil
            work()
        }
    }

    /// Today counts toward the personal Screenplay streak once you've written.
    private func countToday() {
        let today = Daily.number()
        let mine = lines.filter { !$0.text.isEmpty && $0.day == today && $0.author == me }.count
        guard mine > 0 else { return }
        DailyStore.record(ScorePayload(game: .screenplay, score: mine, day: today))
    }

    // MARK: Editing

    func index(of id: String) -> Int? { lines.firstIndex { $0.id == id } }

    /// New text for a line. Returns true when it ended in a return, which the
    /// view treats as Enter (new line).
    @discardableResult
    func setText(_ id: String, _ raw: String) -> Bool {
        guard let i = index(of: id) else { return false }
        let enter = raw.contains("\n")
        let text = String(raw.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: enter ? .whitespaces : []).prefix(Screenplay.maxText))
        if text != lines[i].text {
            lines[i].text = text
            lines[i].kind = Screenplay.autoKind(lines[i].element, text).rawValue
            lines[i].author = me
            if !name.isEmpty { lines[i].name = name }
            debounce(id) { [weak self] in self?.save(id) }
        }
        return enter
    }

    func save(_ id: String) {
        pending[id]?.cancel()
        pending[id] = nil
        guard let line = lines.first(where: { $0.id == id }) else { return }
        send("edit", ["id": id, "kind": line.kind, "text": line.text], counts: !line.text.isEmpty)
    }

    func setKind(_ id: String, _ kind: ScriptKind) {
        guard let i = index(of: id) else { return }
        lines[i].kind = kind.rawValue
        save(id)
    }

    /// Enter on a line: an empty line turns into action; otherwise a new line
    /// of the next kind. Returns the line to focus.
    func enter(on id: String) -> String? {
        guard let i = index(of: id) else { return nil }
        if lines[i].text.trimmingCharacters(in: .whitespaces).isEmpty {
            if lines[i].element != .action { setKind(id, .action) }
            return id
        }
        return insert(after: id, kind: lines[i].element.next)
    }

    @discardableResult
    func insert(after id: String?, kind: ScriptKind) -> String {
        let line = ScriptLine(id: Screenplay.newLineId(), kind: kind.rawValue, text: "",
                              name: name, author: me, day: Daily.number())
        let at = id.flatMap { index(of: $0) }.map { $0 + 1 } ?? 0
        lines.insert(line, at: at)
        if let id, pending[id] != nil { save(id) }
        var body: [String: Any] = ["id": line.id, "kind": kind.rawValue, "text": ""]
        if let id { body["after"] = id }
        send("insert", body)
        return line.id
    }

    /// Delete a line; returns the one before it, to focus.
    @discardableResult
    func delete(_ id: String) -> String? {
        guard let i = index(of: id) else { return nil }
        pending[id]?.cancel()
        pending[id] = nil
        lines.remove(at: i)
        send("delete", ["id": id])
        return i > 0 ? lines[i - 1].id : lines.first?.id
    }

    func setTitle(_ raw: String) {
        let t = String(raw.prefix(Screenplay.maxTitle))
        guard t != title else { return }
        title = t
        debounce("title", seconds: 0.7) { [weak self] in
            guard let self else { return }
            self.send("title", ["title": self.title])
        }
    }

    /// Flush any unsaved typing (leaving the screen).
    func flush() {
        for key in Array(pending.keys) {
            if key == "title" {
                pending[key]?.cancel(); pending[key] = nil
                send("title", ["title": title])
            } else {
                save(key)
            }
        }
    }

    /// Lines you wrote today, for the chat bubble.
    var myLinesToday: Int {
        let today = Daily.number()
        return lines.filter { !$0.text.isEmpty && $0.day == today && $0.author == me }.count
    }

    /// Your latest non-empty line today, quoted in the bubble.
    var myLatestLine: String? {
        let today = Daily.number()
        return lines.last(where: { !$0.text.isEmpty && $0.day == today && $0.author == me })
            .map { $0.element.caps ? $0.text.uppercased() : $0.text }
    }

    /// Fountain-ish plain text, for copying/sharing the script.
    var plainText: String {
        var out: [String] = []
        if !title.isEmpty { out += [title.uppercased(), ""] }
        for l in lines where !l.text.isEmpty {
            let t = l.element.caps ? l.text.uppercased() : l.text
            switch l.element {
            case .scene, .action: out += ["", t]
            case .transition: out += ["", String(repeating: " ", count: 40) + t]
            case .character: out += ["", String(repeating: " ", count: 20) + t]
            case .parenthetical: out.append(String(repeating: " ", count: 15) + (t.hasPrefix("(") ? t : "(\(t))"))
            case .dialogue: out.append(String(repeating: " ", count: 10) + t)
            }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }
}
