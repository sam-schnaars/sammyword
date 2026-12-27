import SwiftUI

/// Screenplay: the chat's shared screenplay, Google-Docs style. Everyone in the
/// conversation edits the same script (its room is the chat's friend-streak
/// token); lines are screenplay elements laid out on a white page in Courier,
/// with a colored bar for who wrote each one and name tags where others are
/// typing. Writing a line keeps the script's streak (any day someone wrote)
/// and your own Screenplay streak going; send your lines to the chat to nudge
/// the others. Mirrors `src/Screenplay.jsx`.
struct ScreenplayView: View {
    let incoming: ScorePayload?
    @ObservedObject var session: GameSession
    let onHome: () -> Void

    @StateObject private var editor: ScriptEditor
    @FocusState private var focused: String?
    @State private var status: SendStatus = .idle

    init(incoming: ScorePayload?, session: GameSession, onHome: @escaping () -> Void) {
        self.incoming = incoming
        self.session = session
        self.onHome = onHome
        _editor = StateObject(wrappedValue: ScriptEditor(room: Screenplay.room(chat: session.chatKey)))
    }

    private static let ink = Color(hex: 0x111111)
    private static let faint = Color(hex: 0xC4C1D6)

    private var current: ScriptKind? {
        guard let id = focused else { return nil }
        return editor.lines.first(where: { $0.id == id })?.element
    }

    private var streak: Int {
        editor.mode == .live ? editor.streak : DailyStore.streak(.screenplay)
    }

    var body: some View {
        VStack(spacing: 0) {
            GameHeader(game: .screenplay, onHome: { editor.flush(); onHome() }) {
                PixelStat(label: "STREAK", value: "\(streak)")
            }
            toolbar
            ScrollView {
                VStack(spacing: 14) {
                    if let p = incoming, !session.incomingIsMine, p.score != nil { friendNote(p) }
                    statusRow
                    dayCard
                    paper
                    if DailyStore.playerName.trimmingCharacters(in: .whitespaces).isEmpty {
                        NameField(prompt: "Your name, so friends see who wrote what")
                    }
                    sendButton
                    extras
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task { await editor.run() }
        .onChange(of: focused) { editor.focus = $0 }
        .onChange(of: editor.myLinesToday) { _ in if status == .sent { status = .idle } }
        .onDisappear { editor.flush() }
    }

    // MARK: Toolbar

    /// Element picker for the line being edited (the iPhone keyboard has no
    /// Tab key), plus deleting it.
    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ScriptKind.allCases, id: \.self) { k in
                    Button {
                        if let id = focused { editor.setKind(id, k) }
                    } label: {
                        PixelText(k.short, scale: 1.5, color: current == k ? Pixel.gold : Pixel.cream, shadow: nil)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                    }
                    .buttonStyle(PixelButtonStyle(palette: current == k ? Pixel.featured : Pixel.row, step: 2))
                }
                Button {
                    guard let id = focused else { return }
                    let back = editor.delete(id)
                    DispatchQueue.main.async { focused = back }
                } label: {
                    PixelText("DEL", scale: 1.5, color: Color(hex: 0xF07A84), shadow: nil)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                }
                .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2))
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .disabled(focused == nil)
        .opacity(focused == nil ? 0.5 : 1)
    }

    // MARK: Header bits

    private func friendNote(_ p: ScorePayload) -> some View {
        HStack(spacing: 8) {
            PixelText("★", scale: 2, color: Pixel.gold)
            Text("\(p.senderName ?? "A friend") \(p.brag) today\(p.captionText.map { ": \u{201C}\($0)\u{201D}" } ?? ""). Add the next bit!")
                .font(Pixel.mono(13, .bold))
                .foregroundColor(Pixel.cream)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .pixelBox(Pixel.featured, step: 2)
    }

    private var statusRow: some View {
        HStack(spacing: 6) {
            Text(statusText)
                .font(Pixel.mono(11))
                .foregroundColor(isError ? Color(hex: 0xF07A84) : Pixel.muted)
                .lineLimit(1)
            Spacer(minLength: 4)
            ForEach(editor.here.prefix(4), id: \.author) { p in avatar(p.name, p.author) }
            avatar(DailyStore.playerName, editor.me).overlay(Rectangle().stroke(Color.white, lineWidth: 1).padding(3))
        }
    }

    private var isError: Bool {
        if case .failed = editor.status { return true }
        return false
    }

    private var statusText: String {
        switch editor.mode {
        case .loading: return "Opening the script..."
        case .offline: return "Offline · saved on this phone"
        case .live:
            switch editor.status {
            case .saving: return "Saving..."
            case .saved: return editor.here.isEmpty ? "All changes saved" : "\(editor.here.count + 1) writing now"
            case let .failed(message): return message
            }
        }
    }

    private func avatar(_ name: String?, _ author: String) -> some View {
        let initial = (name ?? "").trimmingCharacters(in: .whitespaces).prefix(1).uppercased()
        return PixelText(initial.isEmpty ? "?" : initial, scale: 2, color: Pixel.ink, shadow: nil)
            .frame(width: 26, height: 26)
            .background(Color(hex: Screenplay.color(author)))
            .overlay(Rectangle().stroke(Pixel.edge, lineWidth: 2))
    }

    private var dayCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                PixelSprite(art: PixelSprites.flame, scale: 3)
                VStack(alignment: .leading, spacing: 4) {
                    PixelText("\(streak) DAY STREAK", scale: 2, color: Color(hex: 0xFFB13B))
                    Text(streakNote)
                        .font(Pixel.mono(11))
                        .foregroundColor(Pixel.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if let prompt = editor.prompt {
                VStack(alignment: .leading, spacing: 4) {
                    PixelText("DAY \(Daily.number()) PROMPT", scale: 1.5, color: Pixel.gold, shadow: nil)
                    Text(prompt)
                        .font(Pixel.mono(13, .semibold))
                        .foregroundColor(Pixel.cream)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(Pixel.row, step: 3)
    }

    private var streakNote: String {
        guard editor.mode == .live else { return "Days in a row you wrote." }
        if editor.youToday {
            return editor.writersToday > 1 ? "You wrote today, with \(editor.writersToday - 1) more." : "You wrote today. See you tomorrow!"
        }
        if editor.writersToday > 0 { return "Someone wrote today. Add a line too!" }
        return editor.streak > 0 ? "Add a line today to keep it going." : "Days in a row someone in this chat wrote."
    }

    // MARK: The page

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("", text: Binding(get: { editor.title }, set: { editor.setTitle($0) }),
                      prompt: Text("UNTITLED SCREENPLAY").foregroundColor(Self.faint))
                .font(.custom("Courier-Bold", size: 17))
                .foregroundColor(Self.ink)
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters)
                .padding(.bottom, 18)

            if editor.lines.isEmpty, editor.mode != .loading {
                Button {
                    let id = editor.insert(after: nil, kind: .scene)
                    DispatchQueue.main.async { focused = id }
                } label: {
                    VStack(spacing: 6) {
                        Text("+ Start with a scene heading").font(.custom("Courier-Bold", size: 15))
                        Text("INT. SOMEWHERE - NIGHT").font(.custom("Courier", size: 14)).foregroundColor(Self.faint)
                    }
                    .foregroundColor(Color(hex: 0x4A4870))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .overlay(Rectangle().stroke(Self.faint, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                }
                .buttonStyle(.plain)
                .burstOnTap(.screenplay)
            }

            ForEach(Array(editor.lines.enumerated()), id: \.element.id) { i, line in
                row(line, first: i == 0)
            }

            if let last = editor.lines.last {
                Button {
                    let id = editor.insert(after: last.id, kind: last.element.next)
                    DispatchQueue.main.async { focused = id }
                } label: {
                    Text("+ line").font(.custom("Courier", size: 14)).foregroundColor(Self.faint)
                }
                .buttonStyle(.plain)
                .burstOnTap(.screenplay, count: 3)
                .padding(.top, 16)
                .padding(.leading, 11)
            }
        }
        .padding(.top, 24)
        .padding(.bottom, 28)
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
        .background(Color.white)
        .background(Pixel.dropShadow.offset(x: 4, y: 4))
        .overlay(Rectangle().stroke(Look.sleek ? Pixel.edge : .clear, lineWidth: 1))
    }

    private func row(_ line: ScriptLine, first: Bool) -> some View {
        let k = line.element
        let typing = editor.here.filter { $0.focus == line.id }
        return HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(Color(hex: Screenplay.color(line.author)))
                .frame(width: focused == line.id ? 5 : 3)
                .padding(.vertical, 2)
                .padding(.trailing, 8)
            TextField("", text: binding(line.id),
                      prompt: Text(k.placeholder).foregroundColor(Self.faint), axis: .vertical)
                .font(.custom(k == .scene ? "Courier-Bold" : k == .parenthetical ? "Courier-Oblique" : "Courier", size: 15))
                .foregroundColor(Self.ink)
                .tint(Color(hex: 0x3B82F6))
                .multilineTextAlignment(k == .transition ? .trailing : .leading)
                .textInputAutocapitalization(k.caps ? .characters : .sentences)
                .focused($focused, equals: line.id)
                .padding(.leading, indent(k))
                .padding(.trailing, trailing(k))
        }
        .padding(.top, first || k == .parenthetical || k == .dialogue ? 0 : 14)
        .background(focused == line.id ? Color(hex: 0xF1F6FF) : Color.clear)
        .overlay(alignment: .topTrailing) {
            if !typing.isEmpty {
                HStack(spacing: 3) {
                    ForEach(typing, id: \.author) { p in
                        Text(p.name?.isEmpty == false ? p.name! : "Someone")
                            .font(Pixel.mono(9, .bold))
                            .foregroundColor(Pixel.ink)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Color(hex: Screenplay.color(p.author)))
                    }
                }
                .offset(y: first ? -12 : 0)
            }
        }
    }

    /// Screenplay margins, scaled to a phone-width page.
    private func indent(_ k: ScriptKind) -> CGFloat {
        switch k {
        case .character: return 88
        case .parenthetical: return 56
        case .dialogue: return 30
        default: return 0
        }
    }

    private func trailing(_ k: ScriptKind) -> CGFloat {
        switch k {
        case .parenthetical: return 36
        case .dialogue: return 20
        default: return 0
        }
    }

    /// A line's text; capitals for scene, character and transition. A typed
    /// return means Enter: the next line.
    private func binding(_ id: String) -> Binding<String> {
        Binding(
            get: {
                guard let l = editor.lines.first(where: { $0.id == id }) else { return "" }
                return l.element.caps ? l.text.uppercased() : l.text
            },
            set: { new in
                guard editor.setText(id, new), let next = editor.enter(on: id) else { return }
                DispatchQueue.main.async { focused = next }
            }
        )
    }

    // MARK: Sending and sharing

    private var payload: ScorePayload {
        let latest = editor.myLatestLine.map { String($0.prefix(Caption.maxLength)) }
        return ScorePayload(game: .screenplay, score: editor.myLinesToday, day: Daily.number(),
                            captionText: latest, title: editor.title)
    }

    private var sendButton: some View {
        let ready = editor.myLinesToday > 0
        return VStack(spacing: 6) {
            SendButton(title: "SEND MY LINES", payload: payload, session: session, status: $status,
                       onSend: { focused = nil; editor.flush() })
                .disabled(!ready)
                .opacity(ready ? 1 : 0.5)
            if !ready {
                Text("Write a line today, then send it so the chat knows it's their turn.")
                    .font(Pixel.mono(11))
                    .foregroundColor(Pixel.muted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var extras: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let url = URL(string: "https://sammyword.vercel.app/mobile/#s=\(editor.room)") {
                    ShareLink(item: url) {
                        PixelText("WEB LINK", scale: 1.5).frame(maxWidth: .infinity).padding(.vertical, 9)
                    }
                    .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2))
                }
                ShareLink(item: editor.plainText) {
                    PixelText("AS TEXT", scale: 1.5).frame(maxWidth: .infinity).padding(.vertical, 9)
                }
                .buttonStyle(PixelButtonStyle(palette: Pixel.row, step: 2))
                .disabled(editor.lines.isEmpty)
            }
            Text("Return makes the next line; pick SCENE, CHAR, DIALOG… above for the line you're on. Type INT. or EXT. for a scene heading. Anyone in this chat, or with the web link, can edit this script.")
                .font(Pixel.mono(11))
                .foregroundColor(Pixel.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Be kind: slurs and sexual terms are filtered.")
                .font(Pixel.mono(11))
                .foregroundColor(Pixel.muted)
            Button { session.openURL(CaptionView.support) } label: {
                Text("Report a problem or contact us")
                    .font(Pixel.mono(11, .bold))
                    .foregroundColor(Pixel.gold)
                    .underline()
            }
            .buttonStyle(.plain)
        }
    }
}
